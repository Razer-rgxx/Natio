"""모델 깊이를 사진 경계에 맞게 다듬는다.
 - 슈퍼픽셀(SLIC)마다 역깊이 평면(1/d = ax+by+c) 맞춤 → 깊이 경계가 사진 경계를 따라감
 - 모델이 없는 곳(사진에만 있는 윗층 등)은 가장 가까운 조각의 평면을 연장
 - 나무(초록 조각)는 화단 위 세로 판에 세움
"""
import sys, json, numpy as np, cv2
from PIL import Image
S = sys.argv[1]
ph = np.asarray(Image.open(f'{S}/school/main_img.png').convert('RGB'))
H, W = ph.shape[:2]
d = np.load(f'{S}/proj/cast_best.npz')
dep, cls, dirs, org = d['depth'], d['cls'], d['dirs'], d['origin']
names = {v: k for k, v in json.loads(str(d['names'])).items()}
fg = np.load(f'{S}/proj/mask_fg.npy')
over = np.load(f'{S}/proj/mask_overlay.npy')
R = fg & ~over
hit = np.isfinite(dep) & R
inv = np.where(np.isfinite(dep), 1.0 / dep, 0.0).astype(np.float64)
lab = cv2.cvtColor(ph, cv2.COLOR_RGB2LAB)
sp = cv2.ximgproc.createSuperpixelSLIC(lab, cv2.ximgproc.SLICO, 9, 10.0)
sp.iterate(12)
lbl = sp.getLabels()
n = lbl.max() + 1
yy, xx = np.mgrid[0:H, 0:W].astype(np.float64)
planes = np.full((n, 3), np.nan)
hsv = cv2.cvtColor(ph, cv2.COLOR_RGB2HSV)
order = np.argsort(lbl.ravel())
bounds = np.searchsorted(lbl.ravel()[order], np.arange(n + 1))
flat_hit, flat_inv, fx, fy = hit.ravel(), inv.ravel(), xx.ravel(), yy.ravel()
veg = np.zeros(n, bool)
fh, fs, fv = hsv[..., 0].ravel(), hsv[..., 1].ravel(), hsv[..., 2].ravel()
for s in range(n):
    idx = order[bounds[s]:bounds[s + 1]]
    if idx.size == 0:
        continue
    h_ = idx[flat_hit[idx]]
    cy = fy[idx].mean()
    if np.median(fh[idx]) > 25 and np.median(fh[idx]) < 85 and np.median(fs[idx]) > 45 and cy > 270 and np.median(fv[idx]) < 200:
        veg[s] = True
    if h_.size < max(6, 0.3 * idx.size):
        continue
    v = flat_inv[h_]
    med = np.median(v)
    keep = h_[np.abs(v - med) < 0.12 * med]           # 다수 깊이 무리만
    if keep.size < 6:
        continue
    A = np.stack([fx[keep], fy[keep], np.ones(keep.size)], 1)
    sol, *_ = np.linalg.lstsq(A, flat_inv[keep], rcond=None)
    planes[s] = sol
