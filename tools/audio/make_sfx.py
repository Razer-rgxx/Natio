"""효과음 합성기 -> assets/sfx/*.wav

외부 소리 파일 없이 사인파·잡음·필터만으로 만든다 (파이썬 기본 모듈만 사용).
    python tools/audio/make_sfx.py
소리를 바꾸고 싶으면 아래 함수의 숫자를 고치고 다시 실행하면 된다.
"""

from __future__ import annotations

import math
import os
import random
import struct
import wave

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "sfx")
rng = random.Random(7)


# --- 기본 도구 ---

def n(sec: float) -> int:
    return int(sec * SR)


def noise(count: int) -> list[float]:
    return [rng.uniform(-1.0, 1.0) for _ in range(count)]


def lowpass(x: list[float], cutoff) -> list[float]:
    """1차 저역 필터. cutoff는 숫자 또는 (i -> Hz) 함수"""
    y, out = 0.0, []
    for i, v in enumerate(x):
        fc = cutoff(i) if callable(cutoff) else cutoff
        a = 1.0 - math.exp(-2.0 * math.pi * fc / SR)
        y += a * (v - y)
        out.append(y)
    return out


def highpass(x: list[float], cutoff) -> list[float]:
    lp = lowpass(x, cutoff)
    return [a - b for a, b in zip(x, lp)]


def env(count: int, attack: float, decay: float) -> list[float]:
    """빠르게 올라가서 지수로 줄어드는 모양"""
    out = []
    for i in range(count):
        t = i / SR
        a = min(1.0, t / attack) if attack > 0 else 1.0
        out.append(a * math.exp(-t / decay))
    return out


def tone(count: int, freq, shape: str = "sine") -> list[float]:
    """freq는 숫자 또는 (t초 -> Hz) 함수"""
    ph, out = 0.0, []
    for i in range(count):
        f = freq(i / SR) if callable(freq) else freq
        ph += 2.0 * math.pi * f / SR
        if shape == "sine":
            out.append(math.sin(ph))
        elif shape == "square":
            out.append(1.0 if math.sin(ph) >= 0 else -1.0)
        elif shape == "saw":
            out.append(2.0 * ((ph / (2 * math.pi)) % 1.0) - 1.0)
    return out


def mul(a: list[float], b: list[float]) -> list[float]:
    return [x * y for x, y in zip(a, b)]


def gain(a: list[float], g: float) -> list[float]:
    return [x * g for x in a]


def mix(length: int, *parts: tuple[int, list[float]]) -> list[float]:
    """(시작 샘플, 소리) 여러 개를 한 줄로 섞는다"""
    out = [0.0] * length
    for start, sig in parts:
        for i, v in enumerate(sig):
            if 0 <= start + i < length:
                out[start + i] += v
    return out


def grains(count: int, density: float, min_ms: float, max_ms: float) -> list[float]:
    """종이 찢는 소리처럼 짧은 덩어리가 띄엄띄엄 나오는 진폭"""
    out = [0.0] * count
    i = 0
    while i < count:
        length = n(rng.uniform(min_ms, max_ms) / 1000.0)
        amp = rng.uniform(0.3, 1.0) if rng.random() < density else 0.05
        for k in range(length):
            if i + k < count:
                out[i + k] = amp
        i += max(1, length)
    return out


def soft(x: list[float], drive: float = 1.5) -> list[float]:
    return [math.tanh(v * drive) for v in x]


def fade_out(x: list[float], sec: float = 0.02) -> list[float]:
    k = n(sec)
    out = list(x)
    for i in range(min(k, len(out))):
        out[len(out) - 1 - i] *= i / k
    return out


def write(name: str, x: list[float], peak: float = 0.9) -> None:
    m = max(1e-6, max(abs(v) for v in x))
    x = fade_out([v / m * peak for v in x])
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, v)) * 32767)) for v in x))
    print("  %-14s %.2fs" % (name, len(x) / SR))


# --- 소리들 ---

