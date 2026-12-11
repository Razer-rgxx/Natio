"""현관 주변을 층으로 나눈다 (현관 안으로 들어가는 컷용).

사진 한 장에서 자동으로 잡은 깊이는 현관 캐노피(초록 지붕)를 나무로 오인해
점점이 흩어 놓았다. 여기서는 사진에서 짚은 영역으로 현관을 세 판으로 정리한다.
  - 캐노피·기둥:        y = Y_CANOPY  (현관 앞 기둥 줄)
  - 난간·단 앞벽·계단:  y = Y_RAIL
  - 그 밖(현관문·벽):   y = Y_FACADE  (건물 정면)
앞 판은 뒤 판과 찢어 두고, 뒤 판에는 앞 물체를 지운(inpaint) 사진을 입혀
카메라가 다가갈 때 기둥 뒤로 벽·문이 드러나게 한다.

출력: invdepth_e.npy, front_e.npy(앞 물체 라벨), back_e.npy(뒤 판 범위),
      invdepth_back_e.npy, tex_back_e.png
"""
import sys, numpy as np, cv2
from PIL import Image

S = sys.argv[1]
Y_FACADE, Y_CANOPY, Y_RAIL = 9.7, 6.0, 5.5
X0, X1, Y0, Y1 = 826, 1060, 296, 401          # 현관 창 (원본 사진 좌표)
WX0, WX1, WY0 = 640, 1200, 236                # 나무·가로등까지 넓힌 창

ph = np.asarray(Image.open(f'{S}/school/main_img.png').convert('RGB'))
H, W = ph.shape[:2]
d = np.load(f'{S}/proj/cast_best.npz')
o, dirs = d['origin'].astype(np.float64), d['dirs'].astype(np.float64)
inv = np.load(f'{S}/proj/invdepth.npy').astype(np.float64)
R = np.load(f'{S}/proj/mask_mesh.npy')
yy, xx = np.mgrid[0:H, 0:W]
win = (xx >= X0) & (xx < X1) & (yy >= Y0) & (yy < Y1)


def plane_inv(Y):
    with np.errstate(divide='ignore', invalid='ignore'):
        t = (Y - o[1]) / dirs[..., 1]
    return np.where(t > 0, 1.0 / t, 0.0)


def box(x0, y0, x1, y1):
    return (xx >= x0) & (xx <= x1) & (yy >= y0) & (yy <= y1)


def poly(pts):
    m = np.zeros((H, W), np.uint8)
    cv2.fillPoly(m, [np.array(pts, np.int32)], 1)
    return m > 0


hsv = cv2.cvtColor(ph, cv2.COLOR_RGB2HSV)
hue, sat = hsv[..., 0].astype(int), hsv[..., 1].astype(int)
colored = (hue >= 14) & (hue <= 95) & (sat >= 55)          # 초록 판·노란 보
can_area = poly([(843, 317), (870, 310), (905, 310), (935, 309), (962, 312), (978, 318),
                 (988, 330), (987, 341), (962, 337), (935, 340), (893, 341), (870, 333), (843, 326)])
canopy = can_area & (colored | box(895, 328, 975, 338))     # 아래 테두리(어두운 띠)까지
canopy = cv2.morphologyEx(canopy.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8)) > 0
pillars = (box(881, 336, 892, 381) | box(924, 331, 936, 381) | box(971, 301, 984, 381)
           | box(879, 308, 889, 318) | box(923, 305, 932, 315))
rail = (box(852, 378, 963, 392)                               # 앞 난간
        | poly([(831, 386), (846, 373), (872, 373), (872, 392), (831, 392)])   # 왼쪽 계단 난간
        | box(836, 390, 958, 399)                             # 단 앞벽·왼쪽 계단
        | box(955, 389, 977, 400)                             # 오른쪽 계단
        | box(977, 368, 1023, 391) | box(977, 383, 1008, 400))  # 오른쪽 옆 계단·난간
front = np.zeros((H, W), np.uint8)
front[rail & win] = 2
front[(canopy | pillars) & win] = 1

# 현관 양옆: 초록 창틀이 나무로 오인돼 화단 판(y=5)으로 튀어나온 조각들을 벽으로 되돌린다
dep0 = 1.0 / np.maximum(inv, 1e-9)
Yw = o[1] + dirs[..., 1] * dep0
trees = ((poly([(640, 322), (690, 318), (760, 322), (836, 326), (836, 400), (640, 400)])
          | poly([(996, 326), (1060, 318), (1200, 318), (1200, 400), (996, 400)]))
         & ~box(676, 328, 856, 352))                                # 파란 차양은 벽에 붙어 있음
