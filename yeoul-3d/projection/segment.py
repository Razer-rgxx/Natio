"""사진에서 하늘/건물 분리 (GrabCut, 모델 실루엣을 씨앗으로)."""
import sys, numpy as np, cv2
from PIL import Image
S = sys.argv[1]
ph = np.asarray(Image.open(f'{S}/school/main_img.png').convert('RGB'))
H, W = ph.shape[:2]
d = np.load(f'{S}/proj/cast_full.npz')
model = np.isfinite(d['depth'])
hsv = cv2.cvtColor(ph, cv2.COLOR_RGB2HSV)
skyish = (hsv[..., 2] > 185) & (hsv[..., 1] < 60)
# 배너 덧그림(글씨, 꽃) 영역
over = np.zeros((H, W), np.uint8)
txt = np.zeros((H, W), np.uint8)
band = (np.arange(H)[:, None] >= 28) & (np.arange(H)[:, None] <= 82) & (np.arange(W)[None, :] >= 140) & (np.arange(W)[None, :] <= 790)
txt[band & ~skyish] = 1
txt = cv2.dilate(txt, np.ones((5, 5), np.uint8))
over[(np.arange(H)[:, None] > 232) & (np.arange(W)[None, :] < 236)] = 1
over[:, :112] = 1
over[395:, 1370:] = 1
np.save(f'{S}/proj/mask_text.npy', txt > 0)
np.save(f'{S}/proj/mask_overlay.npy', over > 0)
gc = np.full((H, W), cv2.GC_PR_BGD, np.uint8)
gc[model] = cv2.GC_PR_FGD
far = cv2.distanceTransform((~model).astype(np.uint8), cv2.DIST_L2, 5)
gc[(far > 70) & skyish & (np.arange(H)[:, None] < 300)] = cv2.GC_BGD
gc[:22, :] = cv2.GC_BGD
inner = cv2.distanceTransform(model.astype(np.uint8), cv2.DIST_L2, 5)
gc[inner > 14] = cv2.GC_FGD
gc[388:, :] = cv2.GC_FGD                      # 운동장 바닥
gc[txt > 0] = cv2.GC_BGD
yy, xx = np.mgrid[0:H, 0:W]
gc[(xx > 1342) & (yy < 212) & skyish] = cv2.GC_BGD          # A동 오른쪽 하늘
gc[(xx > 1310) & (xx < 1346) & (yy > 80) & (yy < 112) & skyish] = cv2.GC_BGD
gc[(xx < 240) & (yy < 235) & skyish] = cv2.GC_BGD           # 맨 왼쪽 하늘(모델이 사진보다 넓음)
# 옥상 구조물(계단실 등): 모델에 없어서 하늘로 잡히던 곳
for x0, y0, x1, y1 in ((174, 136, 230, 168), (748, 62, 838, 114), (860, 26, 980, 70), (1098, 0, 1168, 16)):
    gc[y0:y1, x0:x1] = np.where(gc[y0:y1, x0:x1] == cv2.GC_BGD, cv2.GC_PR_FGD, gc[y0:y1, x0:x1])
    gc[y0:y1, x0:x1][gc[y0:y1, x0:x1] == cv2.GC_PR_BGD] = cv2.GC_PR_FGD
    gc[y0 + 5:y1 - 4, x0 + 5:x1 - 5] = cv2.GC_FGD
bgm, fgm = np.zeros((1, 65), np.float64), np.zeros((1, 65), np.float64)
img = cv2.cvtColor(ph, cv2.COLOR_RGB2BGR)
cv2.grabCut(img, gc, None, bgm, fgm, 6, cv2.GC_INIT_WITH_MASK)
fg = (gc == cv2.GC_FGD) | (gc == cv2.GC_PR_FGD)
fg = cv2.morphologyEx(fg.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)) > 0
np.save(f'{S}/proj/mask_fg.npy', fg)
o = ph.copy().astype(np.float32)
o[~fg] = o[~fg] * 0.35 + np.array([0, 90, 255]) * 0.65
Image.fromarray(o.astype(np.uint8)).save(f'{S}/proj/seg0.png')
print('fg frac', fg.mean())
