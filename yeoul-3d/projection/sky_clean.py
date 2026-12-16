"""하늘 텍스처 위쪽 띠 정리 (tex_sky_clean.png).
사진 맨 윗줄에 걸친 안테나·피뢰침 같은 것은, 카메라가 사진보다 위를 볼 때 텍스처 끝이
위로 늘어나(EXTEND) 하늘에 세로 줄이 된다. 위 10% 띠를 위로 갈수록 가로로 매우 흐린
하늘색으로 바꿔 끝줄을 깨끗하게 한다. (스윙 컷처럼 위를 올려다볼 때 사용: SKYTEX)
사용: python sky_clean.py S
"""
import sys
import numpy as np
from PIL import Image

S = sys.argv[1] if len(sys.argv) > 1 else '/tmp/claude-0/s/501561820626/scratchpad'
im = Image.open(f'{S}/proj/tex_sky.png').convert('RGB')
a = np.asarray(im).astype(np.float32)
H, W, _ = a.shape
band = int(H * 0.10)
top = a[:band]
smooth = np.asarray(Image.fromarray(top.astype(np.uint8)).resize((max(W // 200, 2), band), Image.BOX)
                    .resize((W, band), Image.BICUBIC)).astype(np.float32)
w = np.clip(1 - np.arange(band) / band, 0, 1)[:, None, None] ** 0.7
a[:band] = smooth * w + top * (1 - w)
Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(f'{S}/proj/tex_sky_clean.png')
print('ok', band)
