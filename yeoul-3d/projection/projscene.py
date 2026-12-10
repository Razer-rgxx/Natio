"""실사 투영 장면: 사진 픽셀을 깊이맵 메쉬에 그대로 입히고, 그 뒤에 하늘판을 둔다.
python projscene.py -- S check OUT
python projscene.py -- S shot NAME OUTDIR W H [t]   (t 없으면 전체 프레임)
"""
import sys, json, math, os
import bpy
import numpy as np
from mathutils import Vector, Quaternion, Matrix

argv = sys.argv[sys.argv.index('--') + 1:]
S, mode = argv[0], argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
import addon_utils
addon_utils.enable('cycles', default_set=True)
sc = bpy.context.scene
COL = sc.collection

d = np.load(f'{S}/proj/cast_best.npz')
P = [float(v) for v in d['p']]
org = np.array(d['origin'], np.float64)
dirs = d['dirs'].astype(np.float64)
inv = np.load(f'{S}/proj/invdepth.npy').astype(np.float64)
R = np.load(f'{S}/proj/mask_mesh.npy')
H, W = inv.shape
PW, PH = 1400, 420
TEAR = float(os.environ.get('TEAR', '1.35'))
BACK = os.environ.get('BACK', '0') == '1'


def cam_basis(p):
    x, y, z, yaw, pitch, roll, hfov, shift, asp = p
    f = Vector((math.cos(pitch) * math.cos(yaw), math.cos(pitch) * math.sin(yaw), math.sin(pitch)))
    q = f.to_track_quat('-Z', 'Y') @ Quaternion((0, 0, 1), roll)
    return Vector((x, y, z)), q, 18 / math.tan(hfov / 2), shift, asp


def emit_mat(name, img_path, alpha_path=None):
    m = bpy.data.materials.new(name)
    if m.node_tree is None:
        m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    em = nt.nodes.new('ShaderNodeEmission')
    tx = nt.nodes.new('ShaderNodeTexImage')
    tx.image = bpy.data.images.load(img_path)
    tx.interpolation = 'Linear'
    tx.extension = 'EXTEND'
    nt.links.new(tx.outputs['Color'], em.inputs['Color'])
    em.inputs['Strength'].default_value = 1.0
    if alpha_path:
        ta = nt.nodes.new('ShaderNodeTexImage')
        ta.image = bpy.data.images.load(alpha_path)
        ta.image.colorspace_settings.name = 'Non-Color'
        ta.interpolation = 'Linear'
        tp = nt.nodes.new('ShaderNodeBsdfTransparent')
        mx = nt.nodes.new('ShaderNodeMixShader')
        nt.links.new(ta.outputs['Color'], mx.inputs[0])
        nt.links.new(tp.outputs[0], mx.inputs[1])
        nt.links.new(em.outputs[0], mx.inputs[2])
        nt.links.new(mx.outputs[0], out.inputs['Surface'])
    else:
        nt.links.new(em.outputs[0], out.inputs['Surface'])
    return m


def grid_mesh(name, verts, uvs, valid_quad, mat):
    h, w = valid_quad.shape[0] + 1, valid_quad.shape[1] + 1
    qj, qi = np.nonzero(valid_quad)
    a = qj * w + qi
    quads = np.stack([a + w, a + w + 1, a + 1, a], 1)      # 반시계 (카메라 쪽을 향함)
    used = np.unique(quads)
    remap = -np.ones(h * w, np.int64)
    remap[used] = np.arange(used.size)
    quads = remap[quads]
    v = verts.reshape(-1, 3)[used]
    uv = uvs.reshape(-1, 2)[used]
    me = bpy.data.meshes.new(name)
    me.vertices.add(v.shape[0])
    me.vertices.foreach_set('co', v.astype(np.float32).ravel())
    nq = quads.shape[0]
    me.loops.add(nq * 4)
    me.loops.foreach_set('vertex_index', quads.ravel().astype(np.int32))
    me.polygons.add(nq)
    me.polygons.foreach_set('loop_start', (np.arange(nq) * 4).astype(np.int32))
    me.update(calc_edges=True)
    uvl = me.uv_layers.new(name='UV')
    uvl.data.foreach_set('uv', uv[quads.ravel()].astype(np.float32).ravel())
    me.validate()
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(mat)
    COL.objects.link(ob)
    return ob


