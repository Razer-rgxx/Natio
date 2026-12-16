"""게임 효과음을 코드로 합성한다 (녹음·외부 음원 없음).

실행:  python3 godot/tools/make_sfx.py  (numpy, scipy)  →  godot/assets/sfx/*.wav
"""
import os
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'sfx')
os.makedirs(OUT, exist_ok=True)
rg = np.random.default_rng(5)


def save(name, x, peak=0.85):
    x = x / (np.abs(x).max() + 1e-9) * peak
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())
    print('saved', name)


def t(d):
    return np.arange(int(SR * d)) / SR


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], 'bandpass', fs=SR, output='sos'), x)


def lp(x, f, order=2):
    return sosfilt(butter(order, f, 'lowpass', fs=SR, output='sos'), x)


def sweep_noise(d, f0, f1, q=0.25):
    n = rg.standard_normal(int(SR * d))
    out = np.zeros_like(n)
    seg = 256
    for i in range(0, len(n), seg):
        k = i / len(n)
        f = f0 * (f1 / f0) ** k
        lo, hi = f * (1 - q), min(f * (1 + q), SR / 2 - 100)
        out[i:i + seg] = bp(n[max(0, i - 2048):i + seg], lo, hi)[-len(n[i:i + seg]):]
    return out


def env(n, a, r):
    e = np.ones(n)
    na = max(1, int(SR * a))
    e[:na] = np.linspace(0, 1, na)
    e *= np.exp(-np.arange(n) / (SR * r))
    return e


# 거미줄 쏘기: 짧은 '팟' + 찢어지는 소리
d = 0.32
x = sweep_noise(d, 5200, 900, 0.35) * env(int(SR * d), 0.003, 0.07)
x += np.sin(2 * np.pi * np.cumsum(np.linspace(1800, 400, int(SR * d))) / SR) * env(int(SR * d), 0.002, 0.03) * 0.25
save('thwip', x)
# 당기기: 길게 끌리는 소리
d = 0.55
x = sweep_noise(d, 1200, 4200, 0.3) * env(int(SR * d), 0.01, 0.25)
x += sweep_noise(d, 5000, 1200, 0.4) * env(int(SR * d), 0.002, 0.05) * 0.8
save('zip', x)
# 놓을 때 휙
d = 0.6
x = sweep_noise(d, 300, 1600, 0.5) * np.sin(np.pi * np.linspace(0, 1, int(SR * d))) ** 2
save('whoosh', x, 0.6)
# 착지 쿵
d = 0.4
tt = t(d)
x = np.sin(2 * np.pi * (70 * tt - 40 * tt * tt)) * env(len(tt), 0.002, 0.09)
x += lp(rg.standard_normal(len(tt)), 900) * env(len(tt), 0.001, 0.05) * 0.6
save('land', x)
# 발소리 (가벼운 톡)
d = 0.09
x = bp(rg.standard_normal(int(SR * d)), 300, 2500) * env(int(SR * d), 0.001, 0.02)
save('step', x, 0.5)
# 벽에 붙기
d = 0.15
x = bp(rg.standard_normal(int(SR * d)), 500, 3000) * env(int(SR * d), 0.001, 0.03)
save('grab', x, 0.6)
# 배지: 맑은 두 음
d = 0.8
tt = t(d)
x = np.zeros_like(tt)
for f, st in ((1318.5, 0), (1975.5, 0.09)):
    m = tt >= st
    tt2 = tt[m] - st
    x[m] += (np.sin(2 * np.pi * f * tt2) + 0.3 * np.sin(2 * np.pi * 2 * f * tt2)) * np.exp(-tt2 / 0.25)
save('coin', x)
# 6개 완성: 올라가는 아르페지오
d = 1.4
tt = t(d)
x = np.zeros_like(tt)
for i, f in enumerate((523.3, 659.3, 784.0, 1046.5, 1318.5)):
    st = i * 0.09
    m = tt >= st
    tt2 = tt[m] - st
    x[m] += np.sin(2 * np.pi * f * tt2) * np.exp(-tt2 / 0.4) * (0.6 + 0.4 * np.sin(2 * np.pi * 5 * tt2))
save('allbadges', x)
# 졸업 팡파르 (도도도 미- 솔- 미 솔 도-)
seq = [(523.3, 0, .15), (523.3, .16, .15), (523.3, .32, .15), (659.3, .48, .22), (784.0, .72, .22), (659.3, .96, .15),
       (784.0, 1.12, .2), (1046.5, 1.36, 1.3)]
d = 3.0
tt = t(d)
x = np.zeros_like(tt)
for f, st, ln in seq:
    m = (tt >= st) & (tt < st + ln + 0.4)
    tt2 = tt[m] - st
    e = np.minimum(1, tt2 / 0.01) * np.exp(-np.maximum(0, tt2 - ln) / 0.12) * (1 - 0.3 * tt2 / (ln + 0.4))
    tone = sum(np.sin(2 * np.pi * f * k * tt2) / k ** 1.3 for k in range(1, 7))
    x[m] += tone * e
    x[m] += 0.4 * np.sin(2 * np.pi * f / 2 * tt2) * e
save('fanfare', lp(x, 6000))
# 바람 (이음새 없이 반복되는 4초)
d = 4.0
n = int(SR * d)
w = rg.standard_normal(n + SR)
w = lp(w, 700, 2)[SR:]
fade = int(SR * 0.5)
w[:fade] = w[:fade] * np.linspace(0, 1, fade) + w[-fade:] * np.linspace(1, 0, fade)
w = w[:n - fade]
save('wind', w, 0.7)
# 버튼 딸깍
d = 0.06
tt = t(d)
save('click', np.sin(2 * np.pi * 1200 * tt) * np.exp(-tt / 0.012), 0.4)
# 실패 (닿을 곳 없음)
d = 0.18
tt = t(d)
save('fail', np.sign(np.sin(2 * np.pi * (240 - 300 * tt) * tt)) * np.exp(-tt / 0.06), 0.25)
