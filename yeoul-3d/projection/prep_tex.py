"""투영용 텍스처: AI 4배 + 일반 4배를 섞은 건물 사진, 글씨/건물을 지운 하늘."""
import sys, numpy as np, cv2
from PIL import Image
S = sys.argv[1]
ph = Image.open(f'{S}/school/main_img.png').convert('RGB')
ai = np.asarray(Image.open(f'{S}/proj/photo_x4_ai.png')).astype(np.float32)
lz = np.asarray(ph.resize(ai.shape[1::-1], Image.LANCZOS)).astype(np.float32)
tex = np.clip(0.72 * ai + 0.28 * lz, 0, 255).astype(np.uint8)
Image.fromarray(tex).save(f'{S}/proj/tex_photo.png')
a = np.asarray(ph).astype(np.float32)
fg = np.load(f'{S}/proj/mask_fg.npy')
txt = np.load(f'{S}/proj/mask_text.npy')
over = np.load(f'{S}/proj/mask_overlay.npy')
m = (cv2.dilate(fg.astype(np.uint8), np.ones((21, 21), np.uint8)) > 0) | (cv2.dilate(txt.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0)
H, W = m.shape
# 건물 뒤 하늘: 각 열에서 건물 위쪽 깨끗한 하늘 색을 가져와 아래로 채운다 (건물 색이 번지지 않게)
sky = a.copy()
top_col = np.zeros((W, 3), np.float32)
for x in range(W):
    col = m[:, x]
    ys = np.nonzero(~col)[0]
    ys = ys[ys < (np.argmax(col) if col.any() else H)]
    top_col[x] = a[ys[-12:], x].mean(0) if ys.size >= 8 else np.nan
# 비어 있는 열은 옆 열 값으로
good = ~np.isnan(top_col[:, 0])
for c in range(3):
    top_col[:, c] = np.interp(np.arange(W), np.nonzero(good)[0], top_col[good, c])
top_col = cv2.GaussianBlur(top_col[None], (0, 0), 25)[0]
for x in range(W):
    sky[m[:, x], x] = top_col[x]
sky = np.where(m[..., None], cv2.GaussianBlur(sky, (0, 0), 3), a)
# 글씨 자리는 주변 하늘로 (작은 영역이라 inpaint 로 충분)
tm = (cv2.dilate(txt.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0) & ~m
sk8 = cv2.inpaint(np.clip(sky, 0, 255).astype(np.uint8), tm.astype(np.uint8) * 255, 9, cv2.INPAINT_TELEA)
Image.fromarray(sk8).resize(ai.shape[1::-1], Image.LANCZOS).save(f'{S}/proj/tex_sky.png')
# 4배 해상도 실루엣 알파: 사진을 기준으로 한 가이드 필터로 경계를 사진 가장자리에 맞춤
fgm = np.load(f'{S}/proj/mask_fg.npy').astype(np.float32)
up = cv2.resize(fgm, (tex.shape[1], tex.shape[0]), interpolation=cv2.INTER_LINEAR)
guide = tex.astype(np.float32) / 255.0
al = cv2.ximgproc.guidedFilter(guide, up, 6, 1e-3)
al = np.clip((al - 0.5) * 1.6 + 0.5, 0, 1)
Image.fromarray((al * 255 + 0.5).astype(np.uint8)).save(f'{S}/proj/tex_alpha.png')
print('tex ok', tex.shape)
