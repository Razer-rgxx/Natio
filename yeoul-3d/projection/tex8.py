"""현관 진입 컷용 8배 텍스처.

카메라가 현관에 가장 가까이 가므로, 현관 주변(원본 760~1110 x 240~405)만
AI 확대를 한 번 더(4배 결과를 다시 4배 → 16배) 돌린 것을 8배로 내려 쓰고,
나머지는 기존 4배 텍스처를 8배로 늘인다. 뒤 판 텍스처도 같은 방식으로 맞춘다.
입력: tex_photo.png, tex_back_e.png, back_fill_e.npy, entr_x16_ai.png
      (entr_x16_ai.png = upscale.py photo_x4_ai.png 출력 3040,960,4440,1620)
출력: tex_photo8.png, tex_back_e8.png
"""
import sys, numpy as np, cv2
from PIL import Image

S = sys.argv[1]
CX0, CY0, CX1, CY1 = 760, 240, 1110, 405          # 16배 영역 (원본 좌표)
t4 = np.asarray(Image.open(f'{S}/proj/tex_photo.png').convert('RGB'))
H4, W4 = t4.shape[:2]
W1 = W4 // 4
up8 = cv2.resize(t4, (W4 * 2, H4 * 2), interpolation=cv2.INTER_LANCZOS4)
a16 = np.asarray(Image.open(f'{S}/proj/entr_x16_ai.png').convert('RGB'))
w8, h8 = (CX1 - CX0) * 8, (CY1 - CY0) * 8
ai8 = cv2.resize(a16, (w8, h8), interpolation=cv2.INTER_AREA).astype(np.float32)
x0, y0 = CX0 * 8, CY0 * 8
base = up8[y0:y0 + h8, x0:x0 + w8].astype(np.float32)
mix = 0.72 * ai8 + 0.28 * base                       # 4배 텍스처와 같은 비율
# 가장자리 48픽셀은 서서히 섞음
ry = np.minimum(np.arange(h8), np.arange(h8)[::-1])
rx = np.minimum(np.arange(w8), np.arange(w8)[::-1])
fe = np.clip(np.minimum(ry[:, None], rx[None, :]) / 48.0, 0, 1)[..., None]
out = up8.copy()
out[y0:y0 + h8, x0:x0 + w8] = np.clip(base * (1 - fe) + mix * fe, 0, 255).astype(np.uint8)
Image.fromarray(out).save(f'{S}/proj/tex_photo8.png', compress_level=1)

# 뒤 판: 채운 자리는 기존(4배) 채움을 늘여 쓰고, 나머지는 새 8배 사진
b4 = np.asarray(Image.open(f'{S}/proj/tex_back_e.png').convert('RGB'))
b8 = cv2.resize(b4, (W4 * 2, H4 * 2), interpolation=cv2.INTER_LANCZOS4).astype(np.float32)
hole = np.load(f'{S}/proj/back_fill_e.npy').astype(np.float32)
h8m = cv2.resize(hole, (W4 * 2, H4 * 2), interpolation=cv2.INTER_LINEAR)
h8m = cv2.GaussianBlur(h8m, (0, 0), 4)[..., None]
bk = np.clip(out.astype(np.float32) * (1 - h8m) + b8 * h8m, 0, 255).astype(np.uint8)
Image.fromarray(bk).save(f'{S}/proj/tex_back_e8.png', compress_level=1)
print('tex8', out.shape)