def shred(seed: int) -> list[float]:
    """종이/사진이 찢어지는 소리 + 짧은 퍽"""
    rng.seed(seed)
    c = n(rng.uniform(0.15, 0.21))
    rip = mul(highpass(lowpass(noise(c), 7000), 1400), grains(c, 0.75, 2, 7))
    rip = mul(rip, env(c, 0.004, 0.07))
    thup = mul(tone(n(0.05), lambda t: 180 - 900 * t), env(n(0.05), 0.001, 0.015))
    return mix(c, (0, rip), (0, gain(thup, 0.7)))


def boom() -> list[float]:
    c = n(1.1)
    rumble = mul(lowpass(noise(c), lambda i: 500 * math.exp(-i / SR / 0.25) + 90), env(c, 0.003, 0.32))
    sub = mul(tone(c, lambda t: 75 * math.exp(-t * 1.6) + 30), env(c, 0.002, 0.45))
    crack = mul(highpass(noise(n(0.03)), 2000), env(n(0.03), 0.0, 0.008))
    return soft(mix(c, (0, gain(rumble, 2.2)), (0, gain(sub, 0.9)), (0, gain(crack, 0.6))), 1.8)


def zap() -> list[float]:
    c = n(0.24)
    buzz = tone(c, lambda t: 1900 * math.exp(-t * 7) + 350, "square")
    crackle = mul(highpass(noise(c), 3000), grains(c, 0.6, 1, 4))
    body = mix(c, (0, gain(buzz, 0.35)), (0, crackle))
    return mul(lowpass(body, 9000), env(c, 0.001, 0.07))


def whoosh() -> list[float]:
    c = n(0.36)
    sweep = lambda i: 300 + 3200 * (i / c) ** 1.5
    band = highpass(lowpass(noise(c), sweep), lambda i: sweep(i) * 0.35)
    shape = [math.sin(math.pi * min(1.0, i / c)) ** 1.5 for i in range(c)]
    return mul(band, shape)


def grab() -> list[float]:
    c = n(0.32)
    parts = []
    for f, g in ((440, 0.5), (660, 0.35), (990, 0.25)):
        parts.append((0, gain(tone(c, lambda t, f=f: f * (1 + 0.35 * t) * (1 + 0.01 * math.sin(t * 40))), g)))
    shimmer = mul(highpass(noise(c), 5000), env(c, 0.02, 0.08))
    parts.append((0, gain(shimmer, 0.25)))
    return mul(mix(c, *parts), env(c, 0.015, 0.12))


def thud() -> list[float]:
    c = n(0.13)
    low = mul(tone(c, lambda t: 110 * math.exp(-t * 9) + 45), env(c, 0.001, 0.04))
    dull = mul(lowpass(noise(c), 600), env(c, 0.001, 0.02))
    return mix(c, (0, low), (0, gain(dull, 0.8)))


