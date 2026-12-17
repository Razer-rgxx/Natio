"""슬롭 그림(SVG) 생성기.

    python tools/art/make_slop_art.py

assets/slop/*.svg 를 전부 다시 만든다. 그림을 고치려면 아래 함수 하나만 고치고 다시 실행하면 된다.

그리는 규칙 (흔한 'AI 클립아트' 느낌을 피하려고 정한 것):
  - 빛은 항상 왼쪽 위에서. 덩어리마다 바탕색 + 오른쪽 아래 그림자면 + 왼쪽 위 밝은 테두리.
  - 물체 아래에는 납작한 그림자 모양.
  - 색은 그 물건 자체의 색. 보라·분홍 그라데이션, 반짝이, 보케 동그라미는 쓰지 않는다.
  - 그라데이션은 하늘·물·유리처럼 빛이 필요한 곳에만, 이웃한 두 색으로.
  - '사람이 만든 사진'과 'AI 사진'은 같은 액자·같은 설명을 쓰고 그림 내용으로만 구분한다.
"""

import os
import re

OUT = "#2b2220"  # 외곽선 색 (검정 대신 따뜻한 짙은 갈색)
HERE = os.path.dirname(os.path.abspath(__file__))
DEST = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "slop"))


def f(v):
    if isinstance(v, float):
        s = f"{v:.2f}".rstrip("0").rstrip(".")
        return s if s not in ("-0", "") else "0"
    return str(v)


def ell(cx, cy, rx, ry=None):
    ry = rx if ry is None else ry
    return (f"M{f(cx - rx)},{f(cy)} A{f(rx)},{f(ry)} 0 1,0 {f(cx + rx)},{f(cy)} "
            f"A{f(rx)},{f(ry)} 0 1,0 {f(cx - rx)},{f(cy)} Z")


def rrect(x, y, w, h, r):
    return (f"M{f(x + r)},{f(y)} H{f(x + w - r)} A{f(r)},{f(r)} 0 0,1 {f(x + w)},{f(y + r)} "
            f"V{f(y + h - r)} A{f(r)},{f(r)} 0 0,1 {f(x + w - r)},{f(y + h)} H{f(x + r)} "
            f"A{f(r)},{f(r)} 0 0,1 {f(x)},{f(y + h - r)} V{f(y + r)} A{f(r)},{f(r)} 0 0,1 {f(x + r)},{f(y)} Z")


