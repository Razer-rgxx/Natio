"""여울초 모델을 Godot 게임용 GLB 로 내보낸다.

실행:  <bpy 파이썬> godot/tools/export_glb.py
 - build_school.py 를 --look cine 으로 돌려 (잎 카드 나무, 축구공 포함) 모델을 만든다
 - 모든 면에 '미터 단위' UV 를 붙인다 (벽은 벽을 따라 u, 높이 v / 바닥은 x, y)
   → Godot 에서 재질마다 uv1_scale = 1/타일크기(m) 로 실사 텍스처를 입힌다
 - 잎 카드는 원래 UV(0~1) 를 그대로 둔다
 - 재질 이름은 그대로 두고 노드만 단순한 Principled 로 바꾼다 (Godot 이 이름으로 바꿔 끼움)
결과: godot/assets/school.glb
"""
import math
import os
import runpy
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
GODOT = os.path.dirname(HERE)
ROOT = os.path.dirname(GODOT)
os.environ['YEOUL_GAME'] = '1'
sys.argv = [os.path.join(ROOT, 'build_school.py'), '--norender', '--look', 'cine', '--view', 'hero']
g = runpy.run_path(os.path.join(ROOT, 'build_school.py'), run_name='build')

import addon_utils  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

COL = g['COL']
dg = bpy.context.evaluated_depsgraph_get()

# 1) 글씨(커브)는 메쉬로, 조명·안개·카메라는 지움
for ob in list(bpy.data.objects):
    if ob.type in ('FONT', 'CURVE'):
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        nob = bpy.data.objects.new(ob.name + '_mesh', me)
        nob.matrix_world = ob.matrix_world.copy()
        COL.objects.link(nob)
        bpy.data.objects.remove(ob)
for ob in list(bpy.data.objects):
    if ob.type != 'MESH' or ob.name.startswith('haze'):
        bpy.data.objects.remove(ob)


# 2) 미터 단위 UV
def is_leaf_card(mat):
    return mat is not None and mat.name.startswith('leaf_card')


up = Vector((0, 0, 1))
for ob in list(bpy.data.objects):
    me = ob.data
    mats = [s.material for s in ob.material_slots]
    bm = bmesh.new()
    bm.from_mesh(me)
    had_uv = len(bm.loops.layers.uv) > 0
    uv = bm.loops.layers.uv.verify()
    mw = ob.matrix_world
    rot = mw.to_3x3()
    for f in bm.faces:
        m = mats[f.material_index] if f.material_index < len(mats) else None
        if had_uv and is_leaf_card(m):
            continue
        n = (rot @ f.normal).normalized()
        if abs(n.z) > 0.9:
            t, b = Vector((1, 0, 0)), Vector((0, 1, 0))
        else:
            t = up.cross(n).normalized()
            b = n.cross(t).normalized()
        for lp in f.loops:
            p = mw @ lp.vert.co
            lp[uv].uv = (p.dot(t), -p.dot(b))   # 그림 위쪽 = 세상 위쪽
    bm.to_mesh(me)
    bm.free()


# 나무 속 덩어리(잎 카드 안쪽)는 삼각형이 너무 많아 줄임
for ob in bpy.data.objects:
    if any(s.material and s.material.name == 'leaf_core' for s in ob.material_slots):
        md = ob.modifiers.new('dec', 'DECIMATE')
        md.ratio = 0.2


# 3) 재질은 이름만 남기고 단순화 (대표 색은 남겨 둠)
def rep_color(m):
    nt = m.node_tree
    if nt is None:
        return (0.7, 0.7, 0.7, 1)
    b = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if b is None:
        return (0.7, 0.7, 0.7, 1)
    inp = b.inputs['Base Color']
    if not inp.is_linked:
        return tuple(inp.default_value)
    src = inp.links[0].from_node
    if src.type == 'TEX_BRICK':
        c1, c2 = src.inputs['Color1'].default_value, src.inputs['Color2'].default_value
        return tuple((a + b_) / 2 for a, b_ in zip(c1, c2))
    if src.type == 'VALTORGB':
        e = src.color_ramp.elements
        return tuple((a + b_) / 2 for a, b_ in zip(e[0].color, e[-1].color))
    return (0.5, 0.5, 0.5, 1)


for m in bpy.data.materials:
    c = rep_color(m)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    b = nt.nodes.new('ShaderNodeBsdfPrincipled')
    o = nt.nodes.new('ShaderNodeOutputMaterial')
    nt.links.new(b.outputs[0], o.inputs[0])
    b.inputs['Base Color'].default_value = c

# 4) 내보내기
addon_utils.enable('io_scene_gltf2', default_set=True)
bpy.ops.object.select_all(action='DESELECT')
for ob in bpy.data.objects:
    ob.select_set(True)
out = os.path.join(GODOT, 'assets', 'school.glb')
bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format='GLB', export_apply=True,
                          export_texcoords=True, export_normals=True, export_materials='EXPORT')
print('exported', out, os.path.getsize(out))
for ob in sorted(bpy.data.objects, key=lambda o: -len(o.data.polygons))[:12]:
    print(f'{ob.name:30s} {len(ob.data.polygons):8d}', [s.material.name for s in ob.material_slots if s.material])
