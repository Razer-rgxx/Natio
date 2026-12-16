"""스윙 컷 효과음 (sfx_swing.wav): 줄 쏘는 소리(휙-팟)와 바람 소리.
바람 소리 크기와 높낮이는 projscene.py의 스윙 카메라 속도에서 계산한다.
줄 소리는 쏘는 손 쪽(왼/오른쪽)으로 치우치게.
사용: python sfx.py S projscene.py 출력.wav [길이초=20]
"""
import sys, math, wave
import numpy as np
from scipy.interpolate import PchipInterpolator as Pc
from scipy.signal import butter, sosfilt

S, src, out = sys.argv[1], sys.argv[2], sys.argv[3]
LEN = float(sys.argv[4]) if len(sys.argv) > 4 else 20.0
SR = 48000
d = np.load(f'{S}/proj/cast_best.npz')
org = d['origin'].astype(float); dirs = d['dirs'].astype(float)
dv = dirs[368, 908]; DOOR = org + dv * ((9.7 - org[1]) / dv[1])
code = open(src).read()
ns = {'math': math, 'np': np}
exec(code[code.index('SWING_T = '):code.index('_SWI = ')], ns)
SW, T, WEBS = ns['SW'], ns['SWING_T'], ns['WEBS']
F = {k: Pc([a for a, _ in v], [b for _, b in v]) for k, v in SW.items()}
hdir = (DOOR - org)[:2] / np.linalg.norm((DOOR - org)[:2]); lat = np.array([hdir[1], -hdir[0]])


def pos(sec):
    c = lambda k: float(F[k](min(max(sec, F[k].x[0]), F[k].x[-1])))
    p = org + (DOOR - org) * c('s'); p[:2] += lat * c('lat'); p[2] = c('z')
    return p


# 카메라 속도 (m/s) → 0..1
ts = np.arange(0, T, 1 / 240)
P_ = np.array([pos(t) for t in ts])
sp = np.linalg.norm(np.gradient(P_, 1 / 240, axis=0), axis=1)
sp = np.convolve(sp, np.ones(24) / 24, mode='same')
n = len(np.arange(0, LEN, 1 / SR))
tt = np.arange(n) / SR
spd = np.interp(tt, ts, sp, right=0.0)
k = np.clip(spd / 12.0, 0, 1)          # 스윙(4~8 m/s)도 잘 들리게, 돌진(30 m/s 이상)은 꽉 차게

rng = np.random.default_rng(7)
out_ = np.zeros((n, 2))
# 바람: 속도가 빠를수록 크고 밝게 (블록마다 저역통과 차단주파수를 바꿈)
B = 1024
for ch in range(2):
    noise = rng.standard_normal(n)
    y = np.zeros(n)
    zi = None
    for i in range(0, n, B):
        fc = 180 + 2600 * float(k[i:i + B].mean()) ** 1.3
        sos = butter(2, [60, min(fc, SR / 2 - 100)], btype='band', fs=SR, output='sos')
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        y[i:i + B], zi = sosfilt(sos, noise[i:i + B], zi=zi)
    out_[:, ch] = y * (0.05 + 0.95 * k ** 1.4)
out_ /= np.abs(out_).max() + 1e-9
out_ *= 0.35
# 줄 쏘는 소리: 내려가는 짧은 음 + 거친 바람결
for t0, t1, t2, hand, key in WEBS:
    m = int(0.18 * SR); i0 = int(t0 * SR)
    if i0 + m > n:
        continue
    tl = np.arange(m) / SR
    f = 2600 * np.exp(-tl / 0.06) + 700
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) * np.exp(-tl / 0.035)
    nz = sosfilt(butter(2, 1800, btype='high', fs=SR, output='sos'), rng.standard_normal(m)) * np.exp(-tl / 0.02)
    s_ = 0.5 * tone + 0.35 * nz / (np.abs(nz).max() + 1e-9)
    pan = (0.75, 0.35) if hand == 'L' else (0.35, 0.75)
    out_[i0:i0 + m, 0] += s_ * pan[0] * 0.8
    out_[i0:i0 + m, 1] += s_ * pan[1] * 0.8
# 끝: 문 앞에서 소리 끊김(검은 화면 전)
end = int((T - 0.5) * SR)
fade = np.clip(1 - (np.arange(n) - end) / (0.5 * SR), 0, 1)
out_ *= fade[:, None]
out_ = np.clip(out_, -1, 1)
with wave.open(out, 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((out_ * 32767).astype('<i2').tobytes())
print('sfx', out, f'{LEN}s', 'peak speed m/s', round(float(sp.max()), 1))