# ---- 건물·땅 메쉬
dep = np.where(R, 1.0 / np.maximum(inv, 1e-6), 0.0)
verts = org[None, None, :] + dirs * dep[..., None]
jj, ii = np.mgrid[0:H, 0:W]
uvs = np.stack([(ii + 0.5) / W, 1 - (jj + 0.5) / H], -1)
q = R[:-1, :-1] & R[:-1, 1:] & R[1:, :-1] & R[1:, 1:]
d4 = np.stack([dep[:-1, :-1], dep[:-1, 1:], dep[1:, :-1], dep[1:, 1:]], 0)
ratio = d4.max(0) / np.maximum(d4.min(0), 1e-6)
q_all = q.copy()
q &= ratio < TEAR
pm = emit_mat('photo', f'{S}/proj/tex_photo.png', f'{S}/proj/tex_alpha.png')
grid_mesh('photo_mesh', verts, uvs, q, pm)
# 뒤쪽 보조 층 (찢어진 틈 뒤를 채움, 찢지 않음)
if BACK:
    invb = np.load(f'{S}/proj/invdepth_back.npy').astype(np.float64)
    depb = np.where(R, 1.0 / np.maximum(invb, 1e-6), 0.0)
    grid_mesh('photo_back', org[None, None, :] + dirs * depb[..., None], uvs, q_all, pm)
# ---- 하늘판 (사진 카메라 앞 1500 m, 테두리 밖은 가장자리 색 연장)
o, qrot, lens, shift, asp = cam_basis(P)
A = PW * asp / PH
Dsk = 1500.0
k = 1.6
corners = []
for u, v in ((-k, -k), (1 + k, -k), (1 + k, 1 + k), (-k, 1 + k)):
    x = (u - 0.5) * 36.0
    y = (0.5 - v) * (36.0 / A) + shift * 36.0
    dloc = Vector((x, y, -lens)) * (Dsk / lens)
    corners.append((o + qrot @ dloc, (u, 1 - v)))
me = bpy.data.meshes.new('sky')
me.from_pydata([c[0] for c in corners], [], [(0, 1, 2, 3)])
uvl = me.uv_layers.new(name='UV')
for li, lp in enumerate(me.loops):
    uvl.data[li].uv = corners[lp.vertex_index][1]
sk = bpy.data.objects.new('sky', me)
sk.data.materials.append(emit_mat('sky', f'{S}/proj/tex_sky.png'))
COL.objects.link(sk)

sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = int(os.environ.get('SPP', '3'))
sc.cycles.use_adaptive_sampling = False
sc.cycles.max_bounces = 0
sc.cycles.use_denoising = False
sc.cycles.pixel_filter_type = 'BLACKMAN_HARRIS'
sc.cycles.filter_width = 1.2
sc.view_settings.view_transform = 'Standard'
sc.view_settings.look = 'None'
sc.view_settings.exposure = 0.0
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.compression = 0
sc.cycles.debug_use_spatial_splits = False
sc.render.use_persistent_data = True
world = bpy.data.worlds.new('w')
sc.world = world


def make_cam(p, res, pixel_aspect_y=1.0, dof=None, pixel_aspect_x=1.0):
    o_, q_, lens_, shift_, _ = cam_basis(p)
    cam = bpy.data.cameras.get('cam') or bpy.data.cameras.new('cam')
    cam.sensor_fit = 'HORIZONTAL'
    cam.sensor_width = 36
    cam.lens = lens_
    cam.shift_y = shift_
    cam.clip_start = 0.1
    cam.clip_end = 5000
    if dof:
        cam.dof.use_dof = True
        cam.dof.focus_distance, cam.dof.aperture_fstop = dof
    else:
        cam.dof.use_dof = False
    co = bpy.data.objects.get('cam')
    if co is None:
        co = bpy.data.objects.new('cam', cam)
        COL.objects.link(co)
    co.location = o_
    co.rotation_euler = q_.to_euler()
    sc.camera = co
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.pixel_aspect_x, sc.render.pixel_aspect_y = pixel_aspect_x, pixel_aspect_y
    return co


def render(path):
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


if mode == 'check':
    # 원래 사진 카메라 그대로 (세로로 눌린 사진 비율까지 재현)
    if P[8] >= 1:
        make_cam(P, (PW, PH), pixel_aspect_x=P[8])
    else:
        make_cam(P, (PW, PH), pixel_aspect_y=1.0 / P[8])
    render(argv[2])
elif mode == 'free':
    # 사진 카메라 기준 상대 이동: right,up,fwd(m), dyaw,dpitch(도), hfov(도), shift
    r_, u_, f_, dyaw, dpit, hf, shf = (float(v) for v in argv[3].split(','))
    Wd, Hd = int(argv[4]), int(argv[5])
    o_, q_, _, _, _ = cam_basis(P)
    Rm = q_.to_matrix()
    pos = o_ + Rm @ Vector((r_, u_, -f_))
    p2 = [pos.x, pos.y, pos.z, P[3] + math.radians(dyaw), P[4] + math.radians(dpit), 0.0, math.radians(hf), shf, 1.0]
    make_cam(p2, (Wd, Hd))
    render(argv[2])