class Pic:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.defs = []
        self.parts = []
        self.n = 0
        self.stack = []

    def _id(self, p):
        self.n += 1
        return f"{p}{self.n}"

    def add(self, s):
        self.parts.append(s)

    # --- 그룹 (변환/투명도/잘라내기) ---
    def begin(self, tf=None, op=None, clip=None):
        a = ""
        if tf:
            a += f' transform="{tf}"'
        if op is not None:
            a += f' opacity="{f(op)}"'
        if clip:
            a += f' clip-path="url(#{clip})"'
        self.add(f"<g{a}>")

    def end(self):
        self.add("</g>")

    def clip(self, d):
        i = self._id("c")
        self.defs.append(f'<clipPath id="{i}"><path d="{d}"/></clipPath>')
        return i

    # --- 칠 ---
    def lin(self, c1, c2, x1=0, y1=0, x2=0, y2=1, o1=1, o2=1):
        i = self._id("g")
        self.defs.append(
            f'<linearGradient id="{i}" x1="{f(x1)}" y1="{f(y1)}" x2="{f(x2)}" y2="{f(y2)}">'
            f'<stop offset="0" stop-color="{c1}" stop-opacity="{f(o1)}"/>'
            f'<stop offset="1" stop-color="{c2}" stop-opacity="{f(o2)}"/></linearGradient>')
        return f"url(#{i})"

    def rad(self, c1, c2, cx=0.5, cy=0.5, r=0.5, o1=1, o2=1, mid=0.0):
        i = self._id("g")
        self.defs.append(
            f'<radialGradient id="{i}" cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}">'
            f'<stop offset="{f(mid)}" stop-color="{c1}" stop-opacity="{f(o1)}"/>'
            f'<stop offset="1" stop-color="{c2}" stop-opacity="{f(o2)}"/></radialGradient>')
        return f"url(#{i})"

    def fill(self, d, color, op=None, tf=None):
        a = f' opacity="{f(op)}"' if op is not None else ""
        if tf:
            a += f' transform="{tf}"'
        self.add(f'<path d="{d}" fill="{color}"{a}/>')

    def line(self, d, color=OUT, w=3, op=None, dash=None):
        a = f' opacity="{f(op)}"' if op is not None else ""
        if dash:
            a += f' stroke-dasharray="{dash}"'
        self.add(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{f(w)}" '
                 f'stroke-linecap="round" stroke-linejoin="round"{a}/>')

    def form(self, d, base, shade=None, light=None, sh=(10, 12), li=4, line=OUT, lw=4, tf=None, op=None):
        """덩어리 하나: 바탕색, 오른쪽 아래 그림자면, 왼쪽 위 밝은 테두리, 외곽선."""
        self.begin(tf, op)
        if shade or light:
            c = self.clip(d)
            self.fill(d, shade or base)
            self.begin(clip=c)
            if shade:
                self.fill(d, base, tf=f"translate({f(-sh[0])},{f(-sh[1])})")
            if light:
                self.add(f'<path d="{d}" fill="none" stroke="{light}" stroke-width="{f(li * 1.8)}" '
                         f'transform="translate({f(li)},{f(li)})"/>')
            self.end()
        else:
            self.fill(d, base)
        if line:
            self.line(d, line, lw)
        self.end()

    def shadow(self, cx, cy, rx, ry, color="#000000", op=0.22):
        self.fill(ell(cx, cy, rx, ry), color, op)

    def save(self, name):
        svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.w}" height="{self.h}" '
               f'viewBox="0 0 {self.w} {self.h}">\n<defs>{"".join(self.defs)}</defs>\n'
               + "\n".join(self.parts) + "\n</svg>\n")
        path = os.path.join(DEST, name + ".svg")
        with open(path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(svg)
        print("wrote", os.path.relpath(path))


# =====================================================================
#  노골적 슬롭
# =====================================================================

SKIN = ("#eeb894", "#c98863", "#fbd8bf")


def shrimp(p, x, y, rot=0, s=1.0):
    p.begin(f"translate({x},{y}) rotate({rot}) scale({s})")
    p.line("M5,9 C-4,1 -10,-6 -16,-9 M7,7 C2,-2 1,-9 -2,-16", "#a94a2a", 1.8)
    p.form("M4,10 C14,-4 44,-4 54,12 C60,24 52,38 38,40 C30,41 24,36 26,30 "
           "C34,32 42,28 42,20 C40,10 24,8 14,16 Z",
           "#ee8a5c", "#c4603c", "#ffc7a6", sh=(4, 5), li=2, lw=2.5)
    p.line("M22,5 L20,16 M32,3 L32,15 M42,8 L39,18", "#a94a2a", 2.2)
    p.line("M20,18 L15,26 M28,18 L25,27", "#a94a2a", 1.6)
    p.form("M26,30 L15,42 L31,37 Z", "#f39a6e", "#c4603c", sh=(2, 3), lw=2)
    p.fill(ell(9, 9, 3), OUT)
    p.end()


def shrimp_jesus():
    p = Pic(512, 512)
    p.fill(rrect(0, 0, 512, 512, 24), p.lin("#e48c58", "#f6d6a2"))
    for d in ["M256,160 L170,0 L214,0 Z", "M256,160 L282,0 L330,0 Z", "M256,160 L512,60 L512,118 Z",
              "M256,160 L0,60 L0,118 Z", "M256,160 L400,0 L452,0 Z"]:
        p.fill(d, "#fff1d2", 0.28)
    p.fill(ell(256, 156, 120), "#fbe6bf", 0.55)
    # 먼 구름 (흐리게)
    p.fill("M0,350 C40,320 90,330 110,350 C140,330 190,340 200,368 L0,380 Z", "#f6dcc2")
    p.fill("M512,340 C470,312 420,324 400,346 C370,330 330,344 320,370 L512,380 Z", "#f6dcc2")
    # 후광
    p.line(ell(256, 148, 64), "#d99a32", 13)
    p.line(ell(256, 148, 64), "#fbe3a0", 4)
    # 팔(소매) + 손
    robe = ("#f3ede2", "#d3c6b2", "#ffffff")
    p.form("M206,224 C170,226 124,232 84,246 L90,280 C130,272 176,268 214,268 Z", *robe)
    p.form("M306,224 C342,226 388,232 428,246 L422,280 C382,272 336,268 298,268 Z", *robe)
    p.form(ell(74, 262, 18, 22), *SKIN, sh=(5, 6), li=2, lw=3)
    p.form(ell(438, 262, 18, 22), *SKIN, sh=(5, 6), li=2, lw=3)
    # 몸
    p.form("M200,214 C228,204 284,204 312,214 C332,292 350,380 368,462 L144,462 C162,380 180,292 200,214 Z",
           *robe, sh=(18, 10))
    p.line("M226,300 C222,360 214,410 206,460 M290,300 C296,360 304,410 312,458", "#d3c6b2", 4)
    # 머리
    hair = ("#5a3922", "#3f2716", "#7a5236")
    p.form("M214,148 C212,104 300,104 298,148 C302,186 308,212 298,230 L214,230 C204,212 210,186 214,148 Z",
           *hair, sh=(8, 6), li=3)
    p.form(ell(256, 156, 31, 39), *SKIN, sh=(8, 8), li=3, lw=3)
    p.line("M238,150 Q244,155 250,150 M262,150 Q268,155 274,150", "#3f2716", 3)
    p.form("M226,164 C230,204 282,204 286,164 C280,182 268,188 256,188 C244,188 232,182 226,164 Z",
           *hair, sh=(6, 6), li=2, lw=3)
    p.line("M249,177 Q256,181 263,177", "#3f2716", 2.5)
    p.form("M222,138 C228,110 284,110 290,138 C276,126 238,126 222,138 Z", *hair, sh=(4, 4), li=2, lw=3)
    # 새우로 된 몸
    for x, y, r, s in [(206, 236, 0, 0.95), (252, 230, 0, 0.9), (186, 286, -10, 1.1), (250, 280, 8, 1.1),
                       (176, 346, 6, 1.2), (250, 340, -6, 1.2), (166, 404, -4, 1.25), (246, 404, 10, 1.25),
                       (300, 300, 20, 0.9), (96, 234, -6, 0.85), (146, 230, 4, 0.85), (320, 224, -4, 0.85),
                       (372, 232, 8, 0.85)]:
        shrimp(p, x, y, r, s)
    # 앞 구름
    cloud = ("#fff5e8", "#e9cfb2", None)
    p.form("M-10,470 C10,430 70,420 100,444 C120,416 180,420 196,452 C220,440 250,452 254,480 L254,530 L-10,530 Z",
           *cloud, sh=(0, 14), line=None)
    p.form("M520,466 C500,428 440,420 412,444 C392,418 336,424 322,454 C300,444 268,456 262,482 L262,530 L520,530 Z",
           *cloud, sh=(0, 14), line=None)
    p.save("shrimp_jesus")


def finger(p, x, y, rot, length=1.0, w=1.0):
    p.begin(f"translate({x},{y}) rotate({rot}) scale({w},{length})")
    p.form("M-19,12 L-17,-124 C-16,-150 16,-150 17,-124 L19,12 Z", *SKIN, sh=(7, 0), li=3, lw=3.5)
    p.form("M-11,-120 C-11,-139 11,-139 11,-120 L10,-110 C4,-106 -4,-106 -10,-110 Z",
           "#f8dccb", "#e3b59b", sh=(3, 0), lw=2)
    p.line("M-9,-78 Q0,-73 9,-78 M-9,-40 Q0,-35 9,-40", "#b97955", 2.5)
    p.end()


def hand6():
    p = Pic(512, 512)
    p.fill(ell(256, 256, 250), "#2f6f73")
    p.fill(ell(256, 256, 214), "#3a7f83")
    # 손 그림자 (배경에 비친 납작한 모양)
    p.begin("translate(18,14)", op=1)
    for x, y, r, l in [(178, 300, -30, 0.92), (212, 282, -15, 1.0), (250, 276, -2, 1.04), (288, 280, 11, 0.98),
                       (322, 292, 24, 0.86)]:
        p.fill("M-19,12 L-17,-124 C-16,-150 16,-150 17,-124 L19,12 Z", "#285e61",
               tf=f"translate({x},{y}) rotate({r}) scale(1,{l})")
    p.fill("M170,300 C176,272 336,270 344,300 C356,350 340,400 312,420 L202,420 C172,400 160,350 170,300 Z",
           "#285e61")
    p.end()
    # 소매
    p.form("M196,416 L316,416 L330,512 L182,512 Z", "#46679a", "#334e78", "#6f8fc0", sh=(14, 0))
    p.form(rrect(188, 404, 136, 28, 12), "#eef0f4", "#c9ced8", sh=(6, 6), li=2, lw=3)
    # 손가락 다섯 + 엄지 = 여섯
    finger(p, 166, 352, -72, 0.8, 1.05)
    finger(p, 178, 300, -30, 0.92)
    finger(p, 212, 282, -15, 1.0)
    finger(p, 250, 276, -2, 1.04)
    finger(p, 288, 280, 11, 0.98)
    finger(p, 322, 292, 24, 0.86)
    # 손바닥
    p.form("M170,300 C176,272 336,270 344,300 C356,350 340,400 312,420 L202,420 C172,400 160,350 170,300 Z",
           *SKIN, sh=(16, 14), li=4)
    p.line("M204,332 Q256,360 316,328 M218,372 Q252,388 294,370", "#b97955", 3)
    p.save("hand6")


def anime_pfp():
    p = Pic(512, 512)
    c = p.clip(ell(256, 256, 248))
    p.begin(clip=c)
    p.fill("M0,0 H512 V512 H0 Z", "#e47f66")
    p.fill(ell(256, 236, 190), "#ec9a83")
    hair = ("#33273a", "#1f1726", "#5b4868")
    p.form("M100,250 C80,110 170,40 256,40 C350,40 440,110 412,260 C430,360 440,440 420,540 "
           "L92,540 C70,440 84,360 100,250 Z", *hair, sh=(22, 10), li=5)
    # 목/옷
    p.fill(rrect(226, 370, 60, 80, 10), "#eab69a")
    p.form("M110,540 C120,452 190,430 256,430 C322,430 392,452 402,540 Z",
           "#f6f3ee", "#d6cfc4", "#ffffff", sh=(20, 0))
    p.form("M196,434 L256,506 L316,434 L342,448 L256,540 L170,448 Z", "#2d3b5c", "#1f2a44", "#4b5f88",
           sh=(8, 4), li=2, lw=3)
    p.form("M240,476 L256,500 L272,476 L268,520 L256,512 L244,520 Z", "#c8463d", "#99302a", sh=(4, 4), lw=2.5)
    # 얼굴
    p.form("M150,214 C150,136 362,136 362,214 C362,296 320,376 256,402 C192,376 150,296 150,214 Z",
           "#fde4d2", "#f0c0a6", None, sh=(18, 10), lw=4)
    p.fill("M156,200 C200,232 310,232 358,196 L358,226 C300,256 210,256 156,230 Z", "#f0c0a6")
    # 눈
    for cx, flip in [(202, 1), (310, -1)]:
        p.begin(f"translate({cx},270) scale({flip},1)")
        p.form(ell(0, 4, 33, 42), "#fbf8f4", "#e6dcd6", sh=(0, -8), line=None)
        p.fill(ell(0, 6, 30, 38), p.lin("#3b2a1f", "#9a6a3e"))
        p.fill(ell(0, 10, 13, 18), "#1d140f")
        p.fill(ell(-12, -10, 11, 13), "#ffffff")
        p.fill(ell(12, 24, 5), "#ffffff", 0.85)
        p.fill("M-40,-24 C-26,-50 26,-50 42,-28 L39,-20 C22,-40 -22,-40 -38,-14 Z", "#1f1726")
        p.fill("M38,-26 L52,-34 L46,-18 Z", "#1f1726")
        p.line("M-30,44 Q0,52 26,42", "#7a5a4a", 2.5)
        p.line("M-30,-86 Q0,-98 30,-86", "#33273a", 4)
        p.end()
    p.fill(ell(178, 330, 22, 10), "#f08a80", 0.4)
    p.fill(ell(334, 330, 22, 10), "#f08a80", 0.4)
    p.line("M256,310 L252,322", "#d99a86", 3)
    p.form("M242,348 Q256,358 270,348 Q264,362 256,362 Q248,362 242,348 Z", "#b9505a", line="#8a3a40", lw=2)
    # 앞머리
    p.form("M138,232 C128,120 200,68 256,70 C322,68 392,120 374,234 L352,168 L330,220 L304,148 "
           "L280,204 L256,138 L232,204 L206,148 L184,220 L162,170 Z", *hair, sh=(10, 10), li=4)
    p.line("M196,108 C226,92 274,90 304,98", "#6e5a7c", 8)
    # 짝짝이 귀걸이: 한쪽은 고리, 한쪽은 녹아내림 / 뭉개진 서명
    p.line(ell(142, 306, 11), "#d39a35", 5)
    p.form("M374,290 C386,290 388,306 382,318 C378,330 384,342 378,358 C372,346 366,336 368,322 "
           "C362,310 364,292 374,290 Z", "#e3ad45", "#b5832a", sh=(4, 4), lw=2.5)
    p.line("M360,472 C370,452 380,482 392,460 C398,448 402,480 414,462 C420,454 426,472 436,458 "
           "M366,486 C390,480 420,484 446,476", "#2b2220", 4, op=0.75)
    p.end()
    p.line(ell(256, 256, 248), OUT, 8)
    p.save("anime_pfp")


def thumb_shock():
    p = Pic(512, 288)
    c = p.clip(rrect(0, 0, 512, 288, 14))
    p.begin(clip=c)
    p.fill("M0,0 H512 V288 H0 Z", "#ffd23f")
    p.fill("M330,0 H512 V288 H270 Z", "#e23b2e")
    for d in ["M160,184 L0,0 L50,0 Z", "M160,184 L120,0 L170,0 Z", "M160,184 L0,130 L0,180 Z",
              "M160,184 L0,288 L50,288 Z", "M160,184 L250,0 L290,0 Z"]:
        p.fill(d, "#f4b21c")
    # 수상한 택배 상자
    p.shadow(166, 246, 70, 12, "#8a5a10", 0.35)
    p.form("M112,150 L198,150 L198,240 L112,240 Z", "#c98f55", "#a8713f", "#e2b07a", sh=(18, 0))
    p.form("M112,150 L138,126 L222,126 L198,150 Z", "#dcaa6e", line=OUT)
    p.form("M198,150 L222,126 L222,214 L198,240 Z", "#9c6635", line=OUT)
    p.fill("M146,126 L166,126 L146,150 L126,150 Z", "#ead09c")
    p.line("M138,174 C138,156 168,154 170,170 C172,184 154,186 154,200 M154,218 L154,220", OUT, 11)
    # 빨간 동그라미 + 화살표
    p.line(ell(166, 184, 84, 74), "#ffffff", 17)
    p.line(ell(166, 184, 84, 74), "#ff2a1a", 9)
    p.line("M300,36 C270,58 252,88 240,118", "#ffffff", 30)
    p.line("M300,36 C270,58 252,88 240,118", "#ff2a1a", 18)
    p.form("M210,104 L238,148 L266,108 Z", "#ff2a1a", line="#ffffff", lw=6)
    # 놀란 얼굴
    p.form(ell(404, 152, 74, 88), *SKIN, sh=(16, 10), li=4)
    p.form("M332,126 C330,44 478,44 476,126 C462,94 432,82 404,84 C374,82 346,96 332,126 Z",
           "#3a2619", "#24170e", "#5a3e2a", sh=(6, 6), li=3)
    for ex in (374, 434):
        p.form(ell(ex, 136, 19), "#ffffff", "#ddd6d0", sh=(4, 4), lw=3)
        p.fill(ell(ex, 138, 5.5), "#111111")
    p.line("M352,104 L390,98 M418,98 L456,104", "#3a2619", 7)
    p.form(ell(404, 200, 22, 30), "#6e1620", line=OUT, lw=3)
    p.fill(ell(404, 214, 12, 9), "#e0626e")
    p.form(ell(324, 190, 26, 44), *SKIN, sh=(8, 8), li=3, tf="rotate(-12 324 190)")
    p.form(ell(484, 190, 26, 44), *SKIN, sh=(8, 8), li=3, tf="rotate(12 484 190)")
    p.form("M464,72 C472,88 478,96 472,106 C466,112 456,106 458,96 Z", "#9fd6f2", "#6fb2d6", sh=(3, 3), lw=2.5)
    p.end()
    p.save("thumb_shock")


def ramble():
    p = Pic(512, 390)
    bubble = ("M38,8 H474 A30,30 0 0,1 504,38 V302 A30,30 0 0,1 474,332 H124 L40,380 L64,332 H38 "
              "A30,30 0 0,1 8,302 V38 A30,30 0 0,1 38,8 Z")
    p.fill(bubble, "#000000", 0.18, tf="translate(8,8)")
    p.form(bubble, "#fbfaf7", "#e2ddd3", None, sh=(10, 10), lw=4)
    p.fill(ell(52, 50, 22), "#2f3a35")
    p.line("M52,50 m-2,0 a4,4 0 1,1 8,0 a9,9 0 1,1 -18,0 a14,14 0 1,1 28,0", "#f4f1ea", 3)
    rows = [(34, 96, 440), (34, 120, 420), (34, 144, 446), (34, 168, 300), (58, 198, 380), (58, 222, 410),
            (58, 246, 350), (34, 270, 430), (34, 294, 440)]
    for x, y, w in rows:
        p.fill(rrect(x, y, w, 13, 6.5), "#d4d0c8")
    for y in (204, 228, 252):
        p.fill(ell(44, y, 6), "#d4d0c8")
    p.fill(rrect(120, 120, 90, 13, 6.5), "#a9a49a")
    p.fill(rrect(300, 222, 110, 13, 6.5), "#a9a49a")
    p.fill("M12,214 H500 V302 A26,26 0 0,1 474,328 H38 A26,26 0 0,1 12,302 Z",
           p.lin("#fbfaf7", "#fbfaf7", o1=0, o2=1))
    p.form(rrect(186, 280, 140, 38, 19), "#2f3a35", line=None)
    p.line("M296,294 L304,302 L312,294", "#f4f1ea", 4)
    p.save("ramble")


GLYPHS = {
    "H": "M0,0 V60 M0,30 H36 M36,0 V60",
    "A": "M0,60 L18,0 L36,60 M8,38 H28",
    "P": "M0,60 V0 H20 C38,0 38,30 20,30 H0",
    "Q": "M36,60 V0 H16 C-2,0 -2,30 16,30 H36",  # 거꾸로 된 P
    "Y": "M0,0 L18,28 L36,0 M18,28 V60",
    "B": "M0,0 V60 H20 C40,60 40,30 20,30 H0 M0,30 H18 C34,30 34,0 18,0 H0",
    "R": "M0,60 V0 H20 C38,0 38,30 20,30 H0 M16,30 L36,60",
    "I": "M18,0 V60 M6,0 H30 M6,60 H30",
    "T": "M0,0 H36 M18,0 V60",
    "D": "M0,0 V60 H12 C44,60 44,0 12,0 Z",
    "X": "M0,60 L14,0 L26,40 L36,10 M4,30 H34",
}


def glyph_line(p, text, x, y, gap, color, w, tf=""):
    for i, ch in enumerate(text):
        p.add(f'<path d="{GLYPHS[ch]}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="round" '
              f'stroke-linejoin="round" transform="{tf} translate({x + i * gap},{y})"/>')


def poster_garbled():
    p = Pic(384, 512)
    p.form(rrect(4, 4, 376, 504, 14), "#f28fa8", line=OUT, lw=5)
    p.fill("M8,300 H376 V494 A10,10 0 0,1 366,504 H18 A10,10 0 0,1 8,494 Z", "#e2768f")
    # 뭉개진 제목 (인쇄 그림자 + 크림색 글씨)
    for dx, col in [(4, "#7a2440"), (0, "#fff4e0")]:
        glyph_line(p, "HAPPQY", 46 + dx, 40 + dx, 50, col, 10)
        glyph_line(p, "BRIHTXD", 30 + dx, 128 + dx, 44, col, 10, tf="rotate(-3 192 160)")
    # 풍선 (줄이 하나로 합쳐짐)
    p.line("M54,328 C70,380 120,400 150,420 M330,318 C318,370 260,400 150,420", "#fff4e0", 3)
    p.form(ell(54, 290, 30, 38), "#e84a5f", "#b8344a", "#ff8a96", sh=(10, 8), li=4, lw=4)
    p.form(ell(330, 280, 30, 38), "#3f8fd2", "#2c6aa3", "#86c0f0", sh=(10, 8), li=4, lw=4)
    # 케이크
    p.shadow(194, 488, 118, 10, "#7a2440", 0.35)
    tier = ("#fbf1e6", "#e5cfbd", "#ffffff")
    p.form(rrect(86, 398, 216, 88, 14), *tier, sh=(16, 8))
    p.form(rrect(118, 350, 152, 56, 12), *tier, sh=(12, 6))
    p.line("M118,366 C130,380 140,364 152,378 C166,392 176,366 190,380 C204,394 214,368 228,380 "
           "C242,392 252,366 270,376", "#e07a98", 9)
    p.line("M86,418 C104,434 118,412 136,428 C154,444 168,416 186,430 C204,444 220,416 238,430 "
           "C256,444 272,416 302,426", "#e07a98", 9)
    # 초: 하나는 공중에 떠 있고, 하나는 불꽃이 거꾸로
    for x, y, col in [(142, 318, "#7fbfe0"), (172, 318, "#f2d264"), (202, 318, "#9fd88a"), (232, 292, "#f29ac0")]:
        p.form(rrect(x, y, 11, 34, 3), col, line=OUT, lw=2.5)
    for d in ["M147,316 C140,304 147,294 147,288 C154,298 156,306 147,316 Z",
              "M177,354 C170,366 177,376 177,382 C184,372 186,364 177,354 Z",
              "M207,316 C200,304 207,294 207,288 C214,298 216,306 207,316 Z",
              "M237,290 C230,278 237,268 237,262 C244,272 246,280 237,290 Z"]:
        p.form(d, "#ffb21f", line="#c97a10", lw=2)
    for x, y, r, col in [(40, 214, 30, "#fff4e0"), (330, 232, -20, "#3f8fd2"), (300, 300, 15, "#fff4e0"),
                         (70, 340, 60, "#e84a5f")]:
        p.fill(rrect(-7, -4, 14, 8, 2), col, tf=f"translate({x},{y}) rotate({r})")
    p.save("poster_garbled")


def bubble():
    p = Pic(160, 140)
    d = "M38,8 H122 A32,32 0 0,1 154,40 V70 A32,32 0 0,1 122,102 H66 L20,134 L34,102 H38 A32,32 0 0,1 6,70 V40 A32,32 0 0,1 38,8 Z"
    p.form(d, "#fbfaf7", "#d9d4e6", None, sh=(10, 10), lw=6)
    for x in (50, 80, 110):
        p.fill(ell(x, 55, 10), "#6a5bd0")
    p.save("bubble")


# =====================================================================
#  사람 사진 vs AI 사진 (같은 액자, 같은 설명. 그림 내용으로만 구분)
# =====================================================================

PIC_AREA = (22, 22, 356, 300)


def frame():
    p = Pic(400, 480)
    p.form(rrect(4, 4, 392, 472, 12), "#f4f1ea", "#dcd5c7", None, sh=(10, 12), line="#c9c0ae", lw=3)
    c = p.clip(rrect(*PIC_AREA, 4))
    p.begin(clip=c)
    return p


def finish(p, name):
    p.end()
    p.line(rrect(*PIC_AREA, 4), "#c9c0ae", 2)
    p.save(name)


def dog_lying(p):
    fur = ("#8a5a34", "#6a4226", "#a8784f")
    p.shadow(204, 262, 96, 14, "#2a1d14", 0.45)
    p.line("M262,236 C292,230 300,214 296,200", "#6a4226", 12)
    p.form("M124,236 C130,200 190,196 236,202 C276,206 292,226 282,250 C270,270 180,272 140,262 "
           "C128,258 122,248 124,236 Z", *fur, sh=(14, 10), li=3, line=None)
    p.form("M156,214 C176,206 206,206 218,222 C210,248 176,252 156,240 Z", "#e9e0d2", "#cfc3b0", sh=(6, 6),
           line=None)
    p.form(ell(126, 214, 36, 31), *fur, sh=(8, 8), li=3, line=None)
    p.form("M104,196 C92,206 92,236 104,244 C112,232 112,210 104,196 Z", "#4e331c", line=None)
    p.form(ell(98, 224, 14, 10), "#d8c8b0", line=None)
    p.fill(ell(90, 222, 6, 5), "#1d140f")
    p.line("M118,206 L130,207", "#1d140f", 3)
    p.form(ell(156, 262, 26, 9), "#e9e0d2", line=None)
    p.form(ell(110, 252, 24, 9), "#e9e0d2", line=None)


def photo_dog_human():
    p = frame()
    p.begin("rotate(-6 200 172)")
    p.fill("M-40,-40 H440 V150 H-40 Z", p.lin("#7a6c5e", "#8d7e6e"))
    p.fill("M-40,150 H440 V420 H-40 Z", "#5f4a38")
    p.line("M-40,196 H440 M-40,250 H440 M-40,312 H440", "#523f2f", 3)
    p.fill("M-40,140 H440 V152 H-40 Z", "#cfc6b4")
    p.fill(ell(210, 262, 160, 46), "#7e4237")
    p.fill(ell(210, 262, 140, 36), "#8d4d40")
    p.form(rrect(296, 30, 74, 108, 3), "#5d5751", line=None)
    p.fill(rrect(304, 38, 58, 56, 2), "#a9b2b0")
    p.begin("translate(22,-6)", op=0.18)
    dog_lying(p)
    p.end()
    p.begin("translate(11,-3)", op=0.35)
    dog_lying(p)
    p.end()
    p.begin(op=0.8)
    dog_lying(p)
    p.end()
    p.end()
    p.fill("M22,22 H378 V322 H22 Z", p.rad("#000000", "#000000", 0.55, 0.45, 0.7, o1=0, o2=0.6, mid=0.4))
    p.fill(ell(320, 70, 120, 90), "#f3cf8f", 0.18)
    for x, y in [(60, 140), (180, 80), (260, 190), (320, 260), (110, 290), (230, 300), (350, 120), (150, 170)]:
        p.fill(ell(x, y, 2), "#ffffff", 0.2)
    p.fill(ell(44, 42, 72, 58), "#c98a78", 0.85)
    p.fill(ell(30, 30, 46, 36), "#dba08c", 0.7)
    finish(p, "photo_dog_human")


def retriever(p):
    fur = ("#e1a14f", "#b97a33", "#f6cf8c")
    p.shadow(204, 300, 100, 14, "#3d5a20", 0.45)
    p.line("M250,268 C300,270 330,250 336,218", "#c98838", 16)  # 꼬리 1
    p.line("M252,280 C304,292 340,286 352,262", "#c98838", 16)  # 꼬리 2
    p.form("M140,250 C140,196 170,178 204,178 C238,178 268,196 268,250 C268,282 238,292 204,292 "
           "C170,292 140,282 140,250 Z", *fur, sh=(16, 12), li=4, line=None)
    for x, y in [(152, 262), (178, 270), (204, 272), (230, 270), (256, 262)]:  # 다리 5개
        p.form(rrect(x - 11, y, 22, 46, 11), *fur, sh=(6, 0), li=2, line=None)
        p.form(ell(x, y + 44, 15, 8), "#f0c47c", line=None)
    p.form("M176,206 C190,228 218,228 232,206 C226,246 182,246 176,206 Z", "#f6d9a0", line=None)
    p.form("M152,122 C138,152 140,182 158,192 C170,172 170,146 152,122 Z", "#c98838", line=None)
    p.form("M256,122 C270,152 268,182 250,192 C238,172 238,146 256,122 Z", "#c98838", line=None)
    p.form(ell(204, 146, 50, 46), *fur, sh=(12, 10), li=4, line=None)
    p.form(ell(204, 172, 26, 20), "#f6d9a0", line=None)
    p.fill(ell(204, 162, 10, 7), "#2b1a10")
    p.form("M194,178 C198,198 210,198 214,178 Z", "#e46f72", line=None)
    for ex in (184, 224):
        p.fill(ell(ex, 140, 8), "#2b1a10")
        p.fill(ell(ex + 3, 137, 3), "#ffffff")


def photo_dog_ai():
    p = frame()
    p.fill("M22,22 H378 V322 H22 Z", p.lin("#f0bf78", "#f8e3b6"))
    p.fill(ell(320, 70, 70), "#fff3d6", 0.6)
    p.fill("M22,176 C60,150 110,160 150,170 C200,150 260,150 300,166 C330,154 360,158 378,168 V220 H22 Z",
           "#c8c48c")
    p.fill("M22,206 C120,186 260,190 378,200 V322 H22 Z", p.lin("#86ad4f", "#5f8a35"))
    for x, y in [(60, 280), (340, 250), (90, 236), (300, 300), (44, 252)]:
        p.fill(ell(x, y, 5), "#f6efe0")
    retriever(p)
    finish(p, "photo_dog_ai")


def photo_family_human():
    p = frame()
    p.fill("M22,22 H378 V322 H22 Z", "#7d5f42")
    p.line("M22,60 H378 M22,140 H378 M22,250 H378", "#6c5038", 2, op=0.6)
    p.begin("rotate(3 200 172)")
    p.fill("M40,36 H366 V318 H40 Z", "#3d2b1c", 0.35, tf="translate(6,6)")
    p.fill("M36,30 H366 V316 H36 Z", "#fbf9f1")
    crayon = "10 2"
    p.line("M86,76 C70,76 62,92 70,104 C78,118 102,116 106,100 C110,86 100,74 86,76", "#f2bd12", 7, dash=crayon)
    p.line("M86,56 L88,44 M114,70 L126,62 M118,98 L132,100 M60,72 L50,62 M62,110 L50,120 M92,124 L94,138",
           "#ef9f10", 5)
    p.line("M78,96 Q88,106 98,94", "#d4820a", 3)
    p.fill("M264,168 L338,168 L340,236 L268,234 Z", "#f2c48a", 0.5)
    p.line("M262,160 L262,240 L346,242 L344,160 Z", "#9a5428", 6, dash=crayon)
    p.line("M252,164 L304,112 L356,166", "#e0362d", 7, dash=crayon)
    p.line("M292,242 L292,206 L314,206 L316,242", "#9a5428", 5)
    p.line(ell(96, 170, 20), "#8a4fd6", 5, dash=crayon)
    p.line("M96,190 L72,262 L122,260 Z", "#8a4fd6", 6, dash=crayon)
    p.line("M84,214 L60,196 M108,214 L134,206 M86,262 L82,292 M108,262 L112,292", "#8a4fd6", 5)
    p.line("M88,174 Q96,182 104,172", "#8a4fd6", 3)
    p.line(ell(160, 150, 24), "#2f6fe0", 5, dash=crayon)
    p.line("M160,174 L162,250 M162,200 L132,212 M162,200 L196,190 M162,250 L146,294 M162,250 L180,294",
           "#2f6fe0", 6)
    p.line("M150,156 Q160,166 172,154", "#2f6fe0", 3)
    p.line(ell(216, 214, 15), "#e0362d", 5, dash=crayon)
    p.line("M216,229 L216,268 M216,244 L198,234 M216,244 L236,236 M216,268 L206,292 M216,268 L228,292",
           "#e0362d", 5)
    p.line("M210,218 Q216,224 222,216", "#e0362d", 3)
    p.line("M196,118 C186,104 168,116 182,132 L196,146 L212,130 C224,114 206,104 196,118", "#f04a75", 5)
    p.line("M42,300 L54,286 L64,300 L76,284 L88,300 L100,286 L112,300 L126,284 L138,300 L152,286 L166,300 "
           "L180,284 L192,300 L206,286 L220,300 L234,284 L248,300 L264,286 L278,300 L292,284 L308,300 "
           "L322,286 L336,300 L352,286 L362,300", "#3fae3a", 5, dash=crayon)
    p.end()
    finish(p, "photo_family_human")


def person(p, x, y, shirt, hair, s=1.0, arms=None):
    """반질반질한 '완벽한' 가족 그림용 사람 하나 (x, y = 발 가운데)."""
    sk = ("#f2c6a4", "#d69c78", "#fde0cb")
    p.begin(f"translate({x},{y}) scale({s})")
    p.shadow(0, 0, 40, 8, "#5a3a20", 0.35)
    p.form("M-30,-6 C-34,-60 -28,-100 0,-104 C28,-100 34,-60 30,-6 Z", shirt[0], shirt[1], shirt[2],
           sh=(12, 0), li=3, line=None)
    for d in (arms or []):
        p.line(d, shirt[1], 17)
        p.line(d, shirt[0], 12)
        nums = re.findall(r"-?\d+(?:\.\d+)?", d)
        p.form(ell(float(nums[-2]), float(nums[-1]), 9), *sk, sh=(3, 3), line=None)
    p.form(ell(0, -126, 26, 28), *sk, sh=(8, 6), li=3, line=None)
    p.form("M-27,-128 C-30,-160 30,-160 27,-128 C18,-146 -18,-146 -27,-128 Z", hair, line=None)
    p.fill(ell(-9, -126, 3.5), "#2b2220")
    p.fill(ell(9, -126, 3.5), "#2b2220")
    p.line("M-11,-114 Q0,-104 11,-114", "#a04a3a", 3)
    p.end()


def photo_family_ai():
    p = frame()
    p.fill("M22,22 H378 V322 H22 Z", "#eadccb")
    p.form(rrect(240, 44, 112, 130, 4), "#f8f2e4", "#e5d8c2", None, sh=(0, 12), line="#cbb79c", lw=4)
    p.line("M296,44 V174 M240,108 H352", "#cbb79c", 4)
    p.fill("M22,240 H378 V322 H22 Z", "#c9a27c")
    p.fill("M22,240 H378 V248 H22 Z", "#b38d68")
    # 아빠, 엄마(팔이 셋), 아이 — 셋 다 똑같이 웃는다
    person(p, 110, 300, ("#3f6fa8", "#2f5683", "#6e97c8"), "#3a2a20", 1.1,
           arms=["M-26,-80 C-46,-60 -44,-30 -34,-16", "M26,-80 C46,-70 64,-66 80,-74"])
    person(p, 200, 300, ("#d9645a", "#b04a42", "#ef8a80"), "#5a3522", 1.05,
           arms=["M-26,-80 C-50,-76 -66,-72 -80,-80", "M26,-80 C44,-66 60,-52 72,-44",
                 "M22,-90 C40,-110 46,-130 44,-152"])
    p.form(ell(246, 140, 10, 12), "#f2c6a4", "#d69c78", sh=(3, 3), line=None)
    person(p, 282, 300, ("#f2b33d", "#cc8f22", "#f8d27e"), "#3a2a20", 0.78,
           arms=["M-26,-80 C-40,-72 -52,-62 -60,-52"])
    finish(p, "photo_family_ai")


def photo_stew_human():
    p = frame()
    p.fill("M22,22 H378 V322 H22 Z", "#4a3324")
    p.line("M22,96 H378 M22,190 H378 M22,284 H378", "#3c281c", 3)
    p.form("M290,250 L350,236 L372,278 L340,316 L296,300 L304,276 Z", "#efeae0", "#d2c9b8", sh=(8, 8),
           line=None)
    p.line("M300,280 L330,262 M318,300 L350,282", "#d2c9b8", 2)
    p.shadow(206, 196, 140, 104, "#1d140d", 0.5)
    p.form("M80,170 C86,100 150,74 200,76 C262,78 318,104 322,170 C326,240 266,274 198,274 "
           "C130,274 76,236 80,170 Z", "#d7ae45", "#b48a2c", "#f0d07a", sh=(14, 14), li=4, line=None)
    p.form(rrect(56, 160, 30, 18, 6), "#3a2a20", line=None)
    p.form(rrect(316, 152, 30, 18, 6), "#3a2a20", line=None)
    p.fill(ell(200, 174, 104, 82), "#c39a39")
    p.form(ell(200, 176, 96, 74), "#b8352a", "#8f241c", None, sh=(-10, -12), line=None)
    for x, y, r in [(170, 150, 12), (226, 196, -8), (196, 214, 20), (150, 192, 4), (240, 150, -16)]:
        p.form(rrect(-14, -12, 28, 24, 3), "#efe6d3", "#d4c6aa", sh=(4, 4), line=None,
               tf=f"translate({x},{y}) rotate({r})")
    for x, y in [(186, 128), (260, 176), (132, 168), (214, 240), (250, 222)]:
        p.line(ell(x, y, 5), "#6c9a3e", 3)
    for x, y in [(206, 168), (162, 220), (276, 200)]:
        p.fill(f"M{x},{y} l14,-6 l6,10 l-12,8 Z", "#d2552f")
    for x, y in [(178, 184), (236, 168), (210, 130), (148, 140)]:
        p.fill(ell(x, y, 4, 3), "#e8873a")
    p.form("M210,290 C240,292 286,300 318,318 C322,326 314,330 306,326 C274,312 236,304 206,300 Z",
           "#b9bcc0", "#8d9096", sh=(3, 4), line=None)
    p.form(ell(196, 292, 18, 12), "#b9bcc0", "#8d9096", sh=(4, 4), line=None)
    p.fill(ell(214, 154, 40, 24), "#ffffff", 0.35)
    p.fill("M22,22 H378 V322 H22 Z", p.rad("#ffffff", "#ffffff", 0.52, 0.48, 0.5, o1=0.25, o2=0))
    finish(p, "photo_stew_human")


def photo_stew_ai():
    p = frame()
    p.fill("M22,22 H378 V322 H22 Z", p.lin("#3b2a20", "#5a3d2a"))
    p.fill("M22,250 H378 V322 H22 Z", "#6b4a32")
    p.fill(ell(90, 70, 30), "#f6c27a", 0.12)
    p.fill(ell(330, 100, 40), "#f6c27a", 0.1)
    p.shadow(200, 290, 130, 14, "#1a100a", 0.55)
    # 뚝배기
    p.form("M76,180 C76,250 120,292 200,292 C280,292 324,250 324,180 Z", "#4a2c22", "#2f1b14", "#7a4a36",
           sh=(18, 0), li=5, line=None)
    p.form(ell(200, 180, 124, 32), "#5a3628", line=None)
    p.form(ell(200, 180, 110, 26), "#c8402c", "#9a2a1c", None, sh=(-8, -6), line=None)
    for x, y in [(160, 176), (236, 172), (198, 186)]:
        p.form(rrect(x - 13, y - 8, 26, 14, 2), "#f4ecd8", "#d9c9a8", sh=(3, 3), line=None)
    for x, y in [(130, 180), (270, 182), (210, 170), (180, 190)]:
        p.line(ell(x, y, 5, 3), "#79a843", 3)
    for x, y in [(150, 186), (250, 186)]:
        p.line(ell(x, y, 6, 3.5), "#e04a2c", 3)
    # 수저: 숟가락 손잡이가 뚝배기 속으로 녹아 들어간다
    p.form(ell(250, 176, 24, 12), "#c4c7cc", "#8f949a", "#eef0f2", sh=(5, 4), li=2, line=None)
    p.form("M268,172 C290,168 312,166 326,176 C336,186 334,204 330,222 C328,236 334,250 330,262 "
           "C326,272 316,272 314,262 C312,248 318,236 316,222 C314,206 316,192 308,186 "
           "C296,180 282,182 270,182 Z", "#c4c7cc", "#8f949a", "#eef0f2", sh=(5, 4), li=2, line=None)
    p.form(ell(322, 268, 9, 11), "#c4c7cc", "#8f949a", sh=(3, 3), line=None)
    # 젓가락 세 짝
    for x in (90, 104, 118):
        p.form(f"M{x},304 L{x + 150},258 L{x + 152},263 L{x + 2},310 Z", "#c79a5b", "#9a7440", sh=(0, 2),
               line=None)
    for x0 in (150, 200, 250):
        p.line(f"M{x0},150 C{x0 - 14},126 {x0 + 14},110 {x0},86 C{x0 - 12},66 {x0 + 8},52 {x0},40",
               "#ffffff", 5, op=0.3)
    finish(p, "photo_stew_ai")


def photo_sky_human():
    p = frame()
    p.begin("rotate(4 200 172)")
    p.fill("M-20,-20 H420 V360 H-20 Z", p.lin("#a9b7c4", "#d8dbd6"))
    p.fill("M-20,60 C40,40 120,50 170,70 C220,48 300,52 420,76 V110 H-20 Z", "#c2c9cf")
    for x, w, h, col in [(10, 90, 150, "#868a8f"), (96, 70, 110, "#777b80"), (240, 110, 170, "#8b8f94"),
                         (340, 80, 120, "#7a7e83")]:
        p.fill(f"M{x},{340 - h} h{w} V360 H{x} Z", col)
        for wy in range(340 - h + 14, 330, 22):
            p.line(f"M{x + 8},{wy} H{x + w - 8}", "#6a6d72", 3, dash="10 8")
    p.fill(rrect(262, 230, 10, 10, 1), "#e9d9a8")
    p.fill(rrect(30, 250, 10, 10, 1), "#e9d9a8")
    p.fill("M-20,300 C10,270 40,272 60,290 C80,270 110,276 120,300 V360 H-20 Z", "#4f5a45")
    p.line("M54,0 V360", "#4a4744", 8)
    p.line("M30,40 H80", "#4a4744", 6)
    for dy in (0, 16, 32):
        p.line(f"M30,{40 + dy * 0.2} C150,{90 + dy} 280,{80 + dy} 430,{20 + dy}", "#2a2826", 2.5)
    p.end()
    p.fill("M22,22 H378 V160 H22 Z", p.lin("#ffffff", "#ffffff", o1=0.35, o2=0))
    finish(p, "photo_sky_human")


def photo_sky_ai():
    p = frame()
    p.fill("M22,22 H378 V200 H22 Z", p.lin("#ef8a4a", "#fbd38a"))
    for cx in (140, 260):  # 해가 두 개
        p.fill(ell(cx, 110, 46), "#ffe2a0", 0.55)
        p.fill(ell(cx, 110, 26), "#fff4d2")
    p.fill("M22,200 L80,150 L130,176 L200,136 L270,176 L320,150 L378,200 Z", "#e7a37a")
    p.fill("M22,200 L60,160 L110,190 L160,150 L200,176 L240,150 L290,190 L340,160 L378,200 Z", "#c97a62")
    p.fill("M22,200 H378 V322 H22 Z", p.lin("#f3b97c", "#e08b5e"))
    p.fill("M22,200 L80,270 L130,230 L200,304 L270,230 L320,270 L378,200 Z", "#e7a37a", 0.45)
    for cx in (140, 260):
        p.fill(ell(cx, 266, 16, 30), "#fff4d2", 0.7)
    p.line("M40,220 H360 M60,252 H340 M30,286 H370", "#fff4d2", 2, op=0.4)
    finish(p, "photo_sky_ai")


if __name__ == "__main__":
    os.makedirs(DEST, exist_ok=True)
    for fn in [shrimp_jesus, hand6, anime_pfp, thumb_shock, ramble, poster_garbled, bubble,
               photo_dog_human, photo_dog_ai, photo_family_human, photo_family_ai,
               photo_stew_human, photo_stew_ai, photo_sky_human, photo_sky_ai]:
        fn()
