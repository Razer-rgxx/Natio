"""스윙 카메라가 사진 밖(흰 빈 곳)을 보는지 프레임마다 계산.
화면 왼쪽/오른쪽/아래 가장자리 점의 광선이 바닥이나 건물면에 닿는 곳이, 사진에 찍힌 범위
(또는 가까운 잔디판) 안인지 본다. 지붕선 위(하늘)는 괜찮다.
사용: python swcheck.py S projscene.py"""
import sys, math, re
import numpy as np
from scipy.interpolate import PchipInterpolator as Pc

S, src = sys.argv[1], sys.argv[2]
d = np.load(f'{S}/proj/cast_best.npz')
P = d['p']; org = d['origin'].astype(float); dirs = d['dirs'].astype(float)
inv = np.load(f'{S}/proj/invdepth_e.npy').astype(float)
dv = dirs[368, 908]; DOOR = org + dv * ((9.7 - org[1]) / dv[1])
code = open(src).read()
blk = code[code.index('SWING_T = '):code.index('_SWI = ')]
ns = {'math': math, 'np': np}
exec(blk, ns)
SW, T = ns['SW'], ns['SWING_T']
SWI = {k: Pc([a for a, _ in v], [b for _, b in v]) for k, v in SW.items()}
hdir = (DOOR - org)[:2] / np.linalg.norm((DOOR - org)[:2]); lat = np.array([hdir[1], -hdir[0]])
az = np.arctan2(dirs[..., 1], dirs[..., 0]); el = np.arctan2(dirs[..., 2], np.hypot(dirs[..., 0], dirs[..., 1]))
AZ0, AZ1 = az[210].min(), az[210].max()
EL0 = el[-1].max()          # 사진 아래 끝 고도
M = math.radians(1.0)       # 여유


def cam(sec):
    g = {k: float(f(min(max(sec, f.x[0]), f.x[-1]))) for k, f in SWI.items()}
    pos = org + (DOOR - org) * g['s']; pos[:2] += lat * g['lat']; pos[2] = g['z']
    yaw_d, pit = g['yaw'], g['pitch']
    w = min(max((sec - 12.9) / 1.1, 0.0), 1.0); w = w * w * (3 - 2 * w)
    if w > 0:
        to = DOOR - pos
        yaw_D = math.degrees(P[3] - math.atan2(to[1], to[0]))
        pit_D = math.degrees(math.atan2(to[2], math.hypot(to[0], to[1]))) + 0.5
        yaw_d = (1 - w) * yaw_d + w * yaw_D; pit = (1 - w) * pit + w * pit_D
    yaw = P[3] - math.radians(yaw_d); p = math.radians(pit); r = math.radians(g['roll']); hf = math.radians(g['hf'])
    f = np.array([math.cos(p) * math.cos(yaw), math.cos(p) * math.sin(yaw), math.sin(p)])
    rt = np.cross(f, [0, 0, 1]); rt /= np.linalg.norm(rt); up = np.cross(rt, f)
    rt2 = math.cos(r) * rt + math.sin(r) * up; up2 = -math.sin(r) * rt + math.cos(r) * up
    return pos, f, rt2, up2, hf, g


def bad_frac(sec, asp=1920 / 804):
    pos, f, rt, up, hf, g = cam(sec)
    th = math.tan(hf / 2)
    pts = [(-1, v) for v in np.linspace(-1, 1, 9)] + [(1, v) for v in np.linspace(-1, 1, 9)] + \
          [(u, -1) for u in np.linspace(-1, 1, 13)]
    bad = 0
    for u, v in pts:
        dvec = f + u * th * rt + v * th / asp * up
        dvec /= np.linalg.norm(dvec)
        # 건물면 (문을 지나는, 시선과 수직인 연직면)까지
        denom = dvec[0] * hdir[0] + dvec[1] * hdir[1]
        tf = ((DOOR[:2] - pos[:2]) @ hdir) / denom if denom > 1e-6 else 1e9
        tg = -pos[2] / dvec[2] if dvec[2] < -1e-6 else 1e9
        t = min(tf, tg)
        X = pos + dvec * t
        if t == tf and X[2] > 22:            # 지붕선 위: 하늘
            continue
        if t == tg and -8 < X[0] < 70 and -62 < X[1] < 1.1:
            continue                          # 잔디판 (사진 바닥 + 가까운 잔디)
        q = X - org
        a = math.atan2(q[1], q[0]); e = math.atan2(q[2], math.hypot(q[0], q[1]))
        if not (AZ0 + M < a < AZ1 - M):
            bad += 1
    return bad / len(pts)


if __name__ == '__main__':
    worst = []
    for i in range(int(T * 24)):
        sec = i / 24
        b = bad_frac(sec)
        if b > 0:
            worst.append((round(sec, 2), round(b, 2)))
    print('frames with outside view:', len(worst), 'of', int(T * 24))
    # 구간으로 요약
    if worst:
        runs = []; st = worst[0][0]; pr = st; mx = worst[0][1]
        for s_, b in worst[1:]:
            if s_ - pr > 0.05:
                runs.append((st, pr, mx)); st = s_; mx = b
            mx = max(mx, b); pr = s_
        runs.append((st, pr, mx))
        for a, b, m in runs:
            print(f'  {a:5.2f}-{b:5.2f}s  max {m:.2f}')
