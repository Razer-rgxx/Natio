"""4xNomosWebPhoto (ESRGAN, ONNX) 로 타일 단위 4배 확대."""
import os, sys, time
import numpy as np
import onnxruntime as ort
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
crop = tuple(int(v) for v in sys.argv[3].split(',')) if len(sys.argv) > 3 else None
so = ort.SessionOptions(); so.intra_op_num_threads = 4
sess = ort.InferenceSession(os.environ.get('NOMOS_ONNX', 'models/nomos.onnx'), so, providers=['CPUExecutionProvider'])
im = Image.open(src).convert('RGB')
if crop:
    im = im.crop(crop)
a = np.asarray(im).astype(np.float32) / 255.0
H, W, _ = a.shape
T, P, K = 160, 16, 4
out = np.zeros((H * K, W * K, 3), np.float32)
wsum = np.zeros((H * K, W * K, 1), np.float32)
t0 = time.time()
ys = list(range(0, max(H - P * 2, 1), T - 2 * P)) or [0]
xs = list(range(0, max(W - P * 2, 1), T - 2 * P)) or [0]
for y in ys:
    for x in xs:
        y0, x0 = min(y, max(H - T, 0)), min(x, max(W - T, 0))
        tile = a[y0:y0 + T, x0:x0 + T]
        r = sess.run(None, {'input': tile.transpose(2, 0, 1)[None]})[0][0].transpose(1, 2, 0)
        h, w = tile.shape[:2]
        # 가장자리를 부드럽게 섞기 위한 가중치
        wy = np.minimum(np.arange(h * K) + 1, np.arange(h * K)[::-1] + 1).astype(np.float32)
        wx = np.minimum(np.arange(w * K) + 1, np.arange(w * K)[::-1] + 1).astype(np.float32)
        wgt = np.minimum(np.minimum(wy[:, None], P * K), np.minimum(wx[None, :], P * K))[..., None]
        out[y0 * K:(y0 + h) * K, x0 * K:(x0 + w) * K] += r * wgt
        wsum[y0 * K:(y0 + h) * K, x0 * K:(x0 + w) * K] += wgt
res = np.clip(out / np.maximum(wsum, 1e-6), 0, 1)
Image.fromarray((res * 255 + 0.5).astype(np.uint8)).save(dst)
print('done', res.shape, round(time.time() - t0, 1), 's')
