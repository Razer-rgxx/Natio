"""주인공 (여울초 6학년: 노란 후드티 + 남색 바지 + 학사모 + 파란 가방) 을 뼈대째 만든다.

실행:  <bpy 파이썬> godot/tools/make_hero.py   →  godot/assets/hero.glb
몸통은 스킨 모디파이어(뼈대 선 → 매끈한 몸) + 서브디비전으로 만들고 자동 가중치로 뼈에 붙인다.
머리·머리카락·모자·가방은 해당 뼈에 100% 붙인다. 애니메이션은 Godot 에서 코드로 움직인다.
캐릭터는 +Y(블렌더) = -Z(Godot) 를 바라본다. 오른쪽 = +X.
"""
import math
import os

import bpy  # noqa: I001  (bpy 를 먼저)
import bmesh
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), 'assets', 'hero.glb')

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def lin(h):
    h = h.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple((x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c) + (1.0,)


def mat(name, hexc, rough=0.8):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get('Principled BSDF')
    b.inputs['Base Color'].default_value = lin(hexc)
    b.inputs['Roughness'].default_value = rough
    return m


MAT = {
    'hoodie': mat('hero_hoodie', '#f2c418', 0.9),
    'pants': mat('hero_pants', '#26324f', 0.85),
    'shoe': mat('hero_shoe', '#f1f1ee', 0.6),
    'sole': mat('hero_sole', '#3a3a3a', 0.8),
    'skin': mat('hero_skin', '#e9b993', 0.55),
    'hair': mat('hero_hair', '#1e1712', 0.6),
    'cap': mat('hero_cap', '#121316', 0.5),
    'gold': mat('hero_gold', '#e8b020', 0.35),
    'bag': mat('hero_bag', '#2f5fd0', 0.6),
    'eye': mat('hero_eye', '#101218', 0.2),
    'white': mat('hero_white', '#f4f4f2', 0.7),
}

# ---------------------------------------------------------------- 몸통 (스킨 모디파이어)
J = {
    'pelvis': (0, 0, 0.86), 'spine': (0, 0, 1.01), 'chest': (0, 0, 1.17), 'neckb': (0, 0, 1.31), 'neckt': (0, 0, 1.39),
}
for s, sx in (('R', 1), ('L', -1)):
    J['collar.' + s] = (0.09 * sx, -0.005, 1.295)
    J['shoulder.' + s] = (0.175 * sx, 0, 1.285)
    J['elbow.' + s] = (0.215 * sx, -0.015, 1.06)
    J['wrist.' + s] = (0.24 * sx, 0.005, 0.85)
    J['hand.' + s] = (0.25 * sx, 0.015, 0.77)
    J['hip.' + s] = (0.09 * sx, 0, 0.84)
    J['knee.' + s] = (0.1 * sx, 0.025, 0.47)
    J['ankle.' + s] = (0.1 * sx, -0.01, 0.09)
    J['toe.' + s] = (0.1 * sx, 0.13, 0.045)
RAD = {
    'pelvis': (0.135, 0.1), 'spine': (0.13, 0.095), 'chest': (0.155, 0.105), 'neckb': (0.06, 0.06), 'neckt': (0.048, 0.05),
    'collar': (0.065, 0.065), 'shoulder': (0.068, 0.068), 'elbow': (0.054, 0.054), 'wrist': (0.042, 0.04),
    'hand': (0.045, 0.024), 'hip': (0.088, 0.088), 'knee': (0.062, 0.062), 'ankle': (0.047, 0.05), 'toe': (0.043, 0.032),
}
E = [('pelvis', 'spine'), ('spine', 'chest'), ('chest', 'neckb'), ('neckb', 'neckt')]
for s in ('R', 'L'):
    E += [('neckb', 'collar.' + s), ('collar.' + s, 'shoulder.' + s), ('shoulder.' + s, 'elbow.' + s),
          ('elbow.' + s, 'wrist.' + s), ('wrist.' + s, 'hand.' + s),
          ('pelvis', 'hip.' + s), ('hip.' + s, 'knee.' + s), ('knee.' + s, 'ankle.' + s), ('ankle.' + s, 'toe.' + s)]
names = list(J)
me = bpy.data.meshes.new('body')
me.from_pydata([J[n] for n in names], [(names.index(a), names.index(b)) for a, b in E], [])
body = bpy.data.objects.new('hero_body', me)
sc.collection.objects.link(body)
sk = body.modifiers.new('skin', 'SKIN')
sk.use_smooth_shade = True
for i, n in enumerate(names):
    key = n.split('.')[0]
    sv = me.skin_vertices[0].data[i]
    sv.radius = RAD[key]
    if n == 'pelvis':
        sv.use_root = True
sub = body.modifiers.new('sub', 'SUBSURF')
sub.levels = 2
sub.render_levels = 2
bpy.context.view_layer.objects.active = body
body.select_set(True)
for m in list(body.modifiers):
    bpy.ops.object.modifier_apply(modifier=m.name)

# 옷 색 나누기
for k in ('hoodie', 'pants', 'shoe', 'skin'):
    me.materials.append(MAT[k])
for p in me.polygons:
    c = p.center
    ax = abs(c.x)
    if c.z > 1.355:
        mi = 3                                   # 목
    elif ax > 0.18 and c.z < 1.2:                # 팔
        mi = 3 if c.z < 0.865 else 0
    elif c.z > 0.9:
        mi = 0                                   # 후드티 몸통
    elif c.z < 0.115:
        mi = 2                                   # 신발
    else:
        mi = 1                                   # 바지
    p.material_index = mi
    p.use_smooth = True

# ---------------------------------------------------------------- 뼈대
arm = bpy.data.armatures.new('rig')
rig = bpy.data.objects.new('hero_rig', arm)
sc.collection.objects.link(rig)
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
B = {}


def bone(name, h, t, parent=None, connect=False):
    b = arm.edit_bones.new(name)
    b.head, b.tail = Vector(h), Vector(t)
    b.roll = 0
    if parent:
        b.parent = B[parent]
        b.use_connect = connect
    B[name] = b


bone('hips', (0, 0, 0.86), (0, 0, 1.0))
bone('spine', (0, 0, 1.0), (0, 0, 1.15), 'hips', True)
bone('chest', (0, 0, 1.15), (0, 0, 1.31), 'spine', True)
bone('neck', (0, 0, 1.31), (0, 0, 1.40), 'chest', True)
bone('head', (0, 0, 1.40), (0, 0, 1.62), 'neck', True)
for s in ('R', 'L'):
    bone('shoulder.' + s, (0.03 * (1 if s == 'R' else -1), 0, 1.29), J['shoulder.' + s], 'chest')
    bone('upper_arm.' + s, J['shoulder.' + s], J['elbow.' + s], 'shoulder.' + s, True)
    bone('forearm.' + s, J['elbow.' + s], J['wrist.' + s], 'upper_arm.' + s, True)
    bone('hand.' + s, J['wrist.' + s], (J['hand.' + s][0], J['hand.' + s][1] + 0.005, 0.73), 'forearm.' + s, True)
    bone('thigh.' + s, J['hip.' + s], J['knee.' + s], 'hips')
    bone('shin.' + s, J['knee.' + s], J['ankle.' + s], 'thigh.' + s, True)
    bone('foot.' + s, J['ankle.' + s], J['toe.' + s], 'shin.' + s, True)
bpy.ops.object.mode_set(mode='OBJECT')

# 자동 가중치
bpy.ops.object.select_all(action='DESELECT')
body.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type='ARMATURE_AUTO')


