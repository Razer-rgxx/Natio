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
trees = (poly([(640, 322), (690, 318), (760, 322), (836, 326), (836, 400), (640, 400)])
         | poly([(996, 326), (1060, 318), (1200, 318), (1200, 400), (996, 400)]))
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


inv = fill_from(wide & ~stray, inv, stray)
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

# 텍스처: 원본 해상도에서 앞 물체를 지우고(FSR) 4배로 올려 구멍 자리만 바꿔 넣는다
tex = np.asarray(Image.open(f'{S}/proj/tex_photo.png').convert('RGB'))
k = tex.shape[1] // W
bx0, by0, bx1, by1 = WX0 - 16, WY0 - 16, min(W, WX1 + 16), H
hole = (cv2.dilate(fm, np.ones((5, 5), np.uint8)) > 0)[by0:by1, bx0:bx1]
src = ph[by0:by1, bx0:bx1].copy()
dst = np.zeros_like(src)
cv2.xphoto.inpaint(src, (~hole).astype(np.uint8), dst, cv2.xphoto.INPAINT_FSR_FAST)
dst = cv2.GaussianBlur(dst, (0, 0), 0.8)
up = cv2.resize(dst, ((bx1 - bx0) * k, (by1 - by0) * k), interpolation=cv2.INTER_CUBIC)
h4 = cv2.resize(hole.astype(np.float32), ((bx1 - bx0) * k, (by1 - by0) * k), interpolation=cv2.INTER_LINEAR)
h4 = cv2.GaussianBlur(h4, (0, 0), 2)[..., None]
out = tex.copy()
reg = out[by0 * k:by1 * k, bx0 * k:bx1 * k].astype(np.float32)
out[by0 * k:by1 * k, bx0 * k:bx1 * k] = np.clip(reg * (1 - h4) + up * h4, 0, 255).astype(np.uint8)
Image.fromarray(out).save(f'{S}/proj/tex_back_e.png', compress_level=1)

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