def boss_hit() -> list[float]:
    c = n(0.4)
    hit = mul(tone(c, lambda t: 90 * math.exp(-t * 5) + 40), env(c, 0.001, 0.12))
    glitch = []
    for i in range(n(0.16)):
        step = (i // n(0.018)) % 3
        f = (820, 1240, 610)[step]
        glitch.append((1.0 if math.sin(2 * math.pi * f * i / SR) > 0 else -1.0) * (1 - i / n(0.16)))
    crunch = mul(lowpass(noise(c), 2500), env(c, 0.001, 0.05))
    return soft(mix(c, (0, gain(hit, 1.2)), (n(0.01), gain(glitch, 0.25)), (0, gain(crunch, 0.6))), 1.4)


def bell(freq: float, sec: float) -> list[float]:
    c = n(sec)
    a = tone(c, freq)
    b = tone(c, freq * 2.76)
    e1, e2 = env(c, 0.002, sec * 0.35), env(c, 0.002, sec * 0.12)
    return [x * y + 0.35 * p * q for x, y, p, q in zip(a, e1, b, e2)]


def rescue() -> list[float]:
    c = n(1.0)
    notes = [1047, 1319, 1568, 2093]
    return mix(c, *[(n(0.075 * i), gain(bell(f, 0.7), 0.6)) for i, f in enumerate(notes)])


def wrong() -> list[float]:
    c = n(0.5)
    a = mul(lowpass(tone(n(0.2), 233, "square"), 1800), env(n(0.2), 0.005, 0.15))
    b = mul(lowpass(tone(n(0.26), 175, "square"), 1500), env(n(0.26), 0.005, 0.18))
    return mix(c, (0, a), (n(0.2), b))


def pour_loop() -> list[float]:
    """쏟아지는 소리 (반복 재생용). 끝과 처음을 겹쳐서 이음새를 없앤다"""
    c = n(2.0)
    over = n(0.2)
    rustle = mul(highpass(lowpass(noise(c + over), 4200), 500), grains(c + over, 0.55, 3, 12))
    low = lowpass(noise(c + over), 220)
    body = [r + 1.4 * l for r, l in zip(rustle, low)]
    out = body[:c]
    for i in range(over):
        k = i / over
        out[i] = body[i] * k + body[c + i] * (1 - k)
    return out


def ping() -> list[float]:
    c = n(0.25)
    p = mix(c, (0, tone(c, 1560)), (0, gain(tone(c, 3120), 0.4)))
    return mul(p, env(c, 0.001, 0.06))


def blip() -> list[float]:
    c = n(0.09)
    return mul(tone(c, 880), env(c, 0.002, 0.03))


def power_down() -> list[float]:
    c = n(1.4)
    saw = lowpass(tone(c, lambda t: 620 * math.exp(-t * 1.8) + 40, "saw"), 1800)
    gate = [0.0 if (i // n(0.045)) % 4 == 3 and i > n(0.5) else 1.0 for i in range(c)]
    return mul(mul(saw, gate), env(c, 0.01, 0.6))


def alarm() -> list[float]:
    c = n(0.5)
    a = mul(lowpass(tone(n(0.22), 880, "square"), 2500), env(n(0.22), 0.005, 0.2))
    b = mul(lowpass(tone(n(0.22), 660, "square"), 2500), env(n(0.22), 0.005, 0.2))
    return mix(c, (0, a), (n(0.25), b))


def regen() -> list[float]:
    c = n(1.7)
    rise = mul(lowpass(noise(c), lambda i: 200 + 5000 * (i / c) ** 2), [min(1.0, (i / c) * 1.3) for i in range(c)])
    sweep = mul(tone(c, lambda t: 180 + 900 * (t / 1.7) ** 2), [0.3 * (i / c) for i in range(c)])
    hit = boom()
    return mix(c + len(hit) - n(0.4), (0, rise), (0, sweep), (c - n(0.4), gain(hit, 1.3)))


def pop() -> list[float]:
    c = n(0.1)
    return mul(tone(c, lambda t: 700 * math.exp(-t * 25) + 220), env(c, 0.001, 0.03))


def hurt() -> list[float]:
    c = n(0.35)
    low = mul(tone(c, lambda t: 140 * math.exp(-t * 3) + 60), env(c, 0.002, 0.12))
    muff = mul(lowpass(noise(c), 400), env(c, 0.002, 0.08))
    return soft(mix(c, (0, low), (0, gain(muff, 1.5))), 1.6)


def click() -> list[float]:
    c = n(0.05)
    return mul(highpass(noise(c), 1500), env(c, 0.0, 0.006))


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    print("효과음 만들기 ->", os.path.normpath(OUT))
    for i in range(3):
        write("shred_%d" % (i + 1), shred(100 + i), 0.8)
    write("boom", boom())
    write("zap", zap(), 0.7)
    write("whoosh", whoosh(), 0.7)
    write("grab", grab(), 0.6)
    write("thud", thud(), 0.7)
    write("boss_hit", boss_hit())
    write("rescue", rescue(), 0.7)
    write("wrong", wrong(), 0.6)
    write("pour_loop", pour_loop(), 0.5)
    write("ping", ping(), 0.6)
    write("blip", blip(), 0.5)
    write("power_down", power_down(), 0.7)
    write("alarm", alarm(), 0.5)
    write("regen", regen())
    write("pop", pop(), 0.5)
    write("hurt", hurt(), 0.8)
    write("click", click(), 0.5)


if __name__ == "__main__":
    main()