# 다각형 안에서도 실제 잎 색(초록, 너무 밝지 않음)인 곳만 나무로 본다
val = hsv[..., 2].astype(int)
leaf = ((hue >= 25) & (hue <= 95) & (sat >= 45) & (val < 215)).astype(np.uint8)
leaf = cv2.dilate(cv2.morphologyEx(leaf, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)), np.ones((3, 3), np.uint8)) > 0
trees &= leaf
lamps = (box(700, 304, 734, 319) | box(715, 317, 723, 396)          # 왼쪽 태양광 가로등
         | box(1082, 268, 1130, 286) | box(1090, 286, 1110, 312) | box(1101, 300, 1110, 396))
ground_rows = yy >= 399
wide = (xx >= WX0) & (xx < WX1) & (yy >= WY0) & ~ground_rows & R
stray = wide & (yy < 386) & (Yw < 8.7) & ~trees & ~lamps


def fill_from(valid, val, holes):
    """valid 픽셀의 val 로 holes 를 채움 (작은 번짐부터 큰 번짐까지)."""
    out = val.copy()
    todo = holes.copy()
    for sig in (5, 12, 30, 80):
        num = cv2.GaussianBlur((val * valid).astype(np.float32), (0, 0), sig)
        den = cv2.GaussianBlur(valid.astype(np.float32), (0, 0), sig)
        ok = todo & (den > 0.02)
        out[ok] = (num / np.maximum(den, 1e-6))[ok]
        todo &= ~ok
    return out


inv = fill_from(wide & ~stray & ~trees & ~lamps & (Yw >= 8.7), inv, stray)   # 벽 깊이로만 채움
print('stray fixed', int(stray.sum()))
inv_f = plane_inv(Y_FACADE)
inv_c = plane_inv(Y_CANOPY)
inv_r = plane_inv(Y_RAIL)
cur = 1.0 / np.maximum(inv, 1e-9)
Yc = o[1] + dirs[..., 1] * cur
veg = wide & (front == 0) & (trees | lamps) & (Yc < 8.7)          # 벽보다 1 m 넘게 앞 = 나무·가로등
new = inv.copy()
fac = win & R & (front == 0) & ~veg & ~ground_rows
new[fac] = inv_f[fac]
new[front == 1] = inv_c[front == 1]
new[front == 2] = inv_r[front == 2]
front[veg] = 3
np.save(f'{S}/proj/invdepth_e.npy', new.astype(np.float32))
np.save(f'{S}/proj/front_e.npy', front)

# 뒤 판: 앞 물체 자리(+여유)에 건물 정면을 깔고, 텍스처는 앞 물체를 지운 사진
fm = (front > 0).astype(np.uint8)
back = (cv2.dilate(fm, np.ones((9, 9), np.uint8)) > 0) & wide
np.save(f'{S}/proj/back_e.npy', back)
inv_bg = fill_from(wide & (front == 0), new, back)               # 주변 벽 깊이를 이어 붙임
inv_bg = np.where(win, inv_f, inv_bg)                            # 현관 창 안은 정면 평면
inv_b = np.where(back, np.minimum(inv_bg, new) / 1.004, 0.0)     # 앞 물체보다 항상 뒤
np.save(f'{S}/proj/invdepth_back_e.npy', inv_b.astype(np.float32))

# 텍스처: 앞 물체 뒤를 원본 해상도에서 채우고 4배로 올려 구멍 자리만 바꿔 넣는다.
#  - 기둥 뒤: 양옆 벽·문틀을 가로로 이어 붙임 (문틀의 가로줄이 이어짐)
#  - 캐노피 뒤: 위(2층 벽)와 아래(문 위) 사이를 세로로 이어 붙임
#  - 난간·단 뒤: 바로 위(문 아래쪽)를 아래로 늘임
#  - 나무·가로등 뒤: 주변에서 무늬를 이어 채움(FSR)


def fill_dir(img, hole, valid, axis, reach=30, only_prev=False):
    a = (img if axis == 1 else img.transpose(1, 0, 2)).astype(np.float32).copy()
    h = hole if axis == 1 else hole.T
    v = valid if axis == 1 else valid.T
    done = np.zeros_like(h)
    for y in range(h.shape[0]):
        xs = np.nonzero(h[y])[0]
        if xs.size == 0:
            continue
        cut = np.nonzero(np.diff(xs) > 1)[0]
        for s0, e0 in zip(np.r_[xs[0], xs[cut + 1]], np.r_[xs[cut], xs[-1]]):
            L = next((x for x in range(s0 - 1, max(s0 - 1 - reach, -1), -1) if v[y, x]), None)
            Rr = None if only_prev else next((x for x in range(e0 + 1, min(e0 + 1 + reach, h.shape[1])) if v[y, x]), None)
            if L is None and Rr is None:
                continue
            if L is None or Rr is None:
                a[y, s0:e0 + 1] = a[y, L if Rr is None else Rr]
            else:
                tt = ((np.arange(s0, e0 + 1) - L) / (Rr - L))[:, None]
                a[y, s0:e0 + 1] = a[y, L] * (1 - tt) + a[y, Rr] * tt
            done[y, s0:e0 + 1] = True
    if axis == 0:
        a, done = a.transpose(1, 0, 2), done.T
    return a, done