# ---------------------------------------------------------------- 머리 · 모자 · 가방 (뼈 하나에 통째로)
def add_part(obj, group):
    vg = obj.vertex_groups.new(name=group)
    vg.add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def mk(name, bm, m, smooth=True):
    me_ = bpy.data.meshes.new(name)
    bm.to_mesh(me_)
    bm.free()
    ob = bpy.data.objects.new(name, me_)
    ob.data.materials.append(m)
    sc.collection.objects.link(ob)
    return ob


parts = []
HC = Vector((0, 0.012, 1.475))
# 머리
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=20, radius=0.112)
for v in bm.verts:
    v.co = Vector((v.co.x * 0.98, v.co.y * 1.04, v.co.z * 1.1)) + HC
    if v.co.y > HC.y + 0.06 and v.co.z < HC.z:      # 턱 살짝
        v.co.y -= 0.006
parts.append(add_part(mk('head', bm, MAT['skin']), 'head'))
# 귀
for sx in (1, -1):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.028)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.5, v.co.y, v.co.z * 1.2)) + HC + Vector((0.108 * sx, -0.005, -0.005))
    parts.append(add_part(mk('ear', bm, MAT['skin']), 'head'))
# 눈
for sx in (1, -1):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.014)
    for v in bm.verts:
        v.co = Vector((v.co.x, v.co.y * 0.6, v.co.z * 1.2)) + HC + Vector((0.04 * sx, 0.106, 0.012))
    parts.append(add_part(mk('eye', bm, MAT['eye']), 'head'))
