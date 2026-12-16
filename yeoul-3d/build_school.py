"""전주여울초등학교 3D 모델 (Blender 5.x / bpy)

실행 예:
  python build_school.py --out renders/photo.png --w 1400 --h 420 --samples 64
  python build_school.py --view hero --out renders/hero.png --w 1920 --h 1080 --blend yeoul.blend

좌표: x = 동쪽, y = 북쪽, z = 위 (단위 m). 학교 중심 기준.
건물 바닥 윤곽은 OpenStreetMap(© OpenStreetMap contributors, ODbL)에서 가져왔고,
입면(창문, 색, 원통, 주황 타워 등)은 학교 홈페이지 전경 사진을 보고 만들었다.
"""
import argparse
import json
import math
import os
import random
import sys

import bpy  # noqa: E402  (bpy 를 먼저 불러야 addon_utils 가 생김)
import addon_utils
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))

ap = argparse.ArgumentParser()
ap.add_argument('--out', default=os.path.join(HERE, 'renders', 'photo.png'))
ap.add_argument('--w', type=int, default=700)
ap.add_argument('--h', type=int, default=210)
ap.add_argument('--samples', type=int, default=16)
ap.add_argument('--view', default='photo', help='photo | hero | air | front')
ap.add_argument('--cam', default='', help='x,y,z,tx,ty,tz,hfov_deg,shift_y (덮어쓰기)')
ap.add_argument('--blend', default='', help='.blend 파일로도 저장')
ap.add_argument('--font', default=os.path.join(HERE, 'fonts', 'NanumGothicEB.ttf'))
ap.add_argument('--norender', action='store_true')
ap.add_argument('--look', default='day', help='day (낮, 사진 비교용) | cine (노을 시네마틱)')
ap.add_argument('--shot', default='', help='cine 컷 이름 (SHOTS 참고). 주면 --seq 폴더에 프레임을 렌더')
ap.add_argument('--seq', default='', help='프레임 저장 폴더')
ap.add_argument('--fps', type=int, default=24)
ap.add_argument('--fstart', type=int, default=0)
ap.add_argument('--fend', type=int, default=-1)
ap.add_argument('--fstep', type=int, default=1)
ap.add_argument('--t', type=float, default=-1, help='컷 안의 한 순간(0~1)만 스틸로 렌더')
ap.add_argument('--export', default='', help='.fbx / .glb 로 내보내기 (언리얼용)')
args = ap.parse_args([a for a in sys.argv[1:] if a != '--'])

bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable('cycles', default_set=True)
sc = bpy.context.scene
COL = sc.collection
plan = json.load(open(os.path.join(HERE, 'data', 'plan.json')))
rng = random.Random(7)
crng = random.Random(11)   # 시네마틱 전용 (기존 배치 난수를 건드리지 않게 따로)
CINE = args.look == 'cine'
# 시네마틱 조명 값 (하늘 밝기, 해 세기, 안개 밀도, 노출, 안개 범위, 창문 불빛 세기/켜진 비율)
SKY_STR, SUN_E, HAZE, EXPO, HAZE_SIZE, LIT_P, LIT_F = 0.2, 6.5, 0.003, 0.25, 260.0, 1.1, 0.42
SUN_AZ, SUN_EL = 245.0, 2.6        # 나침반 방위(북=0, 동=90), 고도. 12월 해 질 녘 (서남서)
for _kv in os.environ.get('YEOUL_TUNE', '').split(','):   # 실험용: YEOUL_TUNE="HAZE=0.006,SUN_E=4"
    if '=' in _kv:
        _k, _v = _kv.split('=')
        globals()[_k.strip()] = float(_v)

FH = 3.4          # 층고 (서쪽 동)
FHN = 4.05        # 층고 (북쪽 본관: 사진에서 더 높아 보임)
NF = 5            # 층수
H = FH * NF       # 17.0 m
HN = FHN * NF     # 20.25 m
F = 0.08          # 외벽 앞면 (코어보다 살짝 앞)


# ---------------------------------------------------------------- 재질
def lin(h, a=1.0):
    h = h.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (a,)


def new_mat(name):
    m = bpy.data.materials.new(name)
    if m.node_tree is None:
        m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes.get('Principled BSDF')
    if b is None:
        b = nt.nodes.new('ShaderNodeBsdfPrincipled')
        out = nt.nodes.get('Material Output') or nt.nodes.new('ShaderNodeOutputMaterial')
        nt.links.new(b.outputs[0], out.inputs[0])
    return m, nt, b


def pmat(name, hexc, rough=0.8, metal=0.0, spec=0.5, alpha=1.0, emit=None, es=0.0):
    m, nt, b = new_mat(name)
    b.inputs['Base Color'].default_value = lin(hexc)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    b.inputs['Specular IOR Level'].default_value = spec
    if alpha < 1:
        b.inputs['Alpha'].default_value = alpha
    if emit:
        b.inputs['Emission Color'].default_value = lin(emit)
        b.inputs['Emission Strength'].default_value = es
    return m


def world_uv(nt):
    """벽 방향과 상관없이 (x+y, z) 로 무늬를 입히는 좌표."""
    N, L = nt.nodes, nt.links
    g = N.new('ShaderNodeNewGeometry')
    s = N.new('ShaderNodeSeparateXYZ')
    L.new(g.outputs['Position'], s.inputs[0])
    a = N.new('ShaderNodeMath')
    a.operation = 'ADD'
    L.new(s.outputs[0], a.inputs[0])
    L.new(s.outputs[1], a.inputs[1])
    c = N.new('ShaderNodeCombineXYZ')
    L.new(a.outputs[0], c.inputs[0])
    L.new(s.outputs[2], c.inputs[1])
    return c.outputs[0]