# ---- 컷: 사진 카메라 기준 (오른쪽 m, 위 m, 앞 m, 좌우 각도°, 세로 중심 각도°, 가로 화각°)
# 사진이 덮는 범위: 가로 -23.8°~+32.8° (왼쪽 꽃 그림 제외), 세로 -1.9°~+18.8°
SHOTS = {
    'wide':     [(0.0, (-2.0, 0.0, 0.0, -2.0, 8.4, 42.0)), (1.0, (2.0, 0.0, 3.0, 11.0, 8.5, 42.0))],
    'bwing':    [(0.0, (-2.0, 0.0, 6.0, 15.0, 9.0, 27.0)), (1.0, (2.0, 0.0, 6.0, 19.0, 9.0, 27.0))],
    'cylinder': [(0.0, (0.0, 0.0, 4.0, -9.5, 8.0, 27.0)), (1.0, (0.6, 0.8, 9.0, -8.5, 8.2, 25.0))],
    'entrance': [(0.0, (0.0, 0.0, 6.0, 12.0, 4.4, 19.0)), (1.0, (0.0, 0.0, 12.0, 12.0, 4.4, 17.0))],
    'sign':     [(0.0, (0.0, 0.0, 6.0, 28.5, 12.5, 12.0)), (1.0, (0.8, 0.0, 9.0, 29.2, 12.7, 11.0))],
    'outro':    [(0.0, (0.0, 0.0, 8.0, 4.5, 8.6, 38.0)), (1.0, (0.0, 0.0, -1.0, 4.5, 8.4, 45.0))],
}
DUR = {'wide': 6.0, 'bwing': 5.0, 'cylinder': 5.0, 'entrance': 4.5, 'sign': 4.5, 'outro': 6.0}


def shot_cam_params(name, t):
    ks = SHOTS[name]
    e = t * t * (3 - 2 * t) * 0.35 + t * 0.65
    a = [ks[0][1][i] + (ks[1][1][i] - ks[0][1][i]) * e for i in range(6)]
    r_, u_, f_, yaw_d, vc_d, hf = a
    o_, q_, _, _, _ = cam_basis(P)
    Rm = q_.to_matrix()
    pos = o_ + Rm @ Vector((r_, u_, -f_))
    lens_ = 18 / math.tan(math.radians(hf) / 2)
    shift_ = math.tan(math.radians(vc_d) - P[4]) * lens_ / 36.0
    return [pos.x, pos.y, pos.z, P[3] - math.radians(yaw_d), P[4], 0.0, math.radians(hf), shift_, 1.0]


if mode == 'shot':
    name, outd, Wd, Hd = argv[2], argv[3], int(argv[4]), int(argv[5])
    os.makedirs(outd, exist_ok=True)
    if len(argv) > 6 and not argv[6].endswith('.blend'):
        make_cam(shot_cam_params(name, float(argv[6])), (Wd, Hd))
        render(os.path.join(outd, f'{name}_still.png'))
    else:
        fps = int(os.environ.get('FPS', '24'))
        nfr = int(round(DUR[name] * fps))
        for fi in range(nfr):
            outp = os.path.join(outd, f'{name}_{fi:04d}.png')
            if os.path.exists(outp):
                continue
            make_cam(shot_cam_params(name, fi / (nfr - 1)), (Wd, Hd))
            render(outp)
if mode == 'anim':
    # 카메라를 프레임마다 키프레임으로 넣고 애니메이션 렌더 (장면을 한 번만 올려서 빠름)
    outd, Wd, Hd = argv[2], int(argv[3]), int(argv[4])
    names = argv[5].split(',')
    fps = int(os.environ.get('FPS', '24'))
    os.makedirs(outd, exist_ok=True)
    co = make_cam(shot_cam_params(names[0], 0), (Wd, Hd))
    cam = co.data
    sc.render.fps = fps
    for name in names:
        co.animation_data_clear()
        cam.animation_data_clear()
        nfr = int(round(DUR[name] * fps))
        for fi in range(nfr):
            o_, q_, lens_, shift_, _ = cam_basis(shot_cam_params(name, fi / (nfr - 1)))
            co.location, co.rotation_euler = o_, q_.to_euler()
            cam.lens, cam.shift_y = lens_, shift_
            for ob_, path in ((co, 'location'), (co, 'rotation_euler'), (cam, 'lens'), (cam, 'shift_y')):
                ob_.keyframe_insert(path, frame=fi + 1)
        sc.frame_start, sc.frame_end = 1, nfr
        sc.render.filepath = os.path.join(outd, f'{name}_')
        bpy.ops.render.render(animation=True)
        print('shot done', name, nfr, flush=True)
if len(argv) > 6 and argv[6].endswith('.blend'):
    bpy.ops.wm.save_as_mainfile(filepath=argv[6])
