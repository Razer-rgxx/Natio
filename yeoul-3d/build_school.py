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
args = ap.parse_args([a for a in sys.argv[1:] if a != '--'])

bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable('cycles', default_set=True)
sc = bpy.context.scene
COL = sc.collection
plan = json.load(open(os.path.join(HERE, 'data', 'plan.json')))
rng = random.Random(7)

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
            smooth = name.startswith('leaf') or name == 'hedge'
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


fence((px0 - 0.3, py1 + 0.4), (px1, py1 + 0.4))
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


# 가로등 (태양광 패널)
def lamp(x, y, h=5.6, solar=True):
    B.cyl(M['pole'], x, y, 0.08, 0, h, seg=12)
    B.abox(M['pole'], x - 0.05, y - 0.6, h - 0.3, x + 0.05, y + 0.6, h - 0.22)
    for s in (-1, 1):
        B.abox(M['frame'], x - 0.18, y + s * 0.6 - 0.15, h - 0.5, x + 0.18, y + s * 0.6 + 0.15, h - 0.3)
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
def tree(x, y, h=6.0, kind='round', s=1.0):
    if kind == 'pine':
        B.cyl(M['trunk'], x, y, 0.18 * s, 0, h * 0.55, seg=8)
        for i in range(5):
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(0.3, 1.4) * s
            z = h * rng.uniform(0.5, 0.95)
            B.blob(M['leaf2'], (x + r * math.cos(a), y + r * math.sin(a), z), 1.3 * s,
                   sx=rng.uniform(1.0, 1.5), sy=rng.uniform(1.0, 1.5), sz=0.45)
    else:
        B.cyl(M['trunk'], x, y, 0.16 * s, 0, h * 0.5, seg=8)
        mat = M['leaf3'] if kind == 'red' else M['leaf1']
        B.blob(mat, (x, y, h * 0.68), h * 0.3, sz=0.9, jitter=0.12)
        for i in range(4):
            a = rng.uniform(0, 2 * math.pi)
            B.blob(mat, (x + 0.9 * s * math.cos(a), y + 0.9 * s * math.sin(a), h * rng.uniform(0.6, 0.85)),
                   h * 0.2, jitter=0.15)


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
sc.view_settings.view_transform = 'Standard'
sc.view_settings.exposure = 0.15
sc.render.image_settings.file_format = 'PNG'

if args.blend:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args.blend))
if not args.norender:
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    sc.render.filepath = os.path.abspath(args.out)
    bpy.ops.render.render(write_still=True)
    print('saved', sc.render.filepath)