# 코
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.014)
for v in bm.verts:
    v.co = v.co + HC + Vector((0, 0.118, -0.02))
parts.append(add_part(mk('nose', bm, MAT['skin']), 'head'))
# 머리카락 (위·뒤를 덮는 껍질)
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=20, radius=0.121)
for v in bm.verts:
    v.co = Vector((v.co.x * 0.99, v.co.y * 1.05, v.co.z * 1.08)) + HC
dead = [v for v in bm.verts if (v.co.z < HC.z - 0.03 and v.co.y > HC.y - 0.04) or v.co.z < HC.z - 0.1
        or (v.co.y > HC.y + 0.05 and v.co.z < HC.z + 0.06)]
bmesh.ops.delete(bm, geom=dead, context='VERTS')
parts.append(add_part(mk('hair', bm, MAT['hair']), 'head'))
# 학사모: 띠 + 판 + 단추 + 술
TOP = HC.z + 0.105
bm = bmesh.new()
bmesh.ops.create_cone(bm, cap_ends=True, segments=28, radius1=0.118, radius2=0.122, depth=0.075,
                      matrix=__import__('mathutils').Matrix.Translation((0, 0.0, TOP - 0.005)))
parts.append(add_part(mk('cap_band', bm, MAT['cap']), 'head'))
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1.0)
for v in bm.verts:
    v.co = Vector((v.co.x * 0.36, v.co.y * 0.36, v.co.z * 0.018))
    r = math.radians(45)
    v.co = Vector((v.co.x * math.cos(r) - v.co.y * math.sin(r), v.co.x * math.sin(r) + v.co.y * math.cos(r), v.co.z))
    v.co += Vector((0, 0, TOP + 0.04))
parts.append(add_part(mk('cap_board', bm, MAT['cap']), 'head'))
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.012)
for v in bm.verts:
    v.co += Vector((0, 0, TOP + 0.052))
parts.append(add_part(mk('cap_button', bm, MAT['gold']), 'head'))
bm = bmesh.new()
for a, b, r in (((0, 0, TOP + 0.052), (0.17, 0.0, TOP + 0.05), 0.004), ((0.17, 0.0, TOP + 0.05), (0.175, 0.0, TOP - 0.06), 0.006)):
    a, b = Vector(a), Vector(b)
    d = b - a
    q = d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    m_ = __import__('mathutils').Matrix.Translation((a + b) / 2) @ q
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=r, radius2=r * (2.2 if r > 0.005 else 1), depth=d.length, matrix=m_)
parts.append(add_part(mk('tassel', bm, MAT['gold']), 'head'))
# 접힌 후드 (목 뒤)
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=0.1)
for v in bm.verts:
    v.co = Vector((v.co.x * 1.15, v.co.y * 0.55, v.co.z * 0.55)) + Vector((0, -0.075, 1.335))
parts.append(add_part(mk('hood', bm, MAT['hoodie']), 'chest'))
# 후드 끈
for sx in (1, -1):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.005, radius2=0.005, depth=0.16,
                          matrix=__import__('mathutils').Matrix.Translation((0.035 * sx, 0.104, 1.2)))
    parts.append(add_part(mk('string', bm, MAT['white']), 'chest'))
# 가방 + 멜빵
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1.0)
for v in bm.verts:
    v.co = Vector((v.co.x * 0.27, v.co.y * 0.12, v.co.z * 0.33)) + Vector((0, -0.165, 1.1))
ob = mk('bag', bm, MAT['bag'])
bv = ob.modifiers.new('bev', 'BEVEL')
bv.width = 0.035
bv.segments = 4
bpy.context.view_layer.objects.active = ob
bpy.ops.object.select_all(action='DESELECT')
ob.select_set(True)
bpy.ops.object.modifier_apply(modifier='bev')
parts.append(add_part(ob, 'chest'))
for sx in (1, -1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.035, v.co.y * 0.012, v.co.z * 0.3)) + Vector((0.085 * sx, 0.108, 1.16))
    parts.append(add_part(mk('strap', bm, MAT['bag']), 'chest'))

# 합치기
bpy.ops.object.select_all(action='DESELECT')
for p in parts:
    p.select_set(True)
body.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.name = 'hero_body'

# ---------------------------------------------------------------- 내보내기
import addon_utils  # noqa: E402
addon_utils.enable('io_scene_gltf2', default_set=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=OUT, use_selection=True, export_format='GLB', export_skins=True,
                          export_animations=False, export_apply=False)
print('exported', OUT, os.path.getsize(OUT), 'verts', len(body.data.vertices),
      'groups', [g.name for g in body.vertex_groups])