def fill_up_copy(img, hole, valid):
    """세로 구멍 줄마다, 구멍 높이만큼 위쪽에 있는 벽을 그대로 내려 복사 (벽 무늬 유지)."""
    a = img.copy()
    done = np.zeros_like(hole)
    for x in range(hole.shape[1]):
        ys_ = np.nonzero(hole[:, x])[0]
        if ys_.size == 0:
            continue
        cut = np.nonzero(np.diff(ys_) > 1)[0]
        for s0, e0 in zip(np.r_[ys_[0], ys_[cut + 1]], np.r_[ys_[cut], ys_[-1]]):
            L = e0 - s0 + 2
            if s0 - L < 0:
                continue
            srcr = np.arange(s0, e0 + 1) - L
            ok = valid[srcr, x]
            a[np.arange(s0, e0 + 1)[ok], x] = a[srcr[ok], x]
            done[np.arange(s0, e0 + 1)[ok], x] = True
    return a, done


tex = np.asarray(Image.open(f'{S}/proj/tex_photo.png').convert('RGB'))
k = tex.shape[1] // W
bx0, by0, bx1, by1 = WX0 - 16, WY0 - 16, min(W, WX1 + 16), H
cr = (slice(by0, by1), slice(bx0, bx1))
d3 = np.ones((3, 3), np.uint8)
hP = cv2.dilate((pillars & win).astype(np.uint8), d3)[cr] > 0
hC = (cv2.dilate(((front == 1) & ~pillars).astype(np.uint8), d3)[cr] > 0) & ~hP
hR = (cv2.dilate((front == 2).astype(np.uint8), d3)[cr] > 0) & ~hP & ~hC
hT = (cv2.dilate((front == 3).astype(np.uint8), np.ones((5, 5), np.uint8))[cr] > 0) & ~hP & ~hC & ~hR
hole = hP | hC | hR | hT
img = ph[cr].astype(np.float32)
left = hole.copy()
img, dn = fill_dir(img, hP, ~hole, axis=1, reach=25)
left &= ~dn
img, dn = fill_up_copy(img, hC, ~left)                  # 캐노피 뒤: 바로 위 벽 무늬를 내려 복사
left &= ~dn
img, dn = fill_dir(img, hC & left, ~left, axis=0, reach=40)
left &= ~dn
img, dn = fill_dir(img, hR, ~left, axis=0, reach=40, only_prev=True)
left &= ~dn
src = np.ascontiguousarray(np.clip(img, 0, 255).astype(np.uint8))
print('fill: directional', int((hole & ~left).sum()), 'FSR', int(left.sum()), 'mean', src[hole & ~left].mean(0).round(1))
dst = np.zeros_like(src)
cv2.xphoto.inpaint(src, (~left).astype(np.uint8), dst, cv2.xphoto.INPAINT_FSR_FAST)
dst = np.where(hole[..., None], cv2.GaussianBlur(dst, (0, 0), 0.7), dst)
up = cv2.resize(dst, ((bx1 - bx0) * k, (by1 - by0) * k), interpolation=cv2.INTER_CUBIC)
h4 = cv2.resize(hole.astype(np.float32), ((bx1 - bx0) * k, (by1 - by0) * k), interpolation=cv2.INTER_LINEAR)
h4 = cv2.GaussianBlur(h4, (0, 0), 2)[..., None]
out = tex.copy()
reg = out[by0 * k:by1 * k, bx0 * k:bx1 * k].astype(np.float32)
out[by0 * k:by1 * k, bx0 * k:bx1 * k] = np.clip(reg * (1 - h4) + up * h4, 0, 255).astype(np.uint8)
Image.fromarray(out).save(f'{S}/proj/tex_back_e.png', compress_level=1)
np.save(f'{S}/proj/back_fill_e.npy', np.pad(hole, ((by0, H - by1), (bx0, W - bx1))))
Image.fromarray(dst).save(f'{S}/proj/back_fill_e_1x.png')

# 확인용
vis = ph.copy()
colr = {1: (255, 0, 255), 2: (0, 200, 255), 3: (40, 255, 40)}
for kk, c in colr.items():
    vis[front == kk] = (0.4 * vis[front == kk] + 0.6 * np.array(c)).astype(np.uint8)
Image.fromarray(vis[WY0:H, WX0:WX1]).resize(((WX1 - WX0) * 2, (H - WY0) * 2), Image.NEAREST) \
    .save(f'{S}/proj/entr_layers.png')
Image.fromarray(out[WY0 * k:H * k, WX0 * k:WX1 * k]).resize(((WX1 - WX0) * 2, (H - WY0) * 2), Image.LANCZOS) \
    .save(f'{S}/proj/entr_back.png')
print('front px', {kk: int((front == kk).sum()) for kk in (1, 2, 3)}, 'back px', int(back.sum()))