def brick_mat(name, c1, c2, mortar, bw=0.24, rh=0.07, ms=0.012, offset=0.5, rough=0.9,
              alpha_from_mortar=False):
    m, nt, b = new_mat(name)
    N, L = nt.nodes, nt.links
    br = N.new('ShaderNodeTexBrick')
    br.offset = offset
    br.inputs['Color1'].default_value = lin(c1)
    br.inputs['Color2'].default_value = lin(c2)
    br.inputs['Mortar'].default_value = lin(mortar)
    br.inputs['Scale'].default_value = 1.0
    br.inputs['Mortar Size'].default_value = ms
    br.inputs['Brick Width'].default_value = bw
    br.inputs['Row Height'].default_value = rh
    L.new(world_uv(nt), br.inputs['Vector'])
    L.new(br.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = rough
    if alpha_from_mortar:
        L.new(br.outputs['Fac'], b.inputs['Alpha'])
    return m


def noise_mat(name, c1, c2, scale=0.5, rough=0.85, lo=0.35, hi=0.65, spec=0.5, coord='pos', bump=0.0):
    m, nt, b = new_mat(name)
    N, L = nt.nodes, nt.links
    nz = N.new('ShaderNodeTexNoise')
    nz.inputs['Scale'].default_value = scale
    nz.inputs['Detail'].default_value = 6
    if coord == 'pos':
        g = N.new('ShaderNodeNewGeometry')
        L.new(g.outputs['Position'], nz.inputs['Vector'])
    ramp = N.new('ShaderNodeValToRGB')
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = lo, lin(c1)
    e[1].position, e[1].color = hi, lin(c2)
    L.new(nz.outputs['Fac'], ramp.inputs['Fac'])
    L.new(ramp.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = rough
    b.inputs['Specular IOR Level'].default_value = spec
    if bump:
        bp = N.new('ShaderNodeBump')
        bp.inputs['Strength'].default_value = bump
        nz2 = N.new('ShaderNodeTexNoise')
        nz2.inputs['Scale'].default_value = scale * 12
        g2 = N.new('ShaderNodeNewGeometry')
        L.new(g2.outputs['Position'], nz2.inputs['Vector'])
        L.new(nz2.outputs['Fac'], bp.inputs['Height'])
        L.new(bp.outputs['Normal'], b.inputs['Normal'])
    return m


def stripe_mat(name, c1, c2, period=0.25, duty=0.55, axis='z', rough=0.6):
    """가로줄(난간)·세로줄(금속 패널) 무늬."""
    m, nt, b = new_mat(name)
    N, L = nt.nodes, nt.links
    s = N.new('ShaderNodeSeparateXYZ')
    g = N.new('ShaderNodeNewGeometry')
    L.new(g.outputs['Position'], s.inputs[0])
    src = s.outputs[2]
    if axis == 'h':
        a = N.new('ShaderNodeMath')
        a.operation = 'ADD'
        L.new(s.outputs[0], a.inputs[0])
        L.new(s.outputs[1], a.inputs[1])
        src = a.outputs[0]
    md = N.new('ShaderNodeMath')
    md.operation = 'PINGPONG'
    md.inputs[1].default_value = period / 2
    L.new(src, md.inputs[0])
    gt = N.new('ShaderNodeMath')
    gt.operation = 'GREATER_THAN'
    gt.inputs[1].default_value = period / 2 * duty
    L.new(md.outputs[0], gt.inputs[0])
    ramp = N.new('ShaderNodeValToRGB')
    ramp.color_ramp.interpolation = 'CONSTANT'
    e = ramp.color_ramp.elements
    e[0].color = lin(c1)
    e[1].position, e[1].color = 0.5, lin(c2)
    L.new(gt.outputs[0], ramp.inputs['Fac'])
    L.new(ramp.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = rough
    return m


M = {}
M['brick'] = brick_mat('brick', '#b2502b', '#9d4324', '#bfa58c')
M['brick2'] = brick_mat('brick2', '#a84b29', '#923f22', '#b9a088')
M['orange'] = brick_mat('orange_grid', '#e8441e', '#de3d1a', '#f5a383', bw=1.1, rh=0.55, ms=0.03, offset=0.0, rough=0.6)
M['white'] = noise_mat('white', '#e4e3dd', '#efeee9', scale=0.3)
M['white2'] = noise_mat('white_panel', '#d6d6d1', '#e2e2dd', scale=0.4)
M['beige'] = pmat('beige', '#e3d7c3')
M['peach'] = pmat('peach', '#dfa47c')
M['yellow'] = noise_mat('yellow', '#f0c814', '#f7d628', scale=0.4, rough=0.55)
M['yellowtrim'] = pmat('yellow_trim', '#efc419', rough=0.5)
M['red'] = pmat('red', '#d63426', rough=0.5)
M['pink'] = pmat('pink', '#e7a1a6', rough=0.5)
M['blue'] = pmat('blue', '#1f4fb0', rough=0.45)
M['navy'] = pmat('navy', '#1b3f86', rough=0.5)
M['gray'] = noise_mat('gray', '#8f9496', '#a0a5a7', scale=0.3)
M['metal'] = stripe_mat('metal_band', '#8e9396', '#a3a8aa', period=0.35, duty=0.5, axis='h')
M['rail_stripe'] = stripe_mat('rail_stripe', '#f1f1ee', '#6d7277', period=0.18, duty=0.6, axis='z', rough=0.5)
M['frame'] = pmat('frame', '#e9ebe8', rough=0.4)
M['darkframe'] = pmat('darkframe', '#3a3f42', rough=0.4)
M['sill'] = pmat('sill', '#d9d7d0')
M['granite'] = noise_mat('granite', '#8a8783', '#a19d97', scale=3.0)
M['roof'] = noise_mat('roof', '#9c9e98', '#b4b6af', scale=0.2)
M['dark'] = pmat('dark_interior', '#1c2124', rough=0.7)

m, nt, b = new_mat('glass')
N, L = nt.nodes, nt.links
_g = N.new('ShaderNodeNewGeometry')
_n = N.new('ShaderNodeTexNoise')
_n.inputs['Scale'].default_value = 0.45
_n.inputs['Detail'].default_value = 2
L.new(_g.outputs['Position'], _n.inputs['Vector'])
_r = N.new('ShaderNodeValToRGB')
_e = _r.color_ramp.elements
_e[0].position, _e[0].color = 0.5, lin('#18232a')
_e[1].position, _e[1].color = 0.72, lin('#55686e')
L.new(_n.outputs['Fac'], _r.inputs['Fac'])
L.new(_r.outputs['Color'], b.inputs['Base Color'])
b.inputs['Roughness'].default_value = 0.04
b.inputs['Specular IOR Level'].default_value = 0.8
M['glass'] = m

M['turf'] = noise_mat('turf', '#4b8a38', '#6aa04a', scale=0.08, rough=0.95, spec=0.2)
M['grass'] = noise_mat('grass', '#355f26', '#4f7d33', scale=0.5, rough=0.95, spec=0.2, bump=0.4)
M['ground'] = noise_mat('ground', '#a8a399', '#bdb8ad', scale=0.15, rough=0.9)
M['asphalt'] = noise_mat('asphalt', '#55585a', '#6a6d6e', scale=1.5, rough=0.9)
M['leaf1'] = noise_mat('leaf_round', '#24481a', '#4b7a2c', scale=1.2, rough=0.9, spec=0.3, bump=0.8, lo=0.3, hi=0.7)
M['leaf2'] = noise_mat('leaf_pine', '#1d3816', '#365f24', scale=1.4, rough=0.9, spec=0.3, bump=0.8, lo=0.3, hi=0.7)
M['leaf3'] = noise_mat('leaf_red', '#7a3b2a', '#a5573a', scale=1.4, rough=0.9, spec=0.3, bump=0.8)
M['hedge'] = noise_mat('hedge', '#24461a', '#3c6a27', scale=2.0, rough=0.95, spec=0.2, bump=1.0)
M['trunk'] = pmat('trunk', '#4b3a2c', rough=0.95)
M['fencepost'] = pmat('fence_post', '#3f8f4f', rough=0.5)
M['fencemesh'] = brick_mat('fence_mesh', '#3f8f4f', '#3f8f4f', '#3f8f4f', bw=0.06, rh=0.06, ms=0.006, offset=0.0,
                           rough=0.5, alpha_from_mortar=True)
M['net'] = brick_mat('goal_net', '#f4f4f4', '#f4f4f4', '#f4f4f4', bw=0.12, rh=0.12, ms=0.01, offset=0.0,
                     alpha_from_mortar=True)
M['greenglass'] = pmat('canopy_glass', '#5aa86c', rough=0.15, alpha=0.75)
M['solar'] = pmat('solar', '#1f2c44', rough=0.15, spec=0.8)
M['pole'] = pmat('pole', '#9aa0a4', rough=0.4, metal=0.6)
M['apt'] = stripe_mat('apartment', '#e9e7e2', '#b9bcbc', period=2.8, duty=0.7, axis='z', rough=0.8)
M['clockface'] = pmat('clock_face', '#f7f7f4', rough=0.3)
M['black'] = pmat('black', '#151515')
M['line'] = pmat('pitch_line', '#ecebe6', rough=0.85)
M['lamphead'] = pmat('lamp_head', '#e9ebe8', rough=0.4, emit='#ffd39a', es=30.0 if CINE else 0.0)


# ---------------------------------------------------------------- 시네마틱 재질 (--look cine)
def _socket_of(nt, b, name):
    """Principled 입력에 연결된 소켓을 돌려준다. 연결이 없으면 값 노드를 만든다."""
    inp = b.inputs[name]
    if inp.is_linked:
        return inp.links[0].from_socket
    rgb = nt.nodes.new('ShaderNodeRGB')
    rgb.outputs[0].default_value = inp.default_value
    return rgb.outputs[0]


def add_grime(mat, strength=0.22, foot=0.18):
    """세로로 흘러내린 얼룩 + 바닥 쪽 때. 깨끗한 CG 느낌을 없앤다."""
    nt = mat.node_tree
    N, L = nt.nodes, nt.links
    b = next(n for n in N if n.type == 'BSDF_PRINCIPLED')
    src = _socket_of(nt, b, 'Base Color')
    g = N.new('ShaderNodeNewGeometry')
    sc_ = N.new('ShaderNodeVectorMath')
    sc_.operation = 'MULTIPLY'
    sc_.inputs[1].default_value = (1.4, 1.4, 0.09)
    L.new(g.outputs['Position'], sc_.inputs[0])
    nz = N.new('ShaderNodeTexNoise')
    nz.inputs['Scale'].default_value = 1.0
    nz.inputs['Detail'].default_value = 5
    L.new(sc_.outputs[0], nz.inputs['Vector'])
    ramp = N.new('ShaderNodeValToRGB')
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.38, (1 - strength, 1 - strength * 1.05, 1 - strength * 1.15, 1)
    e[1].position, e[1].color = 0.68, (1, 1, 1, 1)
    L.new(nz.outputs['Fac'], ramp.inputs['Fac'])
    m1 = N.new('ShaderNodeMix')
    m1.data_type, m1.blend_type = 'RGBA', 'MULTIPLY'
    m1.inputs[0].default_value = 1.0
    L.new(src, m1.inputs[6])
    L.new(ramp.outputs['Color'], m1.inputs[7])
    # 바닥 60cm 정도는 흙탕물 때
    sep = N.new('ShaderNodeSeparateXYZ')
    L.new(g.outputs['Position'], sep.inputs[0])
    mr = N.new('ShaderNodeMapRange')
    mr.inputs['From Min'].default_value = 0.0
    mr.inputs['From Max'].default_value = 0.9
    mr.inputs['To Min'].default_value = foot
    mr.inputs['To Max'].default_value = 0.0
    L.new(sep.outputs[2], mr.inputs['Value'])
    m2 = N.new('ShaderNodeMix')
    m2.data_type, m2.blend_type = 'RGBA', 'MULTIPLY'
    L.new(mr.outputs['Result'], m2.inputs[0])
    L.new(m1.outputs[2], m2.inputs[6])
    m2.inputs[7].default_value = lin('#6b5f52')
    L.new(m2.outputs[2], b.inputs['Base Color'])


def add_brick_relief(mat, strength=0.35):
    nt = mat.node_tree
    br = next((n for n in nt.nodes if n.type == 'TEX_BRICK'), None)
    if br is None:
        return
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    inv = nt.nodes.new('ShaderNodeMath')
    inv.operation = 'SUBTRACT'
    inv.inputs[0].default_value = 1.0
    nt.links.new(br.outputs['Fac'], inv.inputs[1])
    bp = nt.nodes.new('ShaderNodeBump')
    bp.inputs['Strength'].default_value = strength
    bp.inputs['Distance'].default_value = 0.01
    nt.links.new(inv.outputs[0], bp.inputs['Height'])
    nt.links.new(bp.outputs['Normal'], b.inputs['Normal'])


def lit_glass_mat(lit_frac=0.55, power=5.0):
    """방(층×칸) 단위로 무작위로 불이 켜진 유리창."""
    m, nt, b = new_mat('glass_lit')
    N, L = nt.nodes, nt.links
    g = N.new('ShaderNodeNewGeometry')
    off = N.new('ShaderNodeVectorMath')
    off.operation = 'ADD'
    off.inputs[1].default_value = (0.3, 0.3, 0.9)
    L.new(g.outputs['Position'], off.inputs[0])
    snap = N.new('ShaderNodeVectorMath')
    snap.operation = 'SNAP'
    snap.inputs[1].default_value = (7.5, 7.5, FH)
    L.new(off.outputs[0], snap.inputs[0])
    wn_ = N.new('ShaderNodeTexWhiteNoise')
    wn_.noise_dimensions = '3D'
    L.new(snap.outputs[0], wn_.inputs['Vector'])
    sep = N.new('ShaderNodeSeparateColor')
    L.new(wn_.outputs['Color'], sep.inputs[0])
    on = N.new('ShaderNodeMath')
    on.operation = 'LESS_THAN'
    on.inputs[1].default_value = lit_frac
    L.new(sep.outputs[0], on.inputs[0])
    lvl = N.new('ShaderNodeMapRange')          # 방마다 밝기 조금씩 다르게
    lvl.inputs['To Min'].default_value = 0.55
    lvl.inputs['To Max'].default_value = 1.0
    L.new(sep.outputs[2], lvl.inputs['Value'])
    mul = N.new('ShaderNodeMath')
    mul.operation = 'MULTIPLY'
    L.new(on.outputs[0], mul.inputs[0])
    L.new(lvl.outputs['Result'], mul.inputs[1])
    sepz = N.new('ShaderNodeSeparateXYZ')
    L.new(g.outputs['Position'], sepz.inputs[0])
    fz = N.new('ShaderNodeMath')
    fz.operation = 'WRAP'
    fz.inputs[1].default_value = 0.0
    fz.inputs[2].default_value = FH
    L.new(sepz.outputs[2], fz.inputs[0])
    grad = N.new('ShaderNodeMapRange')
    grad.inputs['From Min'].default_value = 0.8
    grad.inputs['From Max'].default_value = 3.0
    grad.inputs['To Min'].default_value = 0.35
    grad.inputs['To Max'].default_value = 1.4
    L.new(fz.outputs[0], grad.inputs['Value'])
    mulg = N.new('ShaderNodeMath')
    mulg.operation = 'MULTIPLY'
    L.new(mul.outputs[0], mulg.inputs[0])
    L.new(grad.outputs['Result'], mulg.inputs[1])
    mul2 = N.new('ShaderNodeMath')
    mul2.operation = 'MULTIPLY'
    mul2.inputs[1].default_value = power
    L.new(mulg.outputs[0], mul2.inputs[0])
    L.new(mul2.outputs[0], b.inputs['Emission Strength'])
    cr = N.new('ShaderNodeValToRGB')           # 형광등(흰색) ~ 전구(주황) 섞어서
    e = cr.color_ramp.elements
    e[0].position, e[0].color = 0.25, lin('#ffcf8f')
    e[1].position, e[1].color = 0.75, lin('#fff6e8')
    L.new(sep.outputs[1], cr.inputs['Fac'])
    L.new(cr.outputs['Color'], b.inputs['Emission Color'])
    b.inputs['Base Color'].default_value = lin('#0b1115')
    b.inputs['Roughness'].default_value = 0.03
    b.inputs['Specular IOR Level'].default_value = 1.0
    return m


def leaf_card_mat(name, c1, c2, trans=0.35):
    """잎 카드: UV 위에 잎 무더기 모양 알파 + 역광 투과."""
    m, nt, b = new_mat(name)
    N, L = nt.nodes, nt.links
    out = next(n for n in N if n.type == 'OUTPUT_MATERIAL')
    tc = N.new('ShaderNodeTexCoord')
    vo = N.new('ShaderNodeTexVoronoi')
    vo.inputs['Scale'].default_value = 3.2
    vo.inputs['Randomness'].default_value = 0.9
    L.new(tc.outputs['UV'], vo.inputs['Vector'])
    sub = N.new('ShaderNodeVectorMath')
    sub.operation = 'SUBTRACT'
    sub.inputs[1].default_value = (0.5, 0.5, 0.0)
    L.new(tc.outputs['UV'], sub.inputs[0])
    ln = N.new('ShaderNodeVectorMath')
    ln.operation = 'LENGTH'
    L.new(sub.outputs[0], ln.inputs[0])
    a1 = N.new('ShaderNodeMath')
    a1.operation = 'LESS_THAN'
    a1.inputs[1].default_value = 0.36
    L.new(vo.outputs['Distance'], a1.inputs[0])
    a2 = N.new('ShaderNodeMath')
    a2.operation = 'LESS_THAN'
    a2.inputs[1].default_value = 0.5
    L.new(ln.outputs['Value'], a2.inputs[0])
    am = N.new('ShaderNodeMath')
    am.operation = 'MULTIPLY'
    L.new(a1.outputs[0], am.inputs[0])
    L.new(a2.outputs[0], am.inputs[1])
    # 색: 위치 노이즈 + 잎 무더기마다 밝기 차이
    g = N.new('ShaderNodeNewGeometry')
    nz = N.new('ShaderNodeTexNoise')
    nz.inputs['Scale'].default_value = 0.6
    L.new(g.outputs['Position'], nz.inputs['Vector'])
    sepc = N.new('ShaderNodeSeparateColor')
    L.new(vo.outputs['Color'], sepc.inputs[0])
    mx = N.new('ShaderNodeMath')
    mx.operation = 'MULTIPLY_ADD'
    mx.inputs[1].default_value = 0.35
    L.new(sepc.outputs[0], mx.inputs[0])
    L.new(nz.outputs['Fac'], mx.inputs[2])
    ramp = N.new('ShaderNodeValToRGB')
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.35, lin(c1)
    e[1].position, e[1].color = 0.85, lin(c2)
    L.new(mx.outputs[0], ramp.inputs['Fac'])
    L.new(ramp.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 0.6
    b.inputs['Specular IOR Level'].default_value = 0.4
    tr = N.new('ShaderNodeBsdfTranslucent')
    L.new(ramp.outputs['Color'], tr.inputs['Color'])
    ms = N.new('ShaderNodeMixShader')
    ms.inputs[0].default_value = trans
    L.new(b.outputs[0], ms.inputs[1])
    L.new(tr.outputs[0], ms.inputs[2])
    tp = N.new('ShaderNodeBsdfTransparent')
    mf = N.new('ShaderNodeMixShader')
    L.new(am.outputs[0], mf.inputs[0])
    L.new(tp.outputs[0], mf.inputs[1])
    L.new(ms.outputs[0], mf.inputs[2])
    L.new(mf.outputs[0], out.inputs['Surface'])
    return m


def turf_mat():
    """인조잔디: 잔디 깎은 줄무늬 + 결."""
    m, nt, b = new_mat('turf_cine')
    N, L = nt.nodes, nt.links
    g = N.new('ShaderNodeNewGeometry')
    sep = N.new('ShaderNodeSeparateXYZ')
    L.new(g.outputs['Position'], sep.inputs[0])
    pp = N.new('ShaderNodeMath')
    pp.operation = 'PINGPONG'
    pp.inputs[1].default_value = 3.5
    L.new(sep.outputs[0], pp.inputs[0])
    gt = N.new('ShaderNodeMath')
    gt.operation = 'GREATER_THAN'
    gt.inputs[1].default_value = 1.75
    L.new(pp.outputs[0], gt.inputs[0])
    nz = N.new('ShaderNodeTexNoise')
    nz.inputs['Scale'].default_value = 0.12
    nz.inputs['Detail'].default_value = 6
    L.new(g.outputs['Position'], nz.inputs['Vector'])
    ad = N.new('ShaderNodeMath')
    ad.operation = 'MULTIPLY_ADD'
    ad.inputs[1].default_value = 0.22
    L.new(gt.outputs[0], ad.inputs[0])
    L.new(nz.outputs['Fac'], ad.inputs[2])
    ramp = N.new('ShaderNodeValToRGB')
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.35, lin('#2f6527')
    e[1].position, e[1].color = 0.85, lin('#4f8a3a')
    L.new(ad.outputs[0], ramp.inputs['Fac'])
    L.new(ramp.outputs['Color'], b.inputs['Base Color'])
    fz = N.new('ShaderNodeTexNoise')
    fz.inputs['Scale'].default_value = 90.0
    L.new(g.outputs['Position'], fz.inputs['Vector'])
    bp = N.new('ShaderNodeBump')
    bp.inputs['Strength'].default_value = 0.5
    L.new(fz.outputs['Fac'], bp.inputs['Height'])
    L.new(bp.outputs['Normal'], b.inputs['Normal'])
    b.inputs['Roughness'].default_value = 0.85
    b.inputs['Specular IOR Level'].default_value = 0.35
    return m


if CINE:
    for k in ('brick', 'brick2', 'orange', 'white', 'white2', 'yellow', 'gray', 'beige', 'peach', 'roof', 'apt',
              'yellowtrim', 'red', 'navy', 'blue', 'sill', 'frame', 'granite', 'ground'):
        add_grime(M[k], strength=0.3 if k in ('white', 'white2', 'beige', 'roof', 'apt', 'ground') else 0.2)
    for k in ('ground', 'asphalt'):
        _nt = M[k].node_tree
        _b = next(n for n in _nt.nodes if n.type == 'BSDF_PRINCIPLED')
        _g = _nt.nodes.new('ShaderNodeNewGeometry')
        _z = _nt.nodes.new('ShaderNodeTexNoise')
        _z.inputs['Scale'].default_value = 0.18
        _z.inputs['Detail'].default_value = 3
        _nt.links.new(_g.outputs['Position'], _z.inputs['Vector'])
        _r = _nt.nodes.new('ShaderNodeMapRange')
        _r.inputs['From Min'].default_value = 0.42
        _r.inputs['From Max'].default_value = 0.58
        _r.inputs['To Min'].default_value = 0.08
        _r.inputs['To Max'].default_value = 0.85
        _nt.links.new(_z.outputs['Fac'], _r.inputs['Value'])
        _nt.links.new(_r.outputs['Result'], _b.inputs['Roughness'])
    for k in ('brick', 'brick2', 'orange'):
        add_brick_relief(M[k], 0.45 if k != 'orange' else 0.25)
    M['glass'] = lit_glass_mat(LIT_F, LIT_P)
    M['turf'] = turf_mat()
    M['leaf1'] = leaf_card_mat('leaf_card_round', '#1f3f17', '#5c8a32')
    M['leaf2'] = leaf_card_mat('leaf_card_pine', '#15301a', '#2f5a2a', trans=0.25)
    M['leaf3'] = leaf_card_mat('leaf_card_red', '#6a2c1e', '#b8603a')
    M['leafcore'] = pmat('leaf_core', '#16280f', rough=0.95, spec=0.2)
    # 나무껍질: 세로로 긴 노이즈 + 요철
    m, nt, b = new_mat('bark')
    N_, L_ = nt.nodes, nt.links
    g = N_.new('ShaderNodeNewGeometry')
    sc_ = N_.new('ShaderNodeVectorMath')
    sc_.operation = 'MULTIPLY'
    sc_.inputs[1].default_value = (9.0, 9.0, 1.2)
    L_.new(g.outputs['Position'], sc_.inputs[0])
    nz = N_.new('ShaderNodeTexNoise')
    nz.inputs['Scale'].default_value = 1.0
    nz.inputs['Detail'].default_value = 8
    nz.inputs['Roughness'].default_value = 0.65
    L_.new(sc_.outputs[0], nz.inputs['Vector'])
    ramp = N_.new('ShaderNodeValToRGB')
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.3, lin('#241a12')
    e[1].position, e[1].color = 0.7, lin('#6b5a48')
    L_.new(nz.outputs['Fac'], ramp.inputs['Fac'])
    L_.new(ramp.outputs['Color'], b.inputs['Base Color'])
    bp = N_.new('ShaderNodeBump')
    bp.inputs['Strength'].default_value = 0.9
    L_.new(nz.outputs['Fac'], bp.inputs['Height'])
    L_.new(bp.outputs['Normal'], b.inputs['Normal'])
    b.inputs['Roughness'].default_value = 0.9
    M['trunk'] = m


# ---------------------------------------------------------------- 메쉬 빌더
class Builder:
    """재질별로 상자·원통을 모아 오브젝트 하나로 만든다 (오브젝트 수를 줄여 빠르게)."""

    def __init__(self):
        self.bms = {}

    def bm(self, mat):
        if mat.name not in self.bms:
            self.bms[mat.name] = (mat, bmesh.new())
        return self.bms[mat.name][1]

    def box(self, mat, c, d, n, su, sv, sz, up=Vector((0, 0, 1))):
        bm = self.bm(mat)
        u, v, w = d * (su / 2), n * (sv / 2), up * (sz / 2)
        vs = [bm.verts.new(c + a * u + b_ * v + e * w) for a in (-1, 1) for b_ in (-1, 1) for e in (-1, 1)]
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            bm.faces.new([vs[i] for i in f])

    def abox(self, mat, x0, y0, z0, x1, y1, z1):
        self.box(mat, Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)),
                 Vector((1, 0, 0)), Vector((0, 1, 0)), x1 - x0, y1 - y0, z1 - z0)

    def cyl(self, mat, cx, cy, r, z0, z1, seg=96, r2=None):
        bmesh.ops.create_cone(self.bm(mat), cap_ends=True, cap_tris=False, segments=seg,
                              radius1=r, radius2=r if r2 is None else r2, depth=z1 - z0,
                              matrix=Matrix.Translation((cx, cy, (z0 + z1) / 2)))

    def disc(self, mat, c, nrm, r, t, seg=48):
        rot = nrm.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        bmesh.ops.create_cone(self.bm(mat), cap_ends=True, cap_tris=False, segments=seg, radius1=r, radius2=r,
                              depth=t, matrix=Matrix.Translation(c) @ rot)

    def ring(self, mat, cx, cy, ri, ro, z0, z1, seg=96):
        bm = self.bm(mat)
        layers = []
        for r, z in ((ri, z0), (ro, z0), (ro, z1), (ri, z1)):
            layers.append([bm.verts.new((cx + r * math.cos(2 * math.pi * i / seg),
                                         cy + r * math.sin(2 * math.pi * i / seg), z)) for i in range(seg)])
        for k in range(4):
            A, B = layers[k], layers[(k + 1) % 4]
            for i in range(seg):
                j = (i + 1) % seg
                bm.faces.new((A[i], A[j], B[j], B[i]))

    def blob(self, mat, c, r, sx=1, sy=1, sz=1, jitter=0.18, subd=3):
        bm = self.bm(mat)
        ret = bmesh.ops.create_icosphere(bm, subdivisions=subd, radius=r)
        for v in ret['verts']:
            v.co *= 1 + 0.12 * math.sin(v.co.x * 3.1 + v.co.y * 2.3) * math.cos(v.co.z * 2.7)
        for v in ret['verts']:
            k = 1 + rng.uniform(-jitter, jitter)
            v.co = Vector((c[0] + v.co.x * sx * k, c[1] + v.co.y * sy * k, c[2] + v.co.z * sz * k))

    def finish(self, prefix):
        obs = []
        for name, (mat, bm) in self.bms.items():
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            me = bpy.data.meshes.new(f'{prefix}_{name}')
            bm.to_mesh(me)
            bm.free()
            smooth = name.startswith('leaf') or name in ('hedge', 'bark')
            for p in me.polygons:
                p.use_smooth = smooth
            ob = bpy.data.objects.new(me.name, me)
            ob.data.materials.append(mat)
            COL.objects.link(ob)
            obs.append(ob)
        self.bms = {}
        return obs


B = Builder()


class Wall:
    """평면도 위 선분 p0→p1. u=벽을 따라, v=바깥(오른쪽) 방향, z=높이."""

    def __init__(self, p0, p1):
        self.p0 = Vector((p0[0], p0[1], 0))
        dv = Vector((p1[0], p1[1], 0)) - self.p0
        self.L = dv.length
        self.d = dv.normalized()
        self.n = Vector((self.d.y, -self.d.x, 0))

    def at(self, u, v, z):
        return self.p0 + self.d * u + self.n * v + Vector((0, 0, z))

    def box(self, mat, u0, u1, v0, v1, z0, z1):
        B.box(mat, self.at((u0 + u1) / 2, (v0 + v1) / 2, (z0 + z1) / 2), self.d, self.n, u1 - u0, v1 - v0, z1 - z0)

    def slab(self, mat, u0, u1, z0, z1, front=F, back=-0.35):
        self.box(mat, u0, u1, back, front, z0, z1)

    def window(self, uc, z0, ww, wh, v=F, mull=2, frame=None, sill='sill', lintel=None, rail=False,
               transom=True, plate=False):
        frame = M['frame'] if frame is None else frame
        x0, x1 = uc - ww / 2, uc + ww / 2
        self.box(M['glass'], x0, x1, v - 0.06, v + 0.015, z0, z0 + wh)
        t, d0, d1 = 0.07, v + 0.015, v + 0.11
        self.box(frame, x0 - t, x1 + t, d0, d1, z0 - t, z0)
        self.box(frame, x0 - t, x1 + t, d0, d1, z0 + wh, z0 + wh + t)
        self.box(frame, x0 - t, x0, d0, d1, z0, z0 + wh)
        self.box(frame, x1, x1 + t, d0, d1, z0, z0 + wh)
        for i in range(1, mull):
            x = x0 + ww * i / mull
            self.box(frame, x - 0.035, x + 0.035, d0, d1 - 0.02, z0, z0 + wh)
        if transom:
            zt = z0 + wh * 0.7
            self.box(frame, x0, x1, d0, d1 - 0.02, zt - 0.03, zt + 0.03)
        if sill:
            self.box(M[sill], x0 - 0.15, x1 + 0.15, v, v + 0.22, z0 - 0.17, z0 - 0.07)
        if lintel:
            self.box(M[lintel], x0 - 0.22, x1 + 0.22, v, v + 0.12, z0 + wh + 0.07, z0 + wh + 0.32)
        if rail:
            for zz in (z0 + 0.3, z0 + 0.62):
                self.box(M['frame'], x0, x1, v + 0.13, v + 0.18, zz - 0.025, zz + 0.025)
        if plate:
            self.box(M['blue'], x0 + 0.1, x0 + 0.55, v + 0.1, v + 0.14, z0 + wh + 0.4, z0 + wh + 0.7)

    def cornice(self, u0, u1, z, mat='white', depth=0.35, hgt=0.55):
        self.box(M[mat], u0, u1, -0.3, F + depth, z, z + hgt)


def floors(fh=None, n=NF):
    fh = FH if fh is None else fh
    return [i * fh for i in range(n)]


# ---------------------------------------------------------------- 지형
B.abox(M['ground'], -300, -300, -0.05, 300, 300, 0.0)
# 운동장 (OSM pitch)
_pitch = plan['pitch'][:-1]
px0, px1 = min(p[0] for p in _pitch), max(p[0] for p in _pitch)
py0, py1 = min(p[1] for p in _pitch), max(p[1] for p in _pitch)
B.abox(M['turf'], px0, py0, 0.0, px1, py1, 0.03)
# 화단 (건물과 운동장 사이)
B.abox(M['grass'], -4.6, 1.6, 0.0, 44, 8.6, 0.12)
B.abox(M['grass'], -12.8, -44, 0.0, -6.1, 1.6, 0.12)
B.abox(M['grass'], -90, -75, 0.0, -6.1, -44, 0.1)
B.abox(M['grass'], -90, -44, 0.0, -44, 60, 0.1)
B.abox(M['ground'], 8.0, 1.6, 0.0, 17.0, 9.9, 0.14)      # 현관 앞 길
# 바깥 도로
B.abox(M['asphalt'], 70, -120, 0.0, 82, 120, 0.02)
B.abox(M['asphalt'], -120, -70, 0.0, 120, -64, 0.02)


# ---------------------------------------------------------------- 건물 코어 (OSM 윤곽 돌출)
def core():
    pts = []
    for p in plan['bldg']:
        if -13.0 < p[0] < -9.0 and -14.0 < p[1] < 3.0:
            continue                       # OSM 볼록부 제거 (원통은 사진 위치로 따로 만든다)
        if not pts or (abs(p[0] - pts[-1][0]) + abs(p[1] - pts[-1][1])) > 0.05:
            pts.append(p)
    if abs(pts[0][0] - pts[-1][0]) + abs(pts[0][1] - pts[-1][1]) < 0.05:
        pts.pop()
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, 0)) for x, y in pts]
    f = bm.faces.new(vs)
    bmesh.ops.recalc_face_normals(bm, faces=[f])
    if f.normal.z > 0:
        f.normal_flip()
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    top = [e for e in ext['geom'] if isinstance(e, bmesh.types.BMFace)]
    bmesh.ops.translate(bm, vec=(0, 0, H), verts=[e for e in ext['geom'] if isinstance(e, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for fc in bm.faces:
        fc.material_index = 1 if (fc in top) else 0
    me = bpy.data.meshes.new('core')
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new('core', me)
    me.materials.append(M['white'])
    me.materials.append(M['roof'])
    COL.objects.link(ob)


core()

# ---------------------------------------------------------------- 북쪽 동 앞면 (C 계단탑, B 본관)
wB = Wall((-4.1, 10.0), (37.0, 10.5))
LB = wB.L
# C: 노란 계단탑
UC = 6.5
wB.box(M['yellow'], 0.0, UC, -0.35, 0.6, 0, HN + 1.2)
wB.box(M['gray'], -0.15, UC + 0.15, -2.5, 0.75, HN + 1.2, HN + 2.4)
wB.box(M['metal'], 0.2, UC - 0.2, 0.55, 0.62, HN - 0.8, HN + 1.2)
for uu in (2.9, 3.6):
    wB.box(M['pink'], uu - 0.18, uu + 0.18, 0.62, 0.85, HN - 1.0, HN + 2.8)
for z in (4 * FHN + 0.6, 4 * FHN + 1.7, 4 * FHN + 2.8):
    for uu in (2.4, 4.1):
        wB.window(uu, z, 0.6, 0.6, v=0.6, mull=1, sill=None, transom=False)
wB.window(3.25, 3 * FHN + 0.6, 3.2, 2.8, v=0.6, mull=3)
for uu in (2.25, 3.25, 4.25):
    wB.window(uu, 2 * FHN + 0.7, 0.45, 2.6, v=0.6, mull=1, transom=False, sill=None)
wB.window(3.25, FHN + 0.7, 3.2, 2.5, v=0.6, mull=3)
wB.box(M['blue'], 0.3, UC - 0.3, 0.6, 0.66, FHN + 0.2, FHN + 0.5)
wB.window(3.25, 0.1, 3.6, 2.6, v=0.6, mull=4, sill=None)
wB.box(M['blue'], -0.05, UC + 0.05, 0.6, 0.85, 2.9, 3.75)     # 1층 파란 띠

# B1: 1~2층 흰 패널, 3층부터 벽돌
U_B1, U_B2 = UC, 20.0
wB.slab(M['white2'], U_B1, U_B2, 0, 2 * FHN)
wB.slab(M['brick'], U_B1, U_B2, 2 * FHN, HN)
for z0 in floors(FHN):
    zz = z0 + 0.9
    lint = 'yellowtrim' if z0 >= 2 * FHN else None
    wB.window(7.6, zz, 1.1, 1.9, mull=1, lintel=lint)
    for uu in (11.4, 14.6, 17.8):
        if z0 == 0 and uu > 10.5:
            continue                                           # 현관
        wB.window(uu, zz, 2.6, 1.9, mull=3, lintel=lint, rail=z0 > 0, plate=z0 > 0)
wB.box(M['yellowtrim'], U_B1, U_B2, F, F + 0.12, 2 * FHN - 0.15, 2 * FHN + 0.1)
# 시계
B.disc(M['red'], wB.at(9.4, F + 0.05, 15.3), wB.n, 0.85, 0.1)
B.disc(M['clockface'], wB.at(9.4, F + 0.11, 15.3), wB.n, 0.72, 0.05)
wB.box(M['black'], 9.37, 9.43, F + 0.15, F + 0.18, 15.3, 15.9)
wB.box(M['black'], 9.4, 9.9, F + 0.15, F + 0.18, 15.27, 15.33)
# 옥상 계단실 (분홍 파이프)
wB.box(M['gray'], 10.0, 19.0, -6.0, -1.5, HN + 0.4, HN + 3.6)
wB.box(M['white'], 9.8, 19.2, -6.2, -1.3, HN + 3.6, HN + 3.9)
for uu in (12.5, 13.2):
    wB.box(M['pink'], uu - 0.2, uu + 0.2, -1.5, -1.2, HN + 1.0, HN + 4.4)
# 현관 유리문
wB.box(M['glass'], 11.6, 19.6, F - 0.05, F + 0.02, 0.1, 2.9)
for uu in (11.6, 13.6, 15.6, 17.6, 19.6):
    wB.box(M['darkframe'], uu - 0.05, uu + 0.05, F, F + 0.08, 0.1, 2.9)

# B2: 벽돌, 0.55m 앞으로
FB2 = 0.6
wB.box(M['brick2'], U_B2, LB, -0.35, FB2, 0, HN)
wB.box(M['granite'], U_B2, LB, -0.35, FB2 + 0.03, 0, 0.6)
for z0 in floors(FHN):
    zz = z0 + 0.9
    for k, uu in enumerate([22.0 + 3.9 * i for i in range(5)]):
        wB.window(uu, zz, 2.6, 1.9, v=FB2, mull=3, sill='yellowtrim', lintel='yellowtrim',
                  rail=z0 > 0, plate=(z0 > 0 and k % 2 == 0))
for zc in (2 * FHN - 0.12, HN - 0.3):
    wB.box(M['yellowtrim'], U_B2, LB, FB2, FB2 + 0.1, zc - 0.12, zc + 0.12)
# 옥상 회색 경사 띠 + 파란 기둥
def roof_band(w, u0, u1, v_front, z0=HN + 0.4, z1=HN + 3.1, setback=0.7):
    bm = B.bm(M['metal'])
    a = [w.at(u0, v_front, z0), w.at(u1, v_front, z0), w.at(u1, v_front - setback, z1), w.at(u0, v_front - setback, z1)]
    vs = [bm.verts.new(p) for p in a]
    bm.faces.new(vs)
    back = [bm.verts.new(w.at(u, v_front - setback - 6, z)) for u, z in ((u1, z1), (u0, z1))]
    bm.faces.new((vs[3], vs[2], back[0], back[1]))
    for uu in [u0 + 0.3] + list(frange(u0 + 6.0, u1 - 2, 6.2)) + [u1 - 0.3]:
        w.box(M['navy'], uu - 0.24, uu + 0.24, v_front - setback, v_front + 0.2, z0 - 0.5, z1 + 0.1)


def frange(a, b, s):
    while a <= b:
        yield a
        a += s


wB.box(M['white'], U_B1, U_B2, -0.3, F + 0.35, HN, HN + 0.4)
wB.box(M['white'], U_B2, LB, -0.3, FB2 + 0.3, HN, HN + 0.4)
roof_band(wB, U_B1, LB, 0.15)

# B 동쪽 옆면 (환기 벽돌 줄)
wBe = Wall((37.0, 10.5), (36.9, 15.1))
wBe.box(M['brick2'], -FB2, wBe.L, -0.35, F, 0, HN)
wBe.box(M['white'], -FB2, wBe.L, -0.3, F + 0.3, HN, HN + 0.4)
for uu in (1.0, 2.6):
    for z in frange(1.2, HN - 1.0, 0.75):
        wBe.box(M['dark'], uu - 0.04, uu + 0.04, F, F + 0.02, z, z + 0.45)
roof_band(wBe, -FB2, wBe.L, 0.15)

# ---------------------------------------------------------------- A: 동쪽 끝 흰 타워
wAf = Wall((36.9, 15.1), (42.0, 15.1))
PA = 1.5                                          # 발코니가 앞으로 나온 깊이
wAf.box(M['white'], 0, 0.45, -0.3, PA, 0, HN)
wAf.box(M['white'], wAf.L - 0.45, wAf.L, -0.3, PA, 0, HN)
wAf.box(M['beige'], 0.45, wAf.L - 0.45, -0.3, PA, 0, 3.0)
wAf.window(2.55, 0.9, 1.6, 1.6, v=PA, mull=2)
for z0 in (FHN, 2 * FHN, 3 * FHN):
    wAf.box(M['beige'], 0.45, wAf.L - 0.45, -0.3, PA, z0 - 0.7, z0)          # 슬래브
    wAf.box(M['dark'], 0.45, wAf.L - 0.45, -0.3, F, z0, z0 + FHN - 0.7)       # 깊은 발코니 안쪽
    wAf.window(2.55, z0 + 0.25, 3.6, 2.4, v=F + 0.02, mull=3, sill=None)
    wAf.box(M['rail_stripe'], 0.45, wAf.L - 0.45, PA - 0.12, PA, z0, z0 + 1.1)
wAf.box(M['beige'], 0.45, wAf.L - 0.45, -0.3, PA, 4 * FHN - 0.7, 4 * FHN)
wAf.box(M['glass'], 0.45, wAf.L - 0.45, -0.3, F + 0.4, 4 * FHN, HN)
for uu in (0.6, 2.55, 4.5):
    wAf.box(M['red'], uu - 0.13, uu + 0.13, F + 0.4, F + 0.6, 4 * FHN, HN)
# 지붕 (크게 내민 처마)
B.abox(M['peach'], 35.6, 12.0, HN + 0.05, 44.0, 29.6, HN + 0.3)
B.abox(M['gray'], 35.6, 12.0, HN + 0.3, 44.0, 29.6, HN + 0.9)

wAe = Wall((42.0, 15.1), (41.9, 29.0))
wAe.slab(M['white'], -PA, wAe.L, 0, HN)
for z0 in (FHN, 2 * FHN):
    for uu in (0.4, 1.2, 2.0):
        c = wAe.at(uu, F + 0.02, z0 + 1.7)
        B.box(M['glass'], c, wAe.d, wAe.n, 0.55, 0.05, 0.7)
        B.box(M['frame'], wAe.at(uu, F, z0 + 1.7), wAe.d, wAe.n, 0.7, 0.04, 0.85)
for z0 in (FHN, 2 * FHN, 3 * FHN):
    wAe.window(4.6, z0 + 0.6, 0.75, 1.9, mull=1, transom=False)
wAe.window(9.5, 0.9, 2.2, 1.6, mull=2)
wAe.box(M['glass'], -PA, 3.2, -0.3, F + 0.04, 4 * FHN, HN)
wAe.box(M['red'], 3.1, 3.35, F, F + 0.2, 4 * FHN, HN)
for uu in frange(5.4, 9.0, 0.45):
    wAe.box(M['white2'], uu - 0.05, uu + 0.05, F, F + 0.06, 13.2, 14.6)

# ---------------------------------------------------------------- D: 모서리 벽돌동 (남향)
wD = Wall((-13.8, 14.7), (-4.2, 14.8))
wD.slab(M['brick'], 0, wD.L, 3.0, H)
wD.slab(M['glass'], 0, wD.L, 0, 2.9, front=F - 0.4)
for uu in (0.0, 3.2, 6.4, 9.6):
    wD.box(M['white'], max(0, uu - 0.25), min(wD.L, uu + 0.25), -0.3, F + 0.1, 0, 2.9)
wD.box(M['navy'], -0.2, wD.L, -0.3, F + 0.25, 2.9, 3.8)
wD.slab(M['white2'], 0, wD.L, FH, FH + 2.9, front=F + 0.05)
for z0 in floors()[1:]:
    for uu in (1.6, 4.8, 8.0):
        wD.window(uu, z0 + 0.95, 2.2, 1.8, v=F + (0.05 if z0 == FH else 0), mull=2)
for uu in (0.0, 3.2, 6.4, 9.6):
    wD.box(M['white'], max(0, uu - 0.22), min(wD.L, uu + 0.22), -0.3, F + 0.18, 4 * FH, H)
wD.cornice(0, wD.L, H)
wD.box(M['white'], 0, wD.L, -0.2, F + 0.3, H + 1.4, H + 1.7)
for uu in (0.2, 3.2, 6.4, 9.4):
    wD.box(M['white'], uu - 0.12, uu + 0.12, -0.2, F + 0.3, H + 0.5, H + 1.4)

# ---------------------------------------------------------------- 서쪽 동 (운동장을 보는 동향 벽)
# 사진 기준 배치 (남→북, u = y + 41):
#   노란 모서리 | I 벽돌 | H 흰 기둥 | 노란 원통 | W1 흰 벽 | E 주황 타워 | W2 흰 벽 | 벽돌 | 모서리
wW = Wall((-13.3, -41.0), (-13.8, 14.7))
LW = wW.L
U_Y1, U_I1, U_H1 = 1.5, 6.0, 9.5            # 노란 모서리 끝, I 끝, H 끝
CYL_U, CR, BULGE = 16.2, 7.6, 4.0           # 원통 중심(u), 반지름, 벽 밖으로 나온 정도
U_W1a, U_E0, U_E1, U_W2b = 22.9, 26.0, 34.5, 42.0
# 바탕 벽 (원통 뒤 포함)
wW.slab(M['white'], U_H1, U_W2b, 0, H)
wW.slab(M['brick'], U_W2b, LW, FH, H)
wW.slab(M['white2'], U_W2b, LW, 0, FH)
# 노란 모서리 계단실
wW.box(M['yellow'], -0.4, U_Y1, -0.35, 0.45, 0, 19.6)
for z0 in floors():
    wW.window(0.6, z0 + 0.8, 0.45, 2.2, v=0.45, mull=1, transom=False, sill=None)
wW.box(M['gray'], -0.5, U_Y1 + 0.1, -0.4, 0.55, 19.6, 20.0)
# I: 벽돌
wW.slab(M['brick'], U_Y1, U_I1, FH, H)
wW.slab(M['white2'], U_Y1, U_I1, 0, FH)
for z0 in floors():
    for uu in (2.6, 4.7):
        wW.window(uu, z0 + 0.9, 1.5, 1.9, mull=2, lintel='yellowtrim' if z0 >= FH else None, rail=z0 > 0)
wW.cornice(U_Y1, U_I1, H)
# H: 흰 기둥동 (앞으로 0.6)
wW.box(M['white'], U_I1, U_H1, -0.35, 0.65, 0, 20.4)
for z0 in floors():
    wW.window((U_I1 + U_H1) / 2, z0 + 0.9, 1.4, 1.9, v=0.65, mull=2)
wW.box(M['gray'], U_I1 + 0.3, U_H1 - 0.3, -3.0, 0.4, 20.4, 21.6)
wW.box(M['red'], U_I1 + 0.8, U_I1 + 1.4, 0.4, 0.5, 20.4, 21.4)
# W1 / W2 흰 벽 창문
for z0 in floors():
    wW.window(23.8, z0 + 0.9, 0.8, 1.9, mull=1, transom=False)
    wW.window(25.0, z0 + 0.9, 1.2, 1.9, mull=1)
    for uu in (36.4, 38.6, 40.8):
        wW.window(uu, z0 + 0.9, 1.6, 1.9, mull=2)
# 원통 뒤·사이 흰 벽 창문 (주황 구멍 너머로 보임)
    wW.window((U_E0 + U_E1) / 2, z0 + 0.9, 2.6, 1.9, mull=3)
# 북쪽 벽돌 구간 (2층 흰 띠, 5층 흰 기둥)
for z0 in floors()[1:]:
    for uu in (43.8, 46.6, 49.4, 52.2, 54.6):
        wW.window(uu, z0 + 0.95, 1.9, 1.8, mull=2, rail=True)
for uu in (U_W2b, 45.2, 48.0, 50.8, 53.4, LW):
    wW.box(M['white'], max(U_W2b, uu - 0.2), min(LW, uu + 0.2), -0.3, F + 0.18, 4 * FH, H)
wW.slab(M['glass'], U_W2b, LW, 0.2, 2.9, front=F + 0.02)
wW.box(M['navy'], U_W2b, LW + 0.3, -0.3, F + 0.25, 2.9, 3.8)
wW.cornice(U_H1, LW, H)
wW.box(M['white'], U_W2b, LW, -0.2, F + 0.3, H + 1.4, H + 1.7)
for uu in (U_W2b + 0.2, 47.0, 51.0, LW - 0.2):
    wW.box(M['white'], uu - 0.12, uu + 0.12, -0.2, F + 0.3, H + 0.5, H + 1.4)

# 주황 스크린 벽 (동그란 구멍 2개) : 구멍 있는 2D 커브를 두께로 뽑는다
EW, EH, ER = U_E1 - U_E0, H + 2.0, 2.5
cu = bpy.data.curves.new('orange_screen', 'CURVE')
cu.dimensions = '2D'
cu.fill_mode = 'BOTH'
cu.extrude = 0.175
cu.resolution_u = 1
def _poly(points):
    sp = cu.splines.new('POLY')
    sp.points.add(len(points) - 1)
    for i, (x, y) in enumerate(points):
        sp.points[i].co = (x, y, 0, 1)
    sp.use_cyclic_u = True
_poly([(-EW / 2, 0), (EW / 2, 0), (EW / 2, EH), (0, EH + 3.0), (-EW / 2, EH)])
for zc in (5.6, 13.6):
    _poly([(ER * math.cos(-2 * math.pi * i / 64), zc + ER * math.sin(-2 * math.pi * i / 64)) for i in range(64)])
oE = bpy.data.objects.new('orange_tower', cu)
oE.matrix_world = Matrix.Translation(wW.at((U_E0 + U_E1) / 2, 0.75, 0)) @ Matrix((
    (wW.d.x, 0, wW.n.x, 0), (wW.d.y, 0, wW.n.y, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
oE.data.materials.append(M['orange'])
COL.objects.link(oE)
wW.box(M['orange'], U_E0, U_E0 + 0.2, F, 0.6, 0, EH)
wW.box(M['orange'], U_E1 - 0.2, U_E1, F, 0.6, 0, EH)
_p = wW.at((U_E0 + U_E1) / 2, 0.95, EH + 1.6)
B.box(M['white'], _p, wW.d, wW.n, 0.14, 0.08, 1.4)
B.box(M['white'], _p + Vector((0, 0, 0.3)), wW.d, wW.n, 0.8, 0.08, 0.12)
B.box(M['white'], _p + Vector((0, 0, -0.05)), wW.d, wW.n, 0.6, 0.08, 0.12)
# 파란 캐노피 (W2 1층)
wW.box(M['blue'], U_E1 + 0.4, U_E1 + 4.4, F, 2.8, 2.95, 3.12)
for uu in (U_E1 + 0.6, U_E1 + 4.2):
    wW.box(M['blue'], uu - 0.06, uu + 0.06, 2.6, 2.72, 0, 2.95)

# 노란 원통
_cc = wW.at(CYL_U, BULGE - CR, 0)
CX, CY = _cc.x, _cc.y
_rib = [(f + 0.8, f + 2.55) for f in floors()[1:]]           # 2~5층 띠창
_top = H + 2.2
_yb = [(0, _rib[0][0])] + [(_rib[i][1], _rib[i + 1][0]) for i in range(3)] + [(_rib[-1][1], _top)]
for z0, z1 in _yb:
    B.cyl(M['yellow'], CX, CY, CR, z0, z1)
for z0, z1 in _rib:
    B.cyl(M['glass'], CX, CY, CR - 0.22, z0, z1)
    B.cyl(M['frame'], CX, CY, CR - 0.17, z0 + 1.22, z0 + 1.28)
    for a in frange(-150, 150, 8.5):
        t = math.radians(a)
        nv = Vector((math.cos(t), math.sin(t), 0))
        B.box(M['frame'], Vector((CX, CY, (z0 + z1) / 2)) + nv * (CR - 0.17), Vector((-nv.y, nv.x, 0)), nv,
              0.08, 0.1, z1 - z0)
B.cyl(M['red'], CX, CY, 2.3, _top, _top + 1.2)
for k in range(10):
    t = 2 * math.pi * (k + 0.5) / 10
    nv = Vector((math.cos(t), math.sin(t), 0))
    B.box(M['red'], Vector((CX, CY, _top - 0.6)) + nv * (CR + 0.12), Vector((-nv.y, nv.x, 0)), nv, 0.45, 0.35, 5.0)
B.ring(M['yellowtrim'], CX, CY, CR - 1.4, CR + 1.9, _top + 1.9, _top + 2.4)
B.ring(M['beige'], CX, CY, CR - 1.4, CR + 1.8, _top + 1.8, _top + 1.9)

# J: 남쪽 블록의 남향 면 (파란 세로창)
for p0, p1 in (((-43.8, -43.5), (-18.3, -43.1)), ((-18.3, -41.1), (-13.3, -41.0))):
    wJ = Wall(p0, p1)
    wJ.slab(M['brick'], 0, wJ.L, 0, H)
    for uu in frange(2.0, wJ.L - 1.5, 3.6):
        wJ.box(M['blue'], uu - 0.95, uu + 0.95, F, F + 0.05, 0.6, H - 0.6)
        for z0 in floors():
            wJ.window(uu, z0 + 0.9, 1.5, 1.9, v=F + 0.05, mull=2, sill=None)
    wJ.cornice(0, wJ.L, H)
wJc = Wall((-18.3, -43.1), (-18.3, -41.1))
wJc.slab(M['brick'], 0, wJc.L, 0, H)
wJc.cornice(0, wJc.L, H)

# ---------------------------------------------------------------- 현관 캐노피 (노란 아치 + 초록 유리)
def canopy(w, u0, u1, depth=4.2, hgt=4.0):
    for uu in frange(u0, u1 + 0.01, (u1 - u0) / 2):
        # 아치: 짧은 상자 여러 개로 곡선
        n = 10
        for i in range(n):
            t0, t1 = i / n, (i + 1) / n
            p0 = (F + depth * (1 - math.cos(t0 * math.pi / 2)), hgt * 0.62 + hgt * 0.38 * math.sin(t0 * math.pi / 2))
            p1 = (F + depth * (1 - math.cos(t1 * math.pi / 2)), hgt * 0.62 + hgt * 0.38 * math.sin(t1 * math.pi / 2))
            c = w.at(uu, (p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2)
            seg = Vector((0, 0, 0)) + w.n * (p1[0] - p0[0]) + Vector((0, 0, p1[1] - p0[1]))
            L_ = seg.length
            upv = seg.normalized()
            B.box(M['yellowtrim'], c, w.d, upv.cross(w.d).normalized(), 0.3, 0.35, L_ + 0.05, up=upv)
        w.box(M['yellowtrim'], uu - 0.18, uu + 0.18, F + depth - 0.18, F + depth + 0.18, 0, hgt * 0.62)
        w.box(M['red'], uu - 0.19, uu + 0.19, F + depth - 0.19, F + depth + 0.19, 0, 0.9)
    w.box(M['greenglass'], u0 - 0.3, u1 + 0.3, F, F + depth + 0.5, hgt + 0.05, hgt + 0.18)
    w.box(M['yellowtrim'], u0 - 0.3, u1 + 0.3, F + depth + 0.3, F + depth + 0.5, hgt - 0.35, hgt + 0.2)


canopy(wB, 11.2, 21.4, depth=5.0, hgt=4.2)
# 현관 앞 계단 + 난간
wB.box(M['granite'], 10.2, 22.4, F, F + 6.0, 0, 0.3)
wB.box(M['granite'], 10.2, 22.4, F, F + 5.4, 0.3, 0.6)
for uu in (10.3, 22.3):
    wB.box(M['pink'], uu - 0.04, uu + 0.04, F + 4.4, F + 7.0, 0.95, 1.0)

# ---------------------------------------------------------------- 운동장 소품
# 펜스
def fence(p0, p1, h=1.25):
    w = Wall(p0, p1)
    for uu in frange(0, w.L, 2.5):
        w.box(M['fencepost'], uu - 0.04, uu + 0.04, -0.04, 0.04, 0, h)
    w.box(M['fencepost'], 0, w.L, -0.03, 0.03, h - 0.04, h)
    w.box(M['fencepost'], 0, w.L, -0.03, 0.03, 0.05, 0.09)
    w.box(M['fencemesh'], 0, w.L, -0.01, 0.01, 0.07, h - 0.02)


fence((px0 - 0.3, py1 + 0.4), (8.0, py1 + 0.4))       # 현관 길 앞은 출입구로 비움
fence((17.0, py1 + 0.4), (px1, py1 + 0.4))
fence((px0 - 0.3, py0), (px0 - 0.3, py1 + 0.4))
# 생울타리
for x0 in frange(-4.5, 42, 6.5):
    B.abox(M['hedge'], x0, py1 + 0.9, 0, x0 + 5.2, py1 + 1.8, 0.85)
for y0 in frange(-43, -1, 6.5):
    B.abox(M['hedge'], px0 - 1.5, y0, 0, px0 - 0.7, y0 + 5.2, 0.85)

# 축구 골대 (서쪽 끝)
GX, GY = px0 + 1.2, -35.4
for s in (-1, 1):
    B.cyl(M['blue'], GX, GY + s * 3.66, 0.07, 0, 2.44, seg=12)
    B.cyl(M['blue'], GX - 1.6, GY + s * 3.66, 0.05, 0, 1.6, seg=12)
B.box(M['blue'], Vector((GX, GY, 2.44)), Vector((0, 1, 0)), Vector((1, 0, 0)), 7.5, 0.13, 0.13)
B.abox(M['net'], GX - 1.6, GY - 3.66, 0, GX - 1.58, GY + 3.66, 1.6)
B.abox(M['net'], GX - 1.6, GY - 3.66, 1.6, GX, GY + 3.66, 1.62)


# 운동장 라인 (흰 선)
def pline(x0, y0, x1, y1, w=0.1):
    d = Vector((x1 - x0, y1 - y0, 0))
    B.box(M['line'], Vector(((x0 + x1) / 2, (y0 + y1) / 2, 0.036)), d.normalized(),
          Vector((-d.y, d.x, 0)).normalized(), d.length, w, 0.012)


_lx0, _lx1, _ly0, _ly1 = px0 + 1.6, px1 - 1.6, py0 + 1.6, py1 - 1.6
_cx, _cy = (_lx0 + _lx1) / 2, (_ly0 + _ly1) / 2
for a_, b_ in (((_lx0, _ly0), (_lx1, _ly0)), ((_lx0, _ly1), (_lx1, _ly1)), ((_lx0, _ly0), (_lx0, _ly1)),
               ((_lx1, _ly0), (_lx1, _ly1)), ((_cx, _ly0), (_cx, _ly1))):
    pline(*a_, *b_)
for i in range(48):
    a0, a1 = 2 * math.pi * i / 48, 2 * math.pi * (i + 1) / 48
    pline(_cx + 6 * math.cos(a0), _cy + 6 * math.sin(a0), _cx + 6 * math.cos(a1), _cy + 6 * math.sin(a1))
for xe, sg in ((_lx0, 1), (_lx1, -1)):                 # 페널티 박스
    pline(xe, _cy - 11, xe + sg * 9, _cy - 11)
    pline(xe, _cy + 11, xe + sg * 9, _cy + 11)
    pline(xe + sg * 9, _cy - 11, xe + sg * 9, _cy + 11)

# 축구공 (시네마틱 컷에서 앞쪽 소품)
BALL = (51.42, -39.41, 0.11)   # 'ball' 컷 카메라 바로 앞
if CINE:
    m, nt, b = new_mat('soccer_ball')
    N_, L_ = nt.nodes, nt.links
    g = N_.new('ShaderNodeNewGeometry')
    sub = N_.new('ShaderNodeVectorMath')
    sub.operation = 'SUBTRACT'
    sub.inputs[1].default_value = BALL
    L_.new(g.outputs['Position'], sub.inputs[0])
    nrm = N_.new('ShaderNodeVectorMath')
    nrm.operation = 'NORMALIZE'
    L_.new(sub.outputs[0], nrm.inputs[0])
    vo = N_.new('ShaderNodeTexVoronoi')
    vo.inputs['Scale'].default_value = 2.6
    vo.inputs['Randomness'].default_value = 0.25
    L_.new(nrm.outputs[0], vo.inputs['Vector'])
    sp = N_.new('ShaderNodeSeparateColor')
    L_.new(vo.outputs['Color'], sp.inputs[0])
    ramp = N_.new('ShaderNodeValToRGB')
    ramp.color_ramp.interpolation = 'CONSTANT'
    e = ramp.color_ramp.elements
    e[0].color = lin('#161616')
    e[1].position, e[1].color = 0.28, lin('#f1f0ea')
    L_.new(sp.outputs[0], ramp.inputs['Fac'])
    L_.new(ramp.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 0.45
    M['ball'] = m
    bmesh.ops.create_icosphere(B.bm(m), subdivisions=4, radius=0.11, matrix=Matrix.Translation(BALL))

# 가로등 (태양광 패널)
LAMP_PTS = []
def lamp(x, y, h=5.6, solar=True):
    B.cyl(M['pole'], x, y, 0.08, 0, h, seg=12)
    B.abox(M['pole'], x - 0.05, y - 0.6, h - 0.3, x + 0.05, y + 0.6, h - 0.22)
    for s in (-1, 1):
        B.abox(M['lamphead'], x - 0.18, y + s * 0.6 - 0.15, h - 0.5, x + 0.18, y + s * 0.6 + 0.15, h - 0.3)
        if CINE:
            LAMP_PTS.append((x, y + s * 0.6, h - 0.62))
    if solar:
        c = Vector((x, y, h + 0.5))
        upv = Vector((0, -0.5, 0.866))
        B.box(M['solar'], c, Vector((1, 0, 0)), upv.cross(Vector((1, 0, 0))), 1.5, 1.0, 0.05, up=upv)


for x, y in ((-6.5, 4.0), (3.5, 5.0), (19.0, 4.5), (33.0, 4.6), (44.5, 5.5), (-9.5, -12.0)):
    lamp(x, y)
# 깃대
for x in (-2.6, -1.6):
    B.cyl(M['frame'], x, 6.2, 0.06, 0, 9.5, seg=10)


# ---------------------------------------------------------------- 나무
def leaf_cards(mat, c, rx, ry, rz, size=0.75, dens=7.0):
    """타원체 표면 근처에 잎 카드(UV 사각형)를 흩뿌린다."""
    bm = B.bm(mat)
    uv = bm.loops.layers.uv.verify()
    area = 4 * math.pi * ((rx * ry) ** 1.6 + (rx * rz) ** 1.6 + (ry * rz) ** 1.6) ** (1 / 1.6) / 3 ** (1 / 1.6)
    for _ in range(int(area * dens)):
        while True:
            p = Vector((crng.uniform(-1, 1), crng.uniform(-1, 1), crng.uniform(-1, 1)))
            if 0.05 < p.length <= 1:
                break
        p = p.normalized() * (0.55 + 0.45 * crng.random() ** 0.5)
        pos = Vector((c[0] + p.x * rx, c[1] + p.y * ry, c[2] + p.z * rz))
        nrm = (p.normalized() * 0.6 + Vector((crng.uniform(-1, 1), crng.uniform(-1, 1), crng.uniform(-1, 1)))).normalized()
        a = nrm.orthogonal().normalized()
        b2 = nrm.cross(a)
        k = size * crng.uniform(0.7, 1.3) / 2
        vs = [bm.verts.new(pos + (a * x + b2 * y) * k) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        f = bm.faces.new(vs)
        for lp, (u_, v_) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            lp[uv].uv = (u_, v_)


def crown(mat, c, r, sx=1, sy=1, sz=1, jitter=0.18, size=0.75):
    if CINE:
        # 같은 개수의 난수를 쓰도록 속은 낮은 폴리 덩어리로 (나머지 배치가 낮 버전과 같아짐)
        B.blob(M['leafcore'], c, r * 0.62, sx=sx, sy=sy, sz=sz, jitter=jitter)
        leaf_cards(mat, c, r * sx, r * sy, r * sz, size=size)
    else:
        B.blob(mat, c, r, sx=sx, sy=sy, sz=sz, jitter=jitter)


def tree(x, y, h=6.0, kind='round', s=1.0):
    if kind == 'pine':
        B.cyl(M['trunk'], x, y, 0.18 * s, 0, h * 0.55, seg=8)
        for i in range(5):
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(0.3, 1.4) * s
            z = h * rng.uniform(0.5, 0.95)
            crown(M['leaf2'], (x + r * math.cos(a), y + r * math.sin(a), z), 1.3 * s,
                  sx=rng.uniform(1.0, 1.5), sy=rng.uniform(1.0, 1.5), sz=0.45, size=0.55)
    else:
        B.cyl(M['trunk'], x, y, 0.16 * s, 0, h * 0.5, seg=24 if CINE else 8, r2=0.11 * s if CINE else None)
        mat = M['leaf3'] if kind == 'red' else M['leaf1']
        crown(mat, (x, y, h * 0.68), h * 0.3, sz=0.9, jitter=0.12)
        for i in range(4):
            a = rng.uniform(0, 2 * math.pi)
            crown(mat, (x + 0.9 * s * math.cos(a), y + 0.9 * s * math.sin(a), h * rng.uniform(0.6, 0.85)),
                  h * 0.2, jitter=0.15)
        if CINE:   # 굵은 가지 몇 개
            for i in range(4):
                a = crng.uniform(0, 2 * math.pi)
                d_ = Vector((math.cos(a) * 0.6, math.sin(a) * 0.6, 1.0)).normalized()
                c0 = Vector((x, y, h * 0.42)) + d_ * h * 0.12
                B.box(M['trunk'], c0, d_.orthogonal().normalized(), d_.cross(d_.orthogonal()).normalized(),
                      0.12 * s, 0.12 * s, h * 0.26, up=d_)


for x, y, h, k in [
    (-7.8, 6.5, 5.0, 'round'), (-1.0, 4.0, 4.6, 'round'), (3.0, 6.8, 3.4, 'pine'), (20.5, 4.0, 3.6, 'pine'),
    (24.5, 5.0, 4.0, 'pine'), (27.0, 5.6, 4.6, 'pine'), (31.5, 5.0, 4.2, 'pine'), (38.5, 6.0, 4.6, 'pine'),
    (-9.5, -3.0, 4.2, 'red'), (-9.0, 3.0, 4.6, 'round'), (-9.6, 9.5, 4.4, 'round'),
    (-8.8, -12.5, 4.0, 'round'), (-8.2, -19.0, 3.4, 'pine'), (-8.0, -29.0, 3.6, 'pine'),
    (-9.6, -36.0, 4.8, 'round'), (-9.8, -42.0, 5.0, 'round'), (-12.0, 12.5, 3.6, 'pine'),
    (48.0, 18.0, 7.5, 'round'), (52.0, 26.0, 8.0, 'round'), (55.0, 12.0, 6.5, 'round'), (60.0, 30.0, 8.5, 'round'),
    (47.0, 34.0, 7.0, 'round'), (64.0, 18.0, 7.0, 'round'),
]:
    tree(x, y, h, k)
if CINE and not os.environ.get('YEOUL_GAME'):   # 게임용으로 뽑을 때는 뺌
    tree(46.24, 2.29, 8.5, 'round', s=2.3)             # 'facade' 컷 전경 나무 (기둥 역할)
for i in range(16):                                    # 남서쪽 바깥 나무들
    tree(rng.uniform(-60, -20), rng.uniform(-62, -48), rng.uniform(6, 9), 'round')

# ---------------------------------------------------------------- 주변 아파트 (OSM + 먼 배경)
apts = [((106, -71), (170, -59), 12), ((90, 380), (150, 392), 18), ((180, 330), (240, 342), 22), ((102, -123), (190, -111), 15),
        ((40, 150), (100, 162), 15), ((120, 190), (180, 202), 18), ((-40, 170), (20, 182), 15),
        ((10, 230), (70, 242), 20)]
for (x0, y0), (x1, y1), lv in apts:
    B.abox(M['apt'], x0, y0, 0, x1, y1, lv * 2.85)
    B.abox(M['white'], x0 - 0.3, y0 - 0.3, lv * 2.85, x1 + 0.3, y1 + 0.3, lv * 2.85 + 1.5)



def prism(pts, h, wall, roof):
    pts = [tuple(p) for p in pts]
    if pts[0] == pts[-1]:
        pts = pts[:-1]
    bw, br = B.bm(wall), B.bm(roof)
    lo = [bw.verts.new((x, y, 0)) for x, y in pts]
    hi = [bw.verts.new((x, y, h)) for x, y in pts]
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bw.faces.new((lo[i], lo[j], hi[j], hi[i]))
    br.faces.new([br.verts.new((x, y, h)) for x, y in pts])


# 주변 동네 (OSM 건물 윤곽). 사진 비교 화면에서는 화면 밖 아파트를 뺀다.
for b_ in plan.get('context', []):
    if b_['apt']:
        if args.view != 'photo':
            prism(b_['pts'], b_['levels'] * 2.85, M['apt'], M['roof'])
    else:
        prism(b_['pts'], b_['levels'] * 3.2, M['white2'], M['roof'])

B.finish('school')


# ---------------------------------------------------------------- 글씨 (간판)
def text3d(body, size, loc, rot, mat, extrude=0.03):
    cu = bpy.data.curves.new('sign', 'FONT')
    cu.body = body
    cu.size = size
    cu.extrude = extrude
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    if os.path.exists(args.font):
        cu.font = bpy.data.fonts.load(args.font)
    ob = bpy.data.objects.new('sign', cu)
    ob.location = loc
    ob.rotation_euler = rot
    ob.data.materials.append(mat)
    COL.objects.link(ob)
    return ob


# 동쪽 흰 타워 위쪽 간판 (동향)
text3d('전주여울초등학교', 0.95, wAe.at(5.0, F + 0.06, 16.3), (math.radians(90), 0, math.radians(90)), M['blue'])
# 1층 파란 띠 간판 (남향)
text3d('전주여울초등학교', 0.5, wD.at(5.6, F + 0.27, 3.35), (math.radians(90), 0, 0), M['frame'], extrude=0.02)

# ---------------------------------------------------------------- 하늘 · 조명


def sun_vec(az, el):
    a_, e_ = math.radians(az), math.radians(el)
    return Vector((math.sin(a_) * math.cos(e_), math.cos(a_) * math.cos(e_), math.sin(e_)))


def cine_light():
    world = bpy.data.worlds.new('sky_dusk')
    sc.world = world
    if world.node_tree is None:
        world.use_nodes = True
    wn, wl = world.node_tree.nodes, world.node_tree.links
    bg = wn.get('Background') or wn.new('ShaderNodeBackground')
    wout = wn.get('World Output') or wn.new('ShaderNodeOutputWorld')
    wl.new(bg.outputs[0], wout.inputs[0])
    sk = wn.new('ShaderNodeTexSky')
    sk.sky_type = 'MULTIPLE_SCATTERING'
    sk.sun_elevation = math.radians(SUN_EL)
    sk.sun_rotation = math.radians(SUN_AZ)           # 0 = 북쪽, +90 = 동쪽 (직접 렌더로 확인)
    sk.altitude = 60.0
    sk.air_density = 1.0
    sk.aerosol_density = 3.0
    sk.ozone_density = 1.0
    sk.sun_disc = True
    sk.sun_intensity = 0.25
    wl.new(sk.outputs['Color'], bg.inputs['Color'])
    bg.inputs['Strength'].default_value = SKY_STR
    sun = bpy.data.lights.new('sun', 'SUN')
    sun.energy = SUN_E
    sun.angle = math.radians(0.8)
    sun.color = lin('#ffa255')[:3]
    so = bpy.data.objects.new('sun', sun)
    so.rotation_euler = sun_vec(SUN_AZ, SUN_EL).to_track_quat('Z', 'Y').to_euler()
    COL.objects.link(so)
    # 대기 안개 (빛줄기용). 밀도가 일정하면 Cycles 가 빠르게 계산한다.
    if HAZE <= 0:
        return _lamps()
    hm = bpy.data.materials.new('haze')
    if hm.node_tree is None:
        hm.use_nodes = True
    hn = hm.node_tree.nodes
    for n_ in list(hn):
        if n_.type != 'OUTPUT_MATERIAL':
            hn.remove(n_)
    vol = hn.new('ShaderNodeVolumePrincipled')
    vol.inputs['Color'].default_value = lin('#e6ddd2')
    vol.inputs['Density'].default_value = HAZE
    vol.inputs['Anisotropy'].default_value = 0.6
    hm.node_tree.links.new(vol.outputs[0], next(n_ for n_ in hn if n_.type == 'OUTPUT_MATERIAL').inputs['Volume'])
    me = bpy.data.meshes.new('haze')
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(HAZE_SIZE, HAZE_SIZE, 90), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(25, -15, 44), verts=bm.verts)
    bm.to_mesh(me)
    bm.free()
    ho = bpy.data.objects.new('haze', me)
    ho.data.materials.append(hm)
    COL.objects.link(ho)
    _lamps()


def _lamps():
    for i, p_ in enumerate(LAMP_PTS):
        lt = bpy.data.lights.new(f'lamp{i}', 'POINT')
        lt.energy = 120
        lt.shadow_soft_size = 0.12
        lt.color = lin('#ffc98a')[:3]
        lo = bpy.data.objects.new(f'lamp{i}', lt)
        lo.location = p_
        COL.objects.link(lo)


if CINE:
    cine_light()
else:
    world = bpy.data.worlds.new('sky')
    sc.world = world
    if world.node_tree is None:
        world.use_nodes = True
    wn, wl = world.node_tree.nodes, world.node_tree.links
    bg = wn.get('Background') or wn.new('ShaderNodeBackground')
    wout = wn.get('World Output') or wn.new('ShaderNodeOutputWorld')
    wl.new(bg.outputs[0], wout.inputs[0])
    tc = wn.new('ShaderNodeTexCoord')
    sep = wn.new('ShaderNodeSeparateXYZ')
    wl.new(tc.outputs['Generated'], sep.inputs[0])
    sky = wn.new('ShaderNodeValToRGB')
    el = sky.color_ramp.elements
    el[0].position, el[0].color = 0.0, lin('#f2f5f6')
    el[1].position, el[1].color = 0.5, lin('#9cc7ec')
    el.new(0.1).color = lin('#e2edf4')
    wl.new(sep.outputs[2], sky.inputs['Fac'])
    # 구름
    div = wn.new('ShaderNodeVectorMath')
    div.operation = 'SCALE'
    add = wn.new('ShaderNodeMath')
    add.operation = 'ADD'
    add.inputs[1].default_value = 0.12
    wl.new(sep.outputs[2], add.inputs[0])
    inv = wn.new('ShaderNodeMath')
    inv.operation = 'DIVIDE'
    inv.inputs[0].default_value = 1.0
    wl.new(add.outputs[0], inv.inputs[1])
    wl.new(tc.outputs['Generated'], div.inputs[0])
    wl.new(inv.outputs[0], div.inputs['Scale'])
    cn = wn.new('ShaderNodeTexNoise')
    cn.inputs['Scale'].default_value = 1.6
    cn.inputs['Detail'].default_value = 8
    cn.inputs['Roughness'].default_value = 0.6
    wl.new(div.outputs[0], cn.inputs['Vector'])
    cr = wn.new('ShaderNodeValToRGB')
    cr.color_ramp.elements[0].position = 0.5
    cr.color_ramp.elements[1].position = 0.75
    wl.new(cn.outputs['Fac'], cr.inputs['Fac'])
    mix = wn.new('ShaderNodeMix')
    mix.data_type = 'RGBA'
    wl.new(cr.outputs['Color'], mix.inputs[0])
    wl.new(sky.outputs['Color'], mix.inputs[6])
    mix.inputs[7].default_value = lin('#f4f6f7')
    wl.new(mix.outputs[2], bg.inputs['Color'])
    bg.inputs['Strength'].default_value = 1.0

    sun = bpy.data.lights.new('sun', 'SUN')
    sun.energy = 3.6
    sun.angle = math.radians(2.5)
    sun.color = lin('#fff3e2')[:3]
    so = bpy.data.objects.new('sun', sun)
    sdir = Vector((math.cos(math.radians(48)) * 0.8, -math.cos(math.radians(48)) * 0.6, math.sin(math.radians(48))))
    so.rotation_euler = sdir.to_track_quat('Z', 'Y').to_euler()
    COL.objects.link(so)

# ---------------------------------------------------------------- 카메라
VIEWS = {
    # x, y, z, 목표 x, y, z, 가로 화각, 렌즈 시프트(세로)
    'photo': (62.0, -48.0, 1.8, -4.0, 4.0, 1.8, 80.0, 0.115),
    'hero': (64.0, -50.0, 1.7, -4.0, 2.0, 1.7, 82.0, 0.12),
    'air': (85.0, -82.0, 42.0, 0.0, -2.0, 6.0, 62.0, 0.0),
    'front': (14.0, -38.0, 1.7, 14.0, 10.0, 1.7, 70.0, 0.12),
}
def make_cam(name, cv):
    cx, cy, cz, tx, ty, tz, hfov, shift = cv
    cam = bpy.data.cameras.new(name)
    cam.sensor_fit = 'HORIZONTAL'
    cam.sensor_width = 36
    cam.lens = 18 / math.tan(math.radians(hfov) / 2)
    cam.shift_y = shift
    cam.clip_end = 2000
    co = bpy.data.objects.new(name, cam)
    co.location = (cx, cy, cz)
    co.rotation_euler = Vector((tx - cx, ty - cy, tz - cz)).to_track_quat('-Z', 'Y').to_euler()
    COL.objects.link(co)
    return co


cams = {k: make_cam('cam_' + k, v) for k, v in VIEWS.items()}
if args.cam:
    cams['custom'] = make_cam('cam_custom', tuple(float(x) for x in args.cam.split(',')))
sc.camera = cams['custom' if args.cam else args.view]

# ---------------------------------------------------------------- 시네마틱 컷 (원본 영상의 컷 순서를 따라감)
# 원본(언리얼 성당)  → 여울초 버전
#  스테인드글라스 클로즈업 → 'sign'     A동 간판 망원 클로즈업
#  신랑 정면 와이드       → 'wide'     홈페이지 사진 구도로 천천히 들어감
#  앞쪽 촛불 아웃포커스    → 'ball'     잔디 위 축구공 → 학교로 초점 이동
#  제단 정면             → 'entrance' 현관 캐노피 정면
#  기둥 뒤에서 옆으로      → 'facade'   큰 나무 기둥 뒤에서 본관 남쪽 면을 따라
#  천장 올려다보기        → 'lookup'   원통·주황 타워를 아래에서 올려다보며 팬
#  통로 따라 들어가기      → 'dolly'    운동장을 가로질러 학교로 전진
_bx, _by = BALL[0], BALL[1]
_bd = Vector((0 - 52.2, 2 - (-40.5), 0)).normalized()
SHOTS = {
    # dur(초), 카메라 시작/끝, 목표 시작/끝, 화각(가로) 시작/끝, 조리개, 초점(시작/끝 거리, None=목표까지), 초점 이동 구간, 렌즈 시프트
    'sign': dict(dur=3.0, c0=(78.0, 2.0, 1.7), c1=(77.0, 8.0, 1.9), t0=(42.1, 19.8, 18.0), t1=(42.1, 20.6, 18.0),
                 fov=(26.0, 24.5), fstop=2.8, shift=0.0),
    'wide': dict(dur=4.5, c0=(66.0, -52.0, 1.7), c1=(58.5, -44.5, 2.1), t0=(-4.0, 4.0, 3.2), t1=(-4.0, 4.0, 3.6),
                 fov=(78.0, 74.0), fstop=8.0, shift=0.1),
    'ball': dict(dur=4.5, c0=(52.2, -40.5, 0.3), c1=tuple(Vector((52.2, -40.5, 0.32)) + _bd * 0.3),
                 t0=(0.0, 2.0, 3.0), t1=(0.0, 2.0, 3.1), fov=(55.0, 53.0), fstop=1.4,
                 focus=((Vector(BALL) - Vector((52.2, -40.5, 0.3))).length, 62.0), rack=(0.3, 0.75), shift=0.0),
    'entrance': dict(dur=3.5, c0=(12.6, -17.0, 1.9), c1=(12.6, -13.0, 1.9), t0=(12.6, 10.0, 7.5), t1=(12.6, 10.0, 7.2),
                     fov=(58.0, 56.0), fstop=4.0, shift=0.0),
    'facade': dict(dur=4.5, c0=(49.0, 3.2, 1.6), c1=(48.2, 4.8, 1.8), t0=(10.0, 9.0, 7.0), t1=(8.0, 9.6, 7.0),
                   fov=(70.0, 70.0), fstop=2.8, focus=(22.0, 22.0), shift=0.0),
    'lookup': dict(dur=4.0, c0=(-2.6, -29.0, 0.9), c1=(-2.8, -17.5, 1.0), t0=(-13.0, -24.0, 17.0), t1=(-13.0, -10.5, 16.0),
                   fov=(88.0, 88.0), fstop=5.6, shift=0.0),
    'dolly': dict(dur=5.0, c0=(61.0, -44.0, 1.6), c1=(43.0, -27.5, 1.6), t0=(-3.0, 5.0, 5.0), t1=(-3.0, 5.0, 6.0),
                  fov=(74.0, 72.0), fstop=8.0, shift=0.1),
}
SHOT_ORDER = ['sign', 'wide', 'ball', 'entrance', 'facade', 'lookup', 'dolly']


def _ease(t):
    return 0.75 * t + 0.25 * (0.5 - 0.5 * math.cos(math.pi * t))


def _smooth(t, a, b):
    if b <= a:
        return 1.0 if t >= b else 0.0
    x = min(1.0, max(0.0, (t - a) / (b - a)))
    return x * x * (3 - 2 * x)


def shot_pose(sh, t):
    e = _ease(t)
    c = Vector(sh['c0']).lerp(Vector(sh['c1']), e)
    tg = Vector(sh['t0']).lerp(Vector(sh['t1']), e)
    fov = sh['fov'][0] + (sh['fov'][1] - sh['fov'][0]) * e
    if sh.get('focus'):
        r = _smooth(t, *sh.get('rack', (0.0, 1.0)))
        f0, f1 = sh['focus']
        fd = math.exp(math.log(f0) + (math.log(f1) - math.log(f0)) * r)   # 거리는 로그로 보간해야 자연스럽다
    else:
        fd = (tg - c).length
    return c, tg, fov, fd


def place_cam(co, sh, t, fps=24):
    c, tg, fov, fd = shot_pose(sh, t)
    cam = co.data
    cam.lens = 18 / math.tan(math.radians(fov) / 2)
    cam.shift_y = sh.get('shift', 0.0)
    cam.dof.use_dof = True
    cam.dof.focus_distance = fd
    cam.dof.aperture_fstop = sh['fstop']
    cam.dof.aperture_blades = 7
    co.location = c
    q = (tg - c).to_track_quat('-Z', 'Y')
    # 핸드헬드 느낌: 아주 작은 흔들림
    sec = t * sh['dur']
    wob = Vector((0.0009 * math.sin(sec * 1.7 + 0.3) + 0.0005 * math.sin(sec * 4.1),
                  0.0007 * math.sin(sec * 1.3 + 1.1) + 0.0004 * math.sin(sec * 3.7), 0.0))
    from mathutils import Euler
    co.rotation_euler = (q.to_matrix() @ Euler((wob.x, wob.y, 0.0)).to_matrix()).to_euler()


if args.shot:
    shot_cam = make_cam('cam_shot', VIEWS['hero'])
    sc.camera = shot_cam

# ---------------------------------------------------------------- 렌더 설정
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = args.samples
sc.cycles.use_adaptive_sampling = True
sc.cycles.max_bounces = 6
try:
    sc.cycles.use_denoising = True
    sc.cycles.denoiser = 'OPENIMAGEDENOISE'
except Exception:
    pass
sc.render.resolution_x = args.w
sc.render.resolution_y = args.h
sc.render.resolution_percentage = 100
if args.view == 'photo':
    # 홈페이지 배너 사진은 세로로 약 8% 늘어나 있는 것으로 보여 비교용 렌더만 같은 비율로 맞춘다
    sc.render.pixel_aspect_x = 1.08
sc.render.film_transparent = False
if CINE:
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Medium High Contrast'
    sc.view_settings.exposure = EXPO
    sc.cycles.transparent_max_bounces = 32
    sc.cycles.volume_bounces = 0
    sc.cycles.max_bounces = 5
    sc.cycles.adaptive_threshold = 0.02
    sc.render.use_persistent_data = True
else:
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.exposure = 0.15
sc.render.image_settings.file_format = 'PNG'


def export_model(path):
    """언리얼로 가져갈 수 있게 내보낸다. 글씨(커브)는 메쉬로 바꾸고, 조명·안개는 뺀다."""
    dg = bpy.context.evaluated_depsgraph_get()
    for ob in list(COL.objects):
        if ob.type in ('FONT', 'CURVE'):
            me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
            nob = bpy.data.objects.new(ob.name + '_mesh', me)
            nob.matrix_world = ob.matrix_world.copy()
            COL.objects.link(nob)
            bpy.data.objects.remove(ob)
    for ob in list(COL.objects):
        if ob.name == 'haze':
            bpy.data.objects.remove(ob)
    bpy.ops.object.select_all(action='DESELECT')
    for ob in COL.objects:
        if ob.type == 'MESH':
            ob.select_set(True)
    path = os.path.abspath(path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if path.endswith('.fbx'):
        bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={'MESH'},
                                 apply_scale_options='FBX_SCALE_UNITS', axis_forward='-Y', axis_up='Z',
                                 mesh_smooth_type='FACE', path_mode='COPY')
    else:
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format='GLB', export_apply=True)
    print('exported', path)


if args.export:
    addon_utils.enable('io_scene_fbx', default_set=True)
    addon_utils.enable('io_scene_gltf2', default_set=True)
    export_model(args.export)
    args.norender = True

if args.blend:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args.blend))
if args.shot and not args.norender:
    sh = SHOTS[args.shot]
    nfr = max(2, round(sh['dur'] * args.fps))
    if args.t >= 0:
        place_cam(shot_cam, sh, args.t)
        sc.render.filepath = os.path.abspath(args.out)
        bpy.ops.render.render(write_still=True)
        print('saved', sc.render.filepath)
    else:
        os.makedirs(args.seq, exist_ok=True)
        fend = nfr if args.fend < 0 else min(nfr, args.fend)
        for f in range(args.fstart, fend, args.fstep):
            outp = os.path.join(os.path.abspath(args.seq), f'{args.shot}_{f:04d}.png')
            if os.path.exists(outp):
                continue
            place_cam(shot_cam, sh, f / (nfr - 1))
            sc.render.filepath = outp
            bpy.ops.render.render(write_still=True)
            print('frame', args.shot, f, '/', nfr, flush=True)
    args.norender = True
if not args.norender:
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    sc.render.filepath = os.path.abspath(args.out)
    bpy.ops.render.render(write_still=True)
    print('saved', sc.render.filepath)
