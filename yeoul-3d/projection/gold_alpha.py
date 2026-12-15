"""노을 하늘용 알파 (tex_alpha_gold.png).

원본 사진의 하늘은 거의 흰색이라, 하늘을 오려낼 때 지붕 위에 흰 하늘 조각
(네모난 덩어리)과 건물 가장자리의 흰 테두리가 조금 남아 있다. 흰 하늘 위에서는
안 보이지만 노을 하늘 위에서는 흰 얼룩으로 보이므로 지운다.

  1) 아래 상자 안: 투명 영역에 이어진 '거의 흰색' 픽셀을 모두 투명으로 (하늘 조각)
  2) 사진 전체: 투명 영역에서 EDGE 픽셀(4배 해상도) 안쪽의 거의 흰색 픽셀만 투명으로
  3) 테두리를 1px 부드럽게

사용: python gold_alpha.py S  ($S/proj/tex_photo.png, tex_alpha.png → tex_alpha_gold.png)
"""
import os
import sys
import numpy as np
import cv2

S = sys.argv[1] if len(sys.argv) > 1 else os.environ.get('S', '/tmp/claude-0/s/501561820626/scratchpad')
P = f'{S}/proj'
K = 4                       # 텍스처 = 사진(1400x420)의 4배
EDGE = int(os.environ.get('EDGE', '10'))

ph = cv2.imread(f'{P}/tex_photo.png')[..., ::-1].astype(np.int16)
al = cv2.imread(f'{P}/tex_alpha.png', cv2.IMREAD_GRAYSCALE)
mn, mx = ph.min(2), ph.max(2)
whiteish = (mn >= 200) & (mx - mn <= 40)          # 하늘 흰색/밝은 회색
transp = al < 128
# 씨앗은 큰 하늘만 (건물 안의 작은 구멍에서 번지지 않게)
nl, lab, st, _ = cv2.connectedComponentsWithStats(transp.astype(np.uint8), 8)
sky = np.isin(lab, [i for i in range(1, nl) if st[i, cv2.CC_STAT_AREA] > 20000])

# 1x 좌표 (x0, y0, x1, y1): 지붕 위에 남은 하늘 조각
BOXES = [(745, 58, 840, 86),     # 왼쪽 계단탑 위
         (860, 26, 982, 56),     # 가운데 탑 위
         (1100, 0, 1170, 18),    # 오른쪽 위 끝
         (228, 118, 256, 160),   # 원통 왼쪽
         (440, 150, 462, 170)]   # 원통 오른쪽
box = np.zeros_like(transp)
for x0, y0, x1, y1 in BOXES:
    box[y0 * K:y1 * K, x0 * K:x1 * K] = True

# 1) 상자 안: 투명에서 흰 픽셀을 따라 번지기 (연결된 것만)
seed = sky.copy()
grow = whiteish & box
cur = seed
ker = np.ones((3, 3), np.uint8)
for _ in range(400):
    nxt = cur | (cv2.dilate(cur.astype(np.uint8), ker).astype(bool) & grow)
    if (nxt == cur).all():
        break
    cur = nxt
# 상자 안의 작은 회색 네모(하늘 압축 잔상)도 같이
grayish = (mx - mn <= 25) & (mn >= 120) & box & ~transp
gl = cv2.connectedComponentsWithStats(grayish.astype(np.uint8), 8)
for i in range(1, gl[0]):
    if gl[2][i, cv2.CC_STAT_AREA] < (12 * K) ** 2:
        comp = gl[1] == i
        if (cv2.dilate(comp.astype(np.uint8), ker, iterations=2).astype(bool) & cur).any():
            cur |= comp
# 통째로 지우는 상자: 떠 있는 회색 조각들
for x0, y0, x1, y1 in [(1100, 0, 1170, 22), (746, 58, 772, 74)]:
    cur[y0 * K:y1 * K, x0 * K:x1 * K] = True
removed_box = cur & ~transp

# 2) 전체: 하늘 가장자리 EDGE px 안의 흰 픽셀
dist = cv2.distanceTransform((~(cur & (sky | ~transp))).astype(np.uint8), cv2.DIST_L2, 3)
edge_white = (dist <= EDGE) & whiteish & ~cur
a = al.copy()
a[cur | edge_white] = 0

# 3) 부드럽게 (잘린 경계만)
soft = cv2.GaussianBlur(a.astype(np.float32), (0, 0), 1.2)
changed = cv2.dilate((removed_box | edge_white).astype(np.uint8), ker, iterations=3).astype(bool)
a = np.where(changed, np.minimum(a, soft), a).astype(np.uint8)
cv2.imwrite(f'{P}/tex_alpha_gold.png', a)
print('removed: box', int(removed_box.sum()), 'edge', int(edge_white.sum()),
      'of', int((al >= 128).sum()))

# 확인용: 자홍 배경 위 1x
o = ph * (a[..., None] / 255.0) + np.array([255, 0, 255]) * (1 - a[..., None] / 255.0)
o = cv2.resize(o.astype(np.uint8), (1400, 420), interpolation=cv2.INTER_AREA)
os.makedirs(f'{P}/g_st', exist_ok=True)
cv2.imwrite(f'{P}/g_st/alpha_gold.png', o[..., ::-1])
