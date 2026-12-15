"""노을 하늘 텍스처 (tex_sky_gold.png): 지평선은 따뜻한 살구색, 위로 갈수록 저녁 보라·하늘색.
사용: python sky_gold.py S     → $S/proj/tex_sky_gold.png (tex_sky.png 와 같은 1400x420 배치)
"""
import sys
import numpy as np
from PIL import Image

S = sys.argv[1] if len(sys.argv) > 1 else '/tmp/claude-0/s/501561820626/scratchpad'
H, W = 420, 1400
r = np.arange(H)[:, None].astype(np.float32)
el = 18.8 - (18.8 + 1.9) * (r / H)                    # 행 → 대략 고도(도)
keys = np.array([-2, 0, 3, 7, 12, 19], np.float32)
cols = np.array([[255, 206, 160], [255, 206, 160], [250, 200, 165],
                 [236, 196, 182], [200, 192, 212], [158, 172, 210]], np.float32)
img = np.stack([np.interp(el[:, 0], keys, cols[:, c]) for c in range(3)], 1)[:, None, :].repeat(W, 1)
# 해 쪽(왼쪽=서쪽)이 조금 더 밝고 따뜻하게
x = np.arange(W)[None, :, None] / W
img = img * (1 + 0.06 * (1 - x)) + np.array([6, 0, -6]) * (1 - x)
img += np.random.default_rng(3).normal(0, 0.6, img.shape)
Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(f'{S}/proj/tex_sky_gold.png')
print('ok')