known = ~np.isnan(planes[:, 0])
P = planes[lbl]                                        # 픽셀별 평면
inv2 = P[..., 0] * xx + P[..., 1] * yy + P[..., 2]
ok = known[lbl] & R
# 모르는 곳: 가장 가까운 아는 픽셀의 평면을 연장
dist, nl = cv2.distanceTransformWithLabels((~ok).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
ky, kx = np.nonzero(ok)
lab_of = np.zeros(nl.max() + 1, np.int64)
lab_of[nl[ky, kx]] = lbl[ky, kx]
src_plane = planes[lab_of[nl]]
ext = src_plane[..., 0] * xx + src_plane[..., 1] * yy + src_plane[..., 2]
inv3 = np.where(ok, inv2, ext)
# A동 오른쪽 너머(아파트·가로수)는 멀리
inv3[(xx > 1338) & R & ~ok] = 1 / 115.0
inv3 = np.clip(inv3, 1 / 400.0, 1 / 4.0)
# 뒤쪽 보조 층: 나무 처리 전 깊이를 부드럽게 (앞층 틈을 메우는 용도)
back = np.where(R, inv3, 0).astype(np.float32)
wsum = cv2.GaussianBlur(R.astype(np.float32), (0, 0), 6)
back = cv2.GaussianBlur(back, (0, 0), 6) / np.maximum(wsum, 1e-4)
back = np.where(R, back, 0) * 0.985          # 약간 뒤로
np.save(f'{S}/proj/invdepth_back.npy', back.astype(np.float32))
# 나무: 화단 판(북쪽 y=5.0, 서쪽 x=-9.3)에 세움
vm = veg[lbl] & R
o = org
dx, dy = dirs[..., 0], dirs[..., 1]
with np.errstate(divide='ignore', invalid='ignore'):
    tn = (5.0 - o[1]) / dy
    xn = o[0] + tn * dx
    tw = (-9.3 - o[0]) / dx
    yw = o[1] + tw * dy
tn = np.where((tn > 0) & (xn > -6) & (xn < 46), tn, np.inf)
tw = np.where((tw > 0) & (yw > -46) & (yw < 3), tw, np.inf)
tt = np.minimum(tn, tw)
cur = 1 / inv3
tree_d = np.where(np.isfinite(tt) & (tt < cur), tt, cur)
inv3 = np.where(vm, 1 / tree_d, inv3)
# 운동장 울타리 기준 정리: 울타리 면을 지나 위로 보이는 것은 울타리보다 멀리,
# 울타리 아래로 보이는 것은 운동장 바닥(z=0)에 정확히
dz = dirs[..., 2]
with np.errstate(divide='ignore', invalid='ignore'):
    t_n = (1.16 - o[1]) / dy
    xn_ = o[0] + t_n * dx
    t_w = (-5.6 - o[0]) / dx
    yw_ = o[1] + t_w * dy
    t_g = -o[2] / dz
t_n = np.where((t_n > 0) & (xn_ > -5.7) & (xn_ < 66), t_n, np.inf)
t_w = np.where((t_w > 0) & (yw_ > -46.5) & (yw_ < 1.2), t_w, np.inf)
t_f = np.minimum(t_n, t_w)
z_f = o[2] + t_f * dz
above = np.isfinite(t_f) & (z_f >= 0)
ground = np.isfinite(t_g) & (t_g > 0) & ~above
inv3 = np.where(R & above, np.minimum(inv3, 1 / t_f), inv3)
inv3 = np.where(R & ground, 1 / t_g, inv3)
np.save(f'{S}/proj/fence_above.npy', above)
inv3[~R] = 0
# 메쉬는 실루엣보다 3픽셀 넓게 (가장자리는 4배 해상도 알파로 자름)
Rm = (cv2.dilate(R.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0) & ~over
dist2, nl2 = cv2.distanceTransformWithLabels((~R).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
ry, rx = np.nonzero(R)
src = np.zeros(nl2.max() + 1, np.float64)
src[nl2[ry, rx]] = inv3[ry, rx]
fill = src[nl2]
inv3 = np.where(R, inv3, np.where(Rm, fill, 0))
np.save(f'{S}/proj/invdepth.npy', inv3.astype(np.float32))
np.save(f'{S}/proj/mask_mesh.npy', Rm)
# 확인용 그림
vis = np.zeros((H, W, 3), np.uint8)
dd = np.where(R, 1 / np.maximum(inv3, 1e-6), 0)
norm = np.clip((np.log(np.maximum(dd, 1)) - np.log(5)) / (np.log(130) - np.log(5)), 0, 1)
col = cv2.applyColorMap((255 * (1 - norm)).astype(np.uint8), cv2.COLORMAP_TURBO)[..., ::-1]
vis[R] = col[R]
out = (0.45 * ph + 0.55 * vis).astype(np.uint8)
Image.fromarray(out).save(f'{S}/proj/depthvis.png')
print('superpixels', n, 'known', known.sum(), 'veg', veg.sum(), 'unknown px', int((R & ~ok).sum()))
