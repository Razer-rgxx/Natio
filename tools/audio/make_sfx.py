"""효과음 합성기 -> assets/sfx/*.wav

외부 소리 파일 없이 사각파·잡음·필터만으로 만든다 (파이썬 기본 모듈만 사용).
    python tools/audio/make_sfx.py
옛날 PC 게임 같은 짧은 삑삑 소리 위주. 숫자를 고치고 다시 실행하면 된다.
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


def tone(count: int, freq, shape: str = "sine", duty: float = 0.5) -> list[float]:
    """freq는 숫자 또는 (t초 -> Hz) 함수"""
    ph, out = 0.0, []
    for i in range(count):
        f = freq(i / SR) if callable(freq) else freq
        ph += f / SR
        p = ph % 1.0
        if shape == "sine":
            out.append(math.sin(2.0 * math.pi * p))
        elif shape == "square":
            out.append(1.0 if p < duty else -1.0)
        elif shape == "saw":
            out.append(2.0 * p - 1.0)
        elif shape == "tri":
            out.append(4.0 * abs(p - 0.5) - 1.0)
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


def soft(x: list[float], drive: float = 1.5) -> list[float]:
    return [math.tanh(v * drive) for v in x]


def fade_out(x: list[float], sec: float = 0.015) -> list[float]:
    k = n(sec)
    out = list(x)
    for i in range(min(k, len(out))):
        out[len(out) - 1 - i] *= i / k
    return out


def write(name: str, x: list[float], peak: float = 0.85) -> None:
    m = max(1e-6, max(abs(v) for v in x))
    x = fade_out([v / m * peak for v in x])
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, v)) * 32767)) for v in x))
    print("  %-10s %.2fs" % (name, len(x) / SR))


def beep(sec: float, freq, shape="square", attack=0.002, decay=0.08, duty=0.5) -> list[float]:
    c = n(sec)
    return mul(tone(c, freq, shape, duty), env(c, attack, decay))


def notes(seq, step: float, shape="square", decay=0.07, duty=0.5) -> list[float]:
    """[주파수 ...] 를 step초 간격으로 (0 = 쉼표)"""
    c = n(step * len(seq) + 0.15)
    parts = []
    for i, f in enumerate(seq):
        if f:
            parts.append((n(step * i), beep(step + 0.12, f, shape, 0.002, decay, duty)))
    return mix(c, *parts)


def thump(sec: float, f0: float, f1: float, decay: float) -> list[float]:
    c = n(sec)
    return mul(tone(c, lambda t: f1 + (f0 - f1) * math.exp(-t * 30)), env(c, 0.001, decay))


def crunchy(sec: float, cutoff: float, decay: float) -> list[float]:
    c = n(sec)
    return mul(lowpass(noise(c), cutoff), env(c, 0.001, decay))


# --- 소리들 ---

def make_all() -> None:
    os.makedirs(OUT, exist_ok=True)
    # 손
    write("grab", mix(n(0.08), (0, beep(0.08, lambda t: 300 + 1600 * t, "square", decay=0.03, duty=0.25))), 0.6)
    write("catch", mix(n(0.14), (0, beep(0.06, 660, "square", decay=0.03)), (n(0.05), beep(0.09, 990, "square", decay=0.04))), 0.6)
    c = n(0.16)
    write("throw", mul(highpass(lowpass(noise(c), lambda i: 1500 + 5000 * (i / c)), 600), env(c, 0.04, 0.06)), 0.6)
    write("rip", mix(n(0.12), (0, gain(crunchy(0.1, 6000, 0.03), 0.7)), (0, beep(0.06, 1400, "square", decay=0.02, duty=0.25))), 0.65)
    write("split", notes([880, 1320, 1760], 0.035, "square", 0.03, 0.25), 0.55)
    write("snap", mix(n(0.2), (0, beep(0.06, 520, "square", decay=0.03)), (n(0.06), beep(0.12, 1040, "square", decay=0.06))), 0.6)
    # 때리기·막기
    write("hit", mix(n(0.12), (0, thump(0.1, 600, 120, 0.04)), (0, gain(crunchy(0.05, 4000, 0.015), 0.6))), 0.75)
    write("boss_hit", soft(mix(n(0.3), (0, thump(0.28, 300, 50, 0.1)), (0, gain(crunchy(0.15, 3000, 0.05), 0.8)), (0, gain(beep(0.1, 180, "square", decay=0.05), 0.4))), 1.8), 0.9)
    write("block", mix(n(0.18), (0, beep(0.16, 1250, "square", decay=0.05, duty=0.3)), (0, gain(beep(0.16, 1873, "square", decay=0.04, duty=0.3), 0.5)), (0, gain(crunchy(0.03, 8000, 0.01), 0.5))), 0.6)
    write("chop", mix(n(0.2), (0, gain(crunchy(0.12, 5000, 0.04), 0.8)), (0, beep(0.15, lambda t: 900 - 3000 * t, "square", decay=0.06))), 0.65)
    write("clang", soft(mix(n(0.5), (0, beep(0.5, 420, "square", decay=0.2, duty=0.3)), (0, gain(beep(0.5, 637, "square", decay=0.15, duty=0.3), 0.6)), (0, gain(crunchy(0.08, 6000, 0.02), 0.8)), (0, gain(thump(0.3, 180, 50, 0.1), 0.9))), 1.3), 0.85)
    write("hurt", mix(n(0.18), (0, beep(0.18, lambda t: 500 - 1500 * t, "square", decay=0.07))), 0.6)
    write("ouch", soft(mix(n(0.35), (0, beep(0.3, lambda t: 220 - 200 * t, "saw", decay=0.12)), (0, gain(thump(0.2, 200, 50, 0.08), 0.8))), 1.5), 0.8)
    # 광고창
    write("shot", mix(n(0.1), (0, beep(0.09, lambda t: 1800 - 9000 * t, "square", decay=0.03, duty=0.25))), 0.45)
    write("slam", soft(mix(n(0.7), (0, thump(0.55, 160, 35, 0.22)), (0, gain(thump(0.7, 90, 26, 0.3), 1.1)), (0, gain(crunchy(0.4, 1200, 0.15), 1.2))), 2.0), 0.95)
    # 무거운 창이 바닥에 떨어지는 쿵 (낮게, 짧게)
    write("thud", soft(mix(n(0.3), (0, thump(0.28, 140, 38, 0.09)), (0, gain(crunchy(0.12, 700, 0.035), 0.7))), 1.6), 0.9)
    write("drop", mix(n(0.35), (0, beep(0.35, lambda t: 1200 - 2600 * t, "square", decay=0.2, duty=0.25))), 0.45)
    write("jingle", notes([784, 988, 1175, 1568, 1175, 1568], 0.06, "square", 0.05, 0.25), 0.55)
    write("fanfare", notes([523, 659, 784, 1047, 0, 784, 1047, 1047], 0.08, "square", 0.08, 0.5), 0.6)
    write("error", notes([392, 0, 330], 0.11, "square", 0.12, 0.5), 0.6)
    write("close", mix(n(0.25), (0, beep(0.25, lambda t: 900 * math.exp(-t * 9) + 120, "square", decay=0.1, duty=0.3))), 0.55)
    write("popup", mix(n(0.25), (0, notes([1047, 1568], 0.05, "square", 0.05, 0.25)), (0, gain(thump(0.1, 320, 90, 0.03), 0.8))), 0.55)
    write("alarm", notes([880, 660, 880, 660, 880, 660], 0.07, "square", 0.06, 0.5), 0.55)
    write("tear", mix(n(0.3), (0, gain(mul(highpass(noise(n(0.28)), 1500), env(n(0.28), 0.02, 0.09)), 1.0)), (0, beep(0.2, lambda t: 300 + 900 * t, "saw", decay=0.08))), 0.7)
    # 일시정지 창
    write("glass", mix(n(0.5), (0, gain(mul(highpass(noise(n(0.45)), 3000), env(n(0.45), 0.001, 0.12)), 1.0)),
                       *[(n(0.02 * k), gain(beep(0.15, 2000 + 600 * k, "sine", decay=0.05), 0.4)) for k in range(5)]), 0.7)
    write("crack", mix(n(0.1), (0, gain(crunchy(0.06, 7000, 0.015), 1.0)), (0, gain(beep(0.05, 2600, "square", decay=0.015), 0.4))), 0.55)
    write("pop", mix(n(0.07), (0, beep(0.06, lambda t: 1400 - 8000 * t, "square", decay=0.02, duty=0.25))), 0.4)
    write("crunch", soft(mix(n(0.25), (0, gain(crunchy(0.2, 3500, 0.06), 1.0)), (0, thump(0.12, 400, 80, 0.04)), (0, gain(thump(0.22, 150, 45, 0.07), 0.9))), 1.5), 0.8)
    # 몸
    write("jump", beep(0.12, lambda t: 300 + 2200 * t, "square", decay=0.05, duty=0.25), 0.4)
    write("land", mix(n(0.12), (0, thump(0.12, 180, 50, 0.04)), (0, gain(crunchy(0.04, 1500, 0.015), 0.5))), 0.55)
    c = n(0.18)
    write("dash", mix(c, (0, mul(highpass(lowpass(noise(c), 6000), 1200), env(c, 0.005, 0.06))), (0, gain(beep(0.1, lambda t: 600 + 1800 * t, "square", decay=0.04, duty=0.25), 0.5))), 0.55)
    write("ready", notes([1319, 1760], 0.035, "square", 0.03, 0.25), 0.35)
    # 판
    write("game_over", notes([523, 494, 466, 440, 0, 330, 0, 262], 0.12, "square", 0.12, 0.5), 0.7)
    write("lose", notes([196, 0, 147], 0.18, "square", 0.25, 0.5), 0.7)
    write("revive", notes([262, 330, 392, 523, 659, 784, 1047], 0.05, "square", 0.06, 0.25), 0.65)
    write("win", notes([523, 659, 784, 1047, 0, 784, 0, 1047, 1047, 1319], 0.09, "square", 0.1, 0.5), 0.7)
    write("click", beep(0.04, 1800, "square", decay=0.012, duty=0.25), 0.4)
    write("blip", beep(0.05, 2400, "square", decay=0.015, duty=0.25), 0.35)
    # 팝업 조각 검: 휘두르는 바람 소리, 베이는 소리
    c = n(0.16)
    sweep = lambda i: 900 + 5200 * math.sin(math.pi * min(1.0, i / c))
    write("swish", mul(highpass(lowpass(noise(c), sweep), 700), env(c, 0.03, 0.05)), 0.5)
    write("slash", soft(mix(n(0.22), (0, gain(mul(highpass(noise(n(0.12)), 2500), env(n(0.12), 0.001, 0.03)), 1.0)),
                             (0, gain(beep(0.14, lambda t: 2200 - 9000 * t, "saw", decay=0.04), 0.5)),
                             (0, gain(thump(0.16, 260, 70, 0.05), 0.9))), 1.4), 0.75)


if __name__ == "__main__":
    print("효과음 만드는 중 ->", os.path.normpath(OUT))
    make_all()
