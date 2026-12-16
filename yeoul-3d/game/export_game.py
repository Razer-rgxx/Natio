"""build_school.py 로 만든 여울초 모델을 게임용 가벼운 바이너리로 내보낸다.

실행:  <bpy 파이썬> game/export_game.py  →  game/school.json (위치 데이터는 base64)
좌표는 three.js 식(Y 위)으로 바꿔 저장: (x, y, z)_blender → (x, z, -y).
재질마다 삼각형 위치(Float32, 면마다 따로 = 각진 음영)와 색·무늬 종류를 적는다.
"""
import base64
import json
import os
import runpy
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.argv = [os.path.join(ROOT, 'build_school.py'), '--norender', '--view', 'hero']
g = runpy.run_path(os.path.join(ROOT, 'build_school.py'), run_name='build')

import bpy  # noqa: E402
import bmesh  # noqa: E402

COL = g['COL']
# 나뭇잎 덩어리는 삼각형이 너무 많아서 줄인다 (게임에서는 각진 저폴리 느낌이 오히려 어울림)
for ob in COL.objects:
    if ob.type == 'MESH' and any(s.material and s.material.name.startswith('leaf') for s in ob.material_slots):
        md = ob.modifiers.new('dec', 'DECIMATE')
        md.ratio = 0.3
dg = bpy.context.evaluated_depsgraph_get()
dg.update()
Q = 50  # 위치를 1/50 m(2 cm) 단위 Int16 으로 저장


def hexf(h):
    h = h.lstrip('#')
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def mat_info(m):
    """노드 트리에서 색을 읽는다 (Base Color 가 이어진 노드 종류에 따라)."""
    nt = m.node_tree
    b = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if b is None:
        return {'c1': [0.8, 0.8, 0.8], 'c2': [0.8, 0.8, 0.8], 'kind': 'flat'}

    def srgb(c):
        out = []
        for x in c[:3]:
            x = max(0.0, x)
            out.append(12.92 * x if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055)
        return [round(min(1, x), 4) for x in out]

    inp = b.inputs['Base Color']
    info = {'kind': 'flat', 'rough': round(b.inputs['Roughness'].default_value, 3),
            'alpha': round(b.inputs['Alpha'].default_value, 3)}
    em = b.inputs['Emission Strength'].default_value
    if not inp.is_linked:
        c = srgb(inp.default_value)
        info.update(c1=c, c2=c)
        return info
    src = inp.links[0].from_node
    if src.type == 'TEX_BRICK':
        info.update(kind='brick', c1=srgb(src.inputs['Color1'].default_value),
                    c2=srgb(src.inputs['Color2'].default_value),
                    mortar=srgb(src.inputs['Mortar'].default_value),
                    bw=src.inputs['Brick Width'].default_value, rh=src.inputs['Row Height'].default_value,
                    ms=src.inputs['Mortar Size'].default_value, off=src.offset)
    elif src.type == 'VALTORGB':
        e = src.color_ramp.elements
        info.update(c1=srgb(e[0].color), c2=srgb(e[-1].color))
        nz = src.inputs['Fac'].links[0].from_node if src.inputs['Fac'].is_linked else None
        if nz is not None and nz.type == 'TEX_NOISE':
            info.update(kind='noise', scale=nz.inputs['Scale'].default_value)
        elif nz is not None and nz.type == 'MATH':
            md = nz.inputs[0].links[0].from_node if nz.inputs[0].is_linked else None
            per = md.inputs[1].default_value * 2 if md is not None else 0.3
            ax = 'z'
            if md is not None and md.inputs[0].is_linked and md.inputs[0].links[0].from_node.type == 'MATH':
                ax = 'h'
            info.update(kind='stripe', period=per, duty=nz.inputs[1].default_value / (per / 2), axis=ax)
        else:
            info['c2'] = info['c1'] = [(a + b_) / 2 for a, b_ in zip(info['c1'], info['c2'])]
    else:
        # 그 밖의 노드(유리·잔디 등): 대표 색만
        info.update(c1=[0.55, 0.6, 0.62], c2=[0.55, 0.6, 0.62])
    if em > 0:
        info['emit'] = True
    return info


groups = {}   # 재질 이름 → [float...]
infos = {}
for ob in COL.objects:
    if ob.type not in ('MESH', 'FONT', 'CURVE'):
        continue
    if ob.name in ('haze',) or ob.hide_render:
        continue
    oe = ob.evaluated_get(dg)
    try:
        me = oe.to_mesh()
    except RuntimeError:
        continue
    if me is None:
        continue
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    mw = ob.matrix_world
    mats = [s.material for s in ob.material_slots] or [None]
    for f in bm.faces:
        m = mats[f.material_index] if f.material_index < len(mats) else mats[0]
        name = m.name if m else 'none'
        if name not in infos:
            infos[name] = mat_info(m) if m else {'kind': 'flat', 'c1': [.8, .8, .8], 'c2': [.8, .8, .8]}
        arr = groups.setdefault(name, [])
        for v in f.verts:
            p = mw @ v.co
            arr.extend((p.x, p.z, -p.y))
    bm.free()
    oe.to_mesh_clear()

# 게시 서버가 .bin 을 못 올리므로, Int16 바이트를 base64 로 school.json 안에 넣는다
meta = {'scale': 1 / Q, 'groups': []}
off = 0
blob = bytearray()
for name, arr in sorted(groups.items(), key=lambda kv: -len(kv[1])):
    q = [max(-32767, min(32767, round(x * Q))) for x in arr]
    blob += struct.pack(f'<{len(q)}h', *q)
    meta['groups'].append({'name': name, 'offset': off, 'count': len(arr) // 3, **infos[name]})
    off += len(q) * 2
meta['b64'] = base64.b64encode(bytes(blob)).decode('ascii')
with open(os.path.join(HERE, 'school.json'), 'w') as fh:
    json.dump(meta, fh, ensure_ascii=False, separators=(',', ':'))
tot = sum(gr['count'] for gr in meta['groups']) // 3
print('triangles', tot, 'bytes', off)
for gr in meta['groups']:
    print(f"{gr['name']:24s} {gr['count']//3:8d} {gr['kind']}")
