"""게임용 실사 텍스처(이어 붙여도 이음새 없는 타일)를 코드로 만든다.

실행:  python3 godot/tools/make_textures.py   (numpy, scipy, Pillow 필요)
결과:  godot/assets/tex/*.png
 - *_albedo.png : 색
 - *_normal.png : 노멀맵 (OpenGL 방식, Godot 기본)
 - *_orm.png    : R=그늘(AO), G=거칠기, B=금속
사진을 쓰지 않으므로 저작권 걱정이 없다.
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'tex')
os.makedirs(OUT, exist_ok=True)
R = np.random.default_rng(7)


def hexc(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def fnoise(h, w, beta=2.0, seed=0, aniso=(1.0, 1.0)):
    """주기적(타일) 프랙탈 잡음, 0~1."""
    rg = np.random.default_rng(seed)
    wn = rg.standard_normal((h, w))
    fy = np.fft.fftfreq(h)[:, None] * aniso[0]
    fx = np.fft.fftfreq(w)[None, :] * aniso[1]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1
    spec = np.fft.fft2(wn) / f ** (beta / 2)
    spec[0, 0] = 0
    n = np.real(np.fft.ifft2(spec))
    n = (n - n.mean()) / (n.std() + 1e-9)
    return np.clip(0.5 + n * 0.17, 0, 1)


def blur(a, s):
    """주기적 가우시안 흐림 (픽셀 단위 시그마)."""
    h, w = a.shape[:2]
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    g = np.exp(-2 * (np.pi * s) ** 2 * (fx * fx + fy * fy))
    if a.ndim == 2:
        return np.real(np.fft.ifft2(np.fft.fft2(a) * g))
    return np.stack([np.real(np.fft.ifft2(np.fft.fft2(a[..., k]) * g)) for k in range(a.shape[2])], -1)


def normal_map(hgt, strength):
    dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 0.5
    dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 0.5
    nx, ny, nz = -dx * strength, dy * strength, np.ones_like(hgt)
    l = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / l, ny / l, nz / l], -1) * 0.5 + 0.5


def cavity_ao(hgt, s=6, k=2.5):
    d = hgt - blur(hgt, s)
    return np.clip(1 + d * k, 0.55, 1)


def save(name, rgb, mode='RGB'):
    a = np.clip(rgb, 0, 1)
    img = Image.fromarray((a * 255 + 0.5).astype(np.uint8), mode)
    img.save(os.path.join(OUT, name + '.png'), optimize=True)


def save_set(name, albedo, hgt, rough, strength, metal=0.0, ao=None):
    save(name + '_albedo', albedo)
    save(name + '_normal', normal_map(hgt, strength))
    ao = cavity_ao(hgt) if ao is None else ao
    save(name + '_orm', np.stack([ao, rough, np.full_like(rough, metal)], -1))
    print('saved', name)


N = 1024
yy, xx = np.mgrid[0:N, 0:N]


# ---------------------------------------------------------------- 벽돌 (1.2 m x 1.2 m 타일, 5장 x 16단)
def brick():
    cols, rows = 5, 16
    bw, bh = N / cols, N / rows
    row = (yy // bh).astype(int)
    off = np.where(row % 2 == 1, bw / 2, 0)
    xs = (xx + off) % N
    col = (xs // bw).astype(int)
    fx, fy = xs - col * bw, yy - row * bh
    mort = 8.0
    edge = np.minimum(np.minimum(fx, bw - fx), np.minimum(fy, bh - fy))
    wob = (fnoise(N, N, 2.6, 11) - 0.5) * 5
    m = np.clip((edge + wob - mort / 2) / 3.0, 0, 1)            # 1 = 벽돌 면
    rg = np.random.default_rng(3)
    ids = (row * 97 + col * 13) % (rows * cols * 7)
    var = rg.uniform(-1, 1, (rows * cols * 7, 3))
    burnt = rg.random(rows * cols * 7) < 0.12
    c1, c2, mortar = hexc('#b45431'), hexc('#93412a'), hexc('#b9ab98')
    t = (var[ids, 0] * 0.5 + 0.5)[..., None]
    base = c1 * (1 - t) + c2 * t
    base = base * (1 + var[ids, 1:2] * 0.07)
    base = np.where(burnt[ids][..., None], base * 0.72, base)
    face = fnoise(N, N, 1.6, 5)
    speck = (fnoise(N, N, 0.6, 6) > 0.78) * 0.12
    base = base * (0.9 + face[..., None] * 0.2) - speck[..., None] * 0.6
    mn = fnoise(N, N, 1.2, 8)
    mcol = mortar[None, None, :] * (0.85 + mn[..., None] * 0.25)
    grime = blur(fnoise(N, N, 3.0, 9), 2)
    alb = base * m[..., None] + mcol * (1 - m[..., None])
    alb *= (0.92 + grime[..., None] * 0.14)
    hgt = m * 1.0 + face * 0.25 - (1 - m) * mn * 0.2
    rough = np.clip(0.82 + face * 0.12 - m * 0.02 + (1 - m) * 0.08, 0, 1)
    save_set('brick', alb, hgt, rough, 3.0)


# ---------------------------------------------------------------- 큰 판 타일 (주황 타워: 1.1 x 0.55 m, 2.2 m 타일)
def panel():
    cols, rows = 2, 4
    bw, bh = N / cols, N / rows
    row = (yy // bh).astype(int)
    col = (xx // bw).astype(int)
    fx, fy = xx - col * bw, yy - row * bh
    edge = np.minimum(np.minimum(fx, bw - fx), np.minimum(fy, bh - fy))
    m = np.clip((edge - 3) / 2.0, 0, 1)
    rg = np.random.default_rng(4)
    var = rg.uniform(-1, 1, (rows * cols + 9,))
    v = var[(row * cols + col) % len(var)]
    face = fnoise(N, N, 2.2, 21)
    g = 0.86 + v * 0.03 + (face - 0.5) * 0.06
    alb = np.where(m > 0.5, g, 1.0)
    alb = np.repeat(alb[..., None], 3, -1)
    alb = alb * m[..., None] + np.array([1.0, 0.92, 0.88]) * (1 - m[..., None])
    hgt = m + face * 0.1
    rough = 0.55 + face * 0.15 + (1 - m) * 0.3
    save_set('panel', alb, hgt, rough, 2.0)


# ---------------------------------------------------------------- 도색 콘크리트 (흰색 기준, 3 m 타일 — 색은 Godot 에서 곱함)
def plaster():
    big = fnoise(N, N, 3.2, 31)
    mid = fnoise(N, N, 2.0, 32)
    grain = fnoise(N, N, 0.8, 33)
    streak = blur(fnoise(N, N, 2.2, 34, aniso=(0.08, 1.0)), 1.5)
    g = 0.95 + (big - 0.5) * 0.06 + (mid - 0.5) * 0.04 + (grain - 0.5) * 0.04 - np.clip(streak - 0.55, 0, 1) * 0.12
    alb = np.repeat(g[..., None], 3, -1)
    hgt = grain * 0.6 + mid * 0.4
    rough = np.clip(0.88 + (mid - 0.5) * 0.15, 0, 1)
    save_set('plaster', alb, hgt, rough, 1.2, ao=np.ones_like(g))


# ---------------------------------------------------------------- 인조잔디 (10 m 타일, 5 m 씩 밝고 어두운 띠)
def turf():
    band = 0.5 + 0.5 * np.tanh(np.sin(xx / N * 2 * np.pi) * 6)
    fib = fnoise(N, N, 0.3, 41)
    fib2 = blur(fnoise(N, N, 0.9, 42, aniso=(1.0, 0.25)), 0.6)
    patch = fnoise(N, N, 3.0, 43)
    c_dark, c_light = hexc('#3f7f30'), hexc('#5f9a43')
    t = (band * 0.75 + (patch - 0.5) * 0.4)[..., None]
    alb = c_dark * (1 - t) + c_light * t
    alb = alb * (0.86 + fib[..., None] * 0.2 + (fib2[..., None] - 0.5) * 0.12)
    hgt = fib * 0.7 + fib2 * 0.3
    rough = np.clip(0.78 + fib * 0.15, 0, 1)
    save_set('turf', alb, hgt, rough, 2.5)


# ---------------------------------------------------------------- 잔디밭 (3 m)
def grass():
    a = fnoise(N, N, 0.4, 51)
    b = blur(fnoise(N, N, 1.0, 52, aniso=(1.0, 0.3)), 0.7)
    p = fnoise(N, N, 3.0, 53)
    dry = np.clip((fnoise(N, N, 2.6, 54) - 0.62) * 4, 0, 1)
    c1, c2, c3 = hexc('#2e5622'), hexc('#4f7f31'), hexc('#8a8a48')
    t = np.clip(p * 0.6 + a * 0.4, 0, 1)[..., None]
    alb = c1 * (1 - t) + c2 * t
    alb = alb * (1 - dry[..., None] * 0.6) + c3 * dry[..., None] * 0.6
    alb *= (0.85 + b[..., None] * 0.3)
    save_set('grass', alb, a * 0.6 + b * 0.4, np.clip(0.9 + a * 0.08, 0, 1), 3.0)


# ---------------------------------------------------------------- 아스팔트 (4 m)
def asphalt():
    ag = fnoise(N, N, 0.5, 61)
    stones = (fnoise(N, N, 0.2, 62) > 0.72).astype(float)
    p = fnoise(N, N, 3.0, 63)
    g = 0.28 + (p - 0.5) * 0.08 + (ag - 0.5) * 0.08 + stones * 0.12
    alb = np.stack([g, g * 1.01, g * 1.04], -1)
    save_set('asphalt', alb, ag * 0.5 + stones * 0.5, np.clip(0.88 - stones * 0.1, 0, 1), 2.5)


# ---------------------------------------------------------------- 보도블록 (2.4 m, 0.3 x 0.3 m)
def pavers():
    n = 8
    s = N / n
    row = (yy // s).astype(int)
    col = (xx // s).astype(int)
    fx, fy = xx - col * s, yy - row * s
    edge = np.minimum(np.minimum(fx, s - fx), np.minimum(fy, s - fy))
    m = np.clip((edge - 2.5) / 2.5, 0, 1)
    rg = np.random.default_rng(71)
    var = rg.uniform(-1, 1, (n * n,))
    v = var[(row * n + col) % (n * n)]
    face = fnoise(N, N, 1.4, 72)
    dirt = fnoise(N, N, 3.0, 73)
    g = 0.62 + v * 0.05 + (face - 0.5) * 0.08 - np.clip(dirt - 0.6, 0, 1) * 0.3
    alb = np.stack([g * 1.02, g, g * 0.95], -1) * m[..., None] + np.array([0.35, 0.34, 0.32]) * (1 - m[..., None])
    save_set('pavers', alb, m + face * 0.15, np.clip(0.86 + (1 - m) * 0.1, 0, 1), 2.5)


# ---------------------------------------------------------------- 옥상 콘크리트 (6 m, 1.5 m 줄눈)
def roof():
    s = N / 4
    fx, fy = xx % s, yy % s
    edge = np.minimum(np.minimum(fx, s - fx), np.minimum(fy, s - fy))
    m = np.clip((edge - 1.5) / 2, 0, 1)
    big = fnoise(N, N, 3.0, 81)
    grain = fnoise(N, N, 0.9, 82)
    stain = np.clip((fnoise(N, N, 2.8, 83) - 0.55) * 3, 0, 1)
    g = 0.62 + (big - 0.5) * 0.12 + (grain - 0.5) * 0.06 - stain * 0.18
    g = g * (0.7 + 0.3 * m)
    alb = np.stack([g, g * 1.0, g * 0.97], -1)
    save_set('roof', alb, grain * 0.5 + m * 0.5, np.clip(0.9 + grain * 0.08, 0, 1), 1.5)


# ---------------------------------------------------------------- 아파트 외벽 (가로 8 m x 세로 5.7 m = 2개 층 x 2세대)
def apartment():
    W, H = 1024, 730
    y, x = np.mgrid[0:H, 0:W]
    ppm = W / 8.0
    fl = H / 2
    wall = np.ones((H, W, 3)) * hexc('#e6e3dc')
    wall *= (0.94 + fnoise(H, W, 2.6, 91)[..., None] * 0.1)
    hgt = np.zeros((H, W)) + 0.5
    rough = np.full((H, W), 0.85)
    for k in range(2):
        top = k * fl
        for u in range(2):
            x0 = u * W / 2 + 0.45 * ppm
            x1 = (u + 1) * W / 2 - 0.45 * ppm
            wy0, wy1 = top + 0.45 * ppm, top + 2.2 * ppm      # 창 (위에서부터)
            inwin = (x >= x0) & (x < x1) & (y >= wy0) & (y < wy1)
            sky = np.clip((y - wy0) / (wy1 - wy0), 0, 1)
            glass = np.stack([0.20 + 0.25 * (1 - sky), 0.26 + 0.28 * (1 - sky), 0.32 + 0.3 * (1 - sky)], -1)
            curtain = (fnoise(H, W, 1.0, 92 + k * 2 + u, aniso=(0.05, 1)) > 0.55) & (np.random.default_rng(k * 3 + u).random() < 0.6)
            glass = np.where(curtain[..., None], glass * 0.6 + np.array([0.75, 0.72, 0.65]) * 0.4, glass)
            wall = np.where(inwin[..., None], glass, wall)
            hgt = np.where(inwin, 0.1, hgt)
            rough = np.where(inwin, 0.08, rough)
            for xm in np.linspace(x0, x1, 4):                   # 창틀
                fr = (np.abs(x - xm) < 3) & (y >= wy0) & (y < wy1)
                wall = np.where(fr[..., None], 0.85, wall)
                hgt = np.where(fr, 0.4, hgt)
            for ym in (wy0, wy1):
                fr = (np.abs(y - ym) < 3) & (x >= x0) & (x < x1)
                wall = np.where(fr[..., None], 0.85, wall)
            rail_y0 = wy1 - 0.9 * ppm                           # 난간 (유리 + 손잡이)
            rail = (x >= x0) & (x < x1) & (y >= rail_y0) & (y < wy1)
            wall = np.where(rail[..., None], wall * 0.75 + 0.2, wall)
            hr = (np.abs(y - rail_y0) < 2.5) & (x >= x0) & (x < x1)
            wall = np.where(hr[..., None], 0.55, wall)
        slab = (np.abs(y - (top + 2.55 * ppm)) < 0.12 * ppm)
        wall = np.where(slab[..., None], wall * 0.86, wall)
        hgt = np.where(slab, 0.7, hgt)
    divider = (np.abs(x - W / 2) < 0.12 * ppm) | (x < 0.12 * ppm) | (x > W - 0.12 * ppm)
    wall = np.where(divider[..., None], wall * 0.92, wall)
    save('apartment_albedo', wall)
    save('apartment_normal', normal_map(blur(hgt, 1), 2.0))
    save('apartment_orm', np.stack([cavity_ao(hgt, 4, 1.5), rough, np.zeros_like(rough)], -1))
    print('saved apartment')


# ---------------------------------------------------------------- 나무껍질 (1 m)
def bark():
    a = blur(fnoise(N, N, 1.4, 101, aniso=(1.0, 0.12)), 1)
    b = fnoise(N, N, 0.9, 102)
    g = 0.18 + a * 0.28 + (b - 0.5) * 0.08
    alb = np.stack([g * 1.15, g * 0.95, g * 0.75], -1)
    save_set('bark', alb, a * 0.8 + b * 0.2, np.full((N, N), 0.92), 4.0)


# ---------------------------------------------------------------- 잎 뭉치 (잎 카드용, 투명 배경)
def leaves(name, cols, seed, kind='round'):
    S = 512
    ss = 2
    img = Image.new('RGBA', (S * ss, S * ss), (0, 0, 0, 0))
    hmap = Image.new('L', (S * ss, S * ss), 0)
    d = ImageDraw.Draw(img)
    dh = ImageDraw.Draw(hmap)
    rg = np.random.default_rng(seed)
    cx = cy = S * ss / 2
    n = 150 if kind != 'pine' else 320
    for i in range(n):
        r = rg.random() ** 0.75 * S * ss * 0.4
        a = rg.uniform(0, 2 * np.pi)
        px, py = cx + np.cos(a) * r, cy + np.sin(a) * r
        ang = a + rg.uniform(-0.8, 0.8)
        c = np.array(cols[rg.integers(len(cols))]) * rg.uniform(0.75, 1.15)
        col = tuple(int(np.clip(v, 0, 1) * 255) for v in c) + (255,)
        if kind == 'pine':
            L = rg.uniform(40, 80) * ss
            w = 3 * ss
            dx, dy = np.cos(ang) * L, np.sin(ang) * L
            d.line([(px, py), (px + dx, py + dy)], fill=col, width=int(w))
            dh.line([(px, py), (px + dx, py + dy)], fill=200, width=int(w))
            continue
        L = rg.uniform(46, 70) * ss
        W_ = L * rg.uniform(0.38, 0.5)
        t = np.linspace(0, 1, 24)
        half = np.sin(np.pi * t) ** 0.8 * W_ / 2
        pts_l = [(t_ * L, h_) for t_, h_ in zip(t, half)]
        pts = pts_l + [(t_ * L, -h_) for t_, h_ in zip(t[::-1], half[::-1])]
        ca, sa = np.cos(ang), np.sin(ang)
        poly = [(px + x_ * ca - y_ * sa, py + x_ * sa + y_ * ca) for x_, y_ in pts]
        d.polygon(poly, fill=col)
        dh.polygon(poly, fill=int(120 + rg.integers(0, 120)))
        mid = [(px, py), (px + L * ca, py + L * sa)]
        dk = tuple(int(v * 0.7) for v in col[:3]) + (255,)
        d.line(mid, fill=dk, width=ss)
    img = img.resize((S, S), Image.LANCZOS)
    hm = np.asarray(hmap.filter(ImageFilter.GaussianBlur(3 * ss)).resize((S, S), Image.LANCZOS)) / 255.0
    a = np.asarray(img).astype(float) / 255
    rgb = a[..., :3] / np.maximum(a[..., 3:], 1e-3)
    # 투명 가장자리 색 번짐 막기: 빈 곳에 주변 평균색
    fill = blur(a[..., :3], 12) / np.maximum(blur(a[..., 3:], 12), 1e-3)
    rgb = np.where(a[..., 3:] > 0.02, rgb, fill)
    out = np.concatenate([np.clip(rgb, 0, 1), a[..., 3:]], -1)
    Image.fromarray((out * 255).astype(np.uint8), 'RGBA').save(os.path.join(OUT, name + '_albedo.png'), optimize=True)
    save(name + '_normal', normal_map(hm, 6.0))
    print('saved', name)


# ---------------------------------------------------------------- 철망 · 골망 (투명)
def mesh_tex(name, color, cell, wire, diamond):
    S = 256
    y, x = np.mgrid[0:S, 0:S].astype(float)
    if diamond:
        u, v = (x + y) % cell, (x - y) % cell
    else:
        u, v = x % cell, y % cell
    du = np.minimum(u, cell - u)
    dv = np.minimum(v, cell - v)
    a = np.clip(wire - np.minimum(du, dv), 0, 1)
    c = hexc(color)
    shade = 0.75 + 0.25 * np.clip(1 - np.minimum(du, dv) / wire, 0, 1)
    rgb = c[None, None, :] * shade[..., None]
    out = np.concatenate([rgb, a[..., None]], -1)
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), 'RGBA').save(os.path.join(OUT, name + '_albedo.png'))
    print('saved', name)


def clouds():
    # 하늘 구름용 이어지는 잡음 (흑백)
    a = fnoise(512, 512, beta=2.4, seed=77)
    b = fnoise(512, 512, beta=1.6, seed=78)
    g = np.clip(a * 0.75 + b * 0.25, 0, 1)
    Image.fromarray((g * 255).astype(np.uint8), 'L').save(os.path.join(OUT, 'clouds.png'), optimize=True)
    print('saved clouds')


if __name__ == '__main__':
    import sys
    if 'clouds' in sys.argv:
        clouds()
        raise SystemExit
    clouds()
    brick()
    panel()
    plaster()
    turf()
    grass()
    asphalt()
    pavers()
    roof()
    apartment()
    bark()
    leaves('leaves_round', [hexc('#2f5a1f'), hexc('#4b7a2c'), hexc('#3d6b26'), hexc('#5e8c35')], 111)
    leaves('leaves_red', [hexc('#8a3a22'), hexc('#b0582e'), hexc('#c77a35'), hexc('#7a2e1c')], 112)
    leaves('leaves_pine', [hexc('#1f3d1c'), hexc('#2f5a2a'), hexc('#284a22')], 113, kind='pine')
    mesh_tex('chainlink', '#3f8f4f', 64, 3.2, True)
    mesh_tex('net', '#f4f4f4', 64, 3.0, False)
