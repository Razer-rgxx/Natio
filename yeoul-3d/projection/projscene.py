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
ENTR = os.environ.get('ENTR', '0') == '1'          # 현관 층 분리(entrance.py 결과) 사용
inv = np.load(f'{S}/proj/invdepth_e.npy' if ENTR else f'{S}/proj/invdepth.npy').astype(np.float64)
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


# TINT='r,g,b' (선형 곱), TGAMMA=감마: 노을 장면에서 낮 사진을 저녁빛으로
_TINT = os.environ.get('TINT')
_TGAMMA = float(os.environ.get('TGAMMA', '1.0'))


def tint(nt, col):
    if _TINT:
        mm = nt.nodes.new('ShaderNodeMix')
        mm.data_type = 'RGBA'
        mm.blend_type = 'MULTIPLY'
        mm.inputs['Factor'].default_value = 1.0
        nt.links.new(col, mm.inputs['A'])
        mm.inputs['B'].default_value = tuple(float(v) for v in _TINT.split(',')) + (1.0,)
        col = mm.outputs['Result']
    if _TGAMMA != 1.0:
        g = nt.nodes.new('ShaderNodeGamma')
        g.inputs['Gamma'].default_value = _TGAMMA
        nt.links.new(col, g.inputs['Color'])
        col = g.outputs['Color']
    return col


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
    col = tx.outputs['Color']
    if alpha_path:      # 사진 재질만 (하늘 제외): 노을빛 색조
        col = tint(nt, col)
    nt.links.new(col, em.inputs['Color'])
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
if ENTR:
    # 현관 앞 물체(캐노피·기둥·난간·나무)는 뒤 벽과 찢고, 그 뒤에 지운 사진을 입힌 벽판을 둔다
    fr = np.load(f'{S}/proj/front_e.npy')
    bk = np.load(f'{S}/proj/back_e.npy')
    f4 = np.stack([fr[:-1, :-1], fr[:-1, 1:], fr[1:, :-1], fr[1:, 1:]], 0)
    b4 = bk[:-1, :-1] & bk[:-1, 1:] & bk[1:, :-1] & bk[1:, 1:]
    q &= ~((f4.min(0) != f4.max(0)) & (ratio > 1.015) & b4)
T8 = '8' if os.environ.get('TEX8', '0') == '1' else ''   # 현관 주변 16배 AI 확대를 넣은 8배 텍스처 (tex8.py)
ALPHA = os.environ.get('ALPHATEX', f'{S}/proj/tex_alpha.png')   # 노을: tex_alpha_gold.png (gold_alpha.py)
pm = emit_mat('photo', f'{S}/proj/tex_photo{T8}.png', ALPHA)
grid_mesh('photo_mesh', verts, uvs, q, pm)
if ENTR:
    invb = np.load(f'{S}/proj/invdepth_back_e.npy').astype(np.float64)
    depb = np.where(bk, 1.0 / np.maximum(invb, 1e-9), 0.0)
    grid_mesh('photo_back_e', org[None, None, :] + dirs * depb[..., None], uvs, b4,
              emit_mat('back_e', f'{S}/proj/tex_back_e{T8}.png', ALPHA))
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
sk.data.materials.append(emit_mat('sky', os.environ.get('SKYTEX', f'{S}/proj/tex_sky.png')))   # SKYTEX: 노을 하늘 등
COL.objects.link(sk)



def turf_plane(name='turf', xr=(-8.0, 70.0), yr=(-62.0, 1.1), rows=slice(408, 420), z=0.004, gain=1.0, step=1.0):
    """가까운 운동장 바닥: 사진은 바닥 몇 줄이 수십 m를 덮어 다가가면 줄무늬가 된다.
    사진보다 크게 늘어나 보이는 곳은 사진 잔디 색(열마다 측정)에 잔결만 얹은 바닥으로 덮고,
    나머지는 투명하게 해 원래 사진 바닥이 보이게 한다."""
    im_ = bpy.data.images.load(f'{S}/school/main_img.png')
    px_ = np.empty(im_.size[0] * im_.size[1] * 4, np.float32)
    im_.pixels.foreach_get(px_)                          # sRGB 값 그대로, 아래 줄부터
    ph_ = px_.reshape(im_.size[1], im_.size[0], 4)[::-1, :, :3].astype(np.float64)
    bpy.data.images.remove(im_)
    ov_ = np.load(f'{S}/proj/mask_overlay.npy')
    colc = np.zeros((PW, 3))
    good = np.zeros(PW, bool)
    for x in range(PW):
        m_ = ~ov_[rows, x]
        if m_.sum() >= 4:
            colc[x] = np.median(ph_[rows, x][m_], 0)
            good[x] = True
    for c in range(3):
        colc[:, c] = np.interp(np.arange(PW), np.nonzero(good)[0], colc[good, c])
    k_ = np.exp(-0.5 * (np.arange(-90, 91) / 30.0) ** 2)
    k_ /= k_.sum()
    colc = np.stack([np.convolve(np.pad(colc[:, c], 90, mode='edge'), k_, 'valid') for c in range(3)], 1)
    lin = np.where(colc <= 0.04045, colc / 12.92, ((colc + 0.055) / 1.055) ** 2.4)
    f_px = (PW / 2) / math.tan(P[6] / 2)
    xs = np.arange(xr[0], xr[1] + 1e-3, step)
    ys = np.arange(yr[0], yr[1] + 1e-3, step)
    gx, gy = np.meshgrid(xs, ys)
    ang = P[3] - np.arctan2(gy - P[1], gx - P[0])
    col = np.clip(PW / 2 + f_px * np.tan(np.clip(ang, -1.4, 1.4)), 0, PW - 1)
    vc = lin[np.round(col).astype(int)]
    ny, nx = gx.shape
    vc = vc * gain
    verts = np.stack([gx, gy, np.full_like(gx, z)], -1).reshape(-1, 3)
    a_ = (np.arange(ny - 1)[:, None] * nx + np.arange(nx - 1)[None, :]).ravel()
    quads = np.stack([a_, a_ + 1, a_ + nx + 1, a_ + nx], 1)
    me_ = bpy.data.meshes.new(name)
    me_.from_pydata(verts.tolist(), [], quads.tolist())
    ca = me_.color_attributes.new('col', 'FLOAT_COLOR', 'POINT')
    ca.data.foreach_set('color', np.concatenate([vc.reshape(-1, 3), np.ones((vc.size // 3, 1))], 1).astype(np.float32).ravel())
    m = bpy.data.materials.new(name)
    if m.node_tree is None:
        m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N = nt.nodes.new
    L = nt.links.new
    out = N('ShaderNodeOutputMaterial')
    attr = N('ShaderNodeVertexColor')
    attr.layer_name = 'col'
    tc = N('ShaderNodeTexCoord')
    mul = attr.outputs['Color']
    for scale, amp, det in ((0.4, 0.07, 3.0), (6.0, 0.06, 2.0), (38.0, 0.10, 1.0)):
        nz = N('ShaderNodeTexNoise')
        nz.inputs['Scale'].default_value = scale
        nz.inputs['Detail'].default_value = det
        L(tc.outputs['Object'], nz.inputs['Vector'])
        mr = N('ShaderNodeMapRange')
        mr.inputs['To Min'].default_value = 1 - amp
        mr.inputs['To Max'].default_value = 1 + amp
        mr.inputs['From Min'].default_value = 0.3
        mr.inputs['From Max'].default_value = 0.7
        L(nz.outputs['Fac'], mr.inputs['Value'])
        mm = N('ShaderNodeMix')
        mm.data_type = 'RGBA'
        mm.blend_type = 'MULTIPLY'
        mm.inputs['Factor'].default_value = 1.0
        L(mul, mm.inputs['A'])
        L(mr.outputs['Result'], mm.inputs['B'])
        mul = mm.outputs['Result']
    em = N('ShaderNodeEmission')
    L(tint(nt, mul), em.inputs['Color'])
    # 사진 카메라에서의 거리 / 지금 카메라에서의 거리 = 사진 바닥이 늘어나는 정도.
    # 1.12배까지는 사진 그대로, 1.4배를 넘으면 잔디 바닥으로
    cd = N('ShaderNodeCameraData')
    dR = N('ShaderNodeVectorMath')
    dR.operation = 'DISTANCE'
    dR.inputs[1].default_value = (P[0], P[1], z)
    L(tc.outputs['Object'], dR.inputs[0])
    rat = N('ShaderNodeMath')
    rat.operation = 'DIVIDE'
    L(dR.outputs['Value'], rat.inputs[0])
    L(cd.outputs['View Distance'], rat.inputs[1])
    fade = N('ShaderNodeMapRange')
    fade.interpolation_type = 'SMOOTHERSTEP'
    fade.inputs['From Min'].default_value = float(os.environ.get('TURF_R0', '1.12'))
    fade.inputs['From Max'].default_value = float(os.environ.get('TURF_R1', '1.4'))
    fade.inputs['To Min'].default_value = 0.0
    fade.inputs['To Max'].default_value = 1.0
    L(rat.outputs['Value'], fade.inputs['Value'])
    # 사진에 안 찍힌 가까운 바닥(사진 카메라에서 약 33 m 안쪽)은 늘 잔디로 덮는다 (높이 날 때 흰 바닥 방지)
    near = N('ShaderNodeMapRange')
    near.inputs['From Min'].default_value = 33.0
    near.inputs['From Max'].default_value = 40.0
    near.inputs['To Min'].default_value = 1.0
    near.inputs['To Max'].default_value = 0.0
    L(dR.outputs['Value'], near.inputs['Value'])
    amax = N('ShaderNodeMath')
    amax.operation = 'MAXIMUM'
    L(fade.outputs['Result'], amax.inputs[0])
    L(near.outputs['Result'], amax.inputs[1])
    tp = N('ShaderNodeBsdfTransparent')
    mx = N('ShaderNodeMixShader')
    L(amax.outputs['Value'], mx.inputs[0])
    L(tp.outputs[0], mx.inputs[1])
    L(em.outputs[0], mx.inputs[2])
    L(mx.outputs[0], out.inputs['Surface'])
    ob_ = bpy.data.objects.new(name, me_)
    ob_.data.materials.append(m)
    COL.objects.link(ob_)


if os.environ.get('TURF', '1' if ENTR else '0') == '1':
    turf_plane()
    # 울타리와 현관 단 사이 화단 바닥 (사진에선 울타리·생울타리 뒤라 안 보이는 곳이 길게 늘어남)
    turf_plane('bed', xr=(-5.5, 46.0), yr=(1.2, 5.45), rows=slice(391, 397), z=0.012, gain=0.8, step=0.25)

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
DUR = {'wide': 6.0, 'bwing': 5.0, 'cylinder': 5.0, 'entrance': 4.5, 'sign': 4.5, 'outro': 6.0, 'enter': 7.6, 'enter4': 4.0, 'walkin': 8.75, 'leave': 12.75, 'gradzoom': 15.8, 'swing': 15.8, 'gradout': 20.0}


# ---- 경로 컷: 월드 좌표로 움직이는 카메라 (현관으로 들어가기)
from scipy.interpolate import PchipInterpolator as _Pchip
_DOOR_PX = (908, 368)                         # 현관 왼쪽 칸 유리문 (사진 좌표)
_dv = dirs[_DOOR_PX[1], _DOOR_PX[0]]
DOOR = org + _dv * ((9.7 - org[1]) / _dv[1])
_ray = DOOR - org
# 경로 설정: s = 사진 카메라(0) → 현관문(1) 사이 비율 (울타리 s≈0.87, 기둥 줄 s≈0.94)
#  - enter : 7.6초. 0~6초 낮게 접근(사진 해상도가 버티는 절반 거리까지) → 6~7초 가속해 문 안으로 → 어둠
#  - enter4: 4초. 20초 영상 첫 컷용. 처음부터 날아가는 속도로 출발, 살짝 기울며(뱅킹) 돌진
def _sec(keys, T=20.0):
    return ([k / T for k, _ in keys], [v for _, v in keys])


_P = {
    'enter': dict(T=7.6, s=([0, .10, .45, .789, .859, .921, 1.0], [0, .035, .30, .58, .80, .985, .99]),
                  yaw=([0, .5, 1.0], [5.0, 12.0, 12.0]), vc=([0, .5, .789, 1.0], [8.2, 6.0, 5.0, 4.0]),
                  hf=([0, .5, .789, .921, 1.0], [42.0, 46.0, 52.0, 72.0, 75.0]),
                  roll=([0, 1.0], [0.0, 0.0]), w=(0.55, 0.35)),
    'enter4': dict(T=4.0, s=([0, .2, .68, .84, .93, 1.0], [0, .17, .62, .86, .975, .99]),
                   yaw=([0, .45, 1.0], [5.0, 12.0, 12.0]), vc=([0, .45, .68, 1.0], [8.0, 6.0, 5.0, 4.0]),
                   hf=([0, .45, .68, .84, .93, 1.0], [44.0, 48.0, 52.0, 56.0, 70.0, 75.0]),
                   roll=([0, .3, .62, .86, 1.0], [0.0, 1.6, 0.5, -0.8, 0.0]), w=(0.5, 0.35)),
    # 졸업식 20초: 아침에 현관 쪽으로 걸어가듯 다가가고(walkin), 같은 자리에서 노을로 바뀐 뒤 천천히 멀어짐(leave)
    # 끝 0.75초(walkin)와 처음 0.75초(leave)는 멈춘 채 같은 자세: 그동안 낮→노을로 디졸브
    'walkin': dict(T=8.75, s=([0, .0914, .457, .823, .914, 1.0], [0, .012, .15, .288, .30, .30]),
                   yaw=([0, .457, .914, 1.0], [5.0, 8.5, 11.0, 11.0]),
                   vc=([0, .457, .914, 1.0], [8.2, 7.3, 6.5, 6.5]),
                   hf=([0, .914, 1.0], [44.0, 40.0, 40.0]), roll=([0, 1.0], [0.0, 0.0]), w=(2.0, 1.0)),
    'leave': dict(T=12.75, s=([0, .0588, .115, .388, .6424, .7176, 1.0], [.30, .30, .296, .17, .012, 0, 0]),
                  yaw=([0, .0588, .388, .7176, 1.0], [11.0, 11.0, 8.0, 4.4, 4.0]),
                  vc=([0, .0588, .7176, 1.0], [6.5, 6.5, 8.4, 8.4]),
                  hf=([0, .0588, .7176, 1.0], [40.0, 40.0, 46.0, 46.6]), roll=([0, 1.0], [0.0, 0.0]), w=(2.0, 1.0)),
    # 졸업식 20초 (확대 연출): 아침 전경에서 13초 동안 현관 쪽으로 다가가며 화각도 좁혀(44°→37°) 확대,
    # 깨끗하게 보이는 s≈0.32까지만 천천히. 교가 절정 직후 문 안으로 한 번에 돌진(빠르게 지나가 빈틈이 안 보임).
    # 시간 키는 초/15.8
    'gradzoom': dict(T=15.8, s=([0.0, 0.0633, 0.443, 0.7722, 0.8228, 0.8734, 0.9051, 0.9335, 1.0], [0, 0.005, 0.15, 0.285, 0.32, 0.6, 0.86, 0.975, 0.99]),
                     yaw=([0.0, 0.443, 0.8228, 1.0], [5.0, 8.8, 11.5, 12.0]),
                     vc=([0.0, 0.443, 0.8228, 0.9051, 1.0], [8.2, 7.2, 6.3, 5.0, 4.0]),
                     hf=([0.0, 0.8228, 0.8734, 0.9051, 0.9335, 1.0], [44.0, 37.0, 50.0, 60.0, 72.0, 75.0]),
                     roll=([0, 1.0], [0.0, 0.0]), w=(0.7975, 0.1013)),
    # 졸업식 20초 (빠져나오기): gradzoom 을 거꾸로. 현관문 안 어둠에서 시작해 캐노피·기둥·울타리를 지나
    # 한 번에 빠져나오고(0~3초), 천천히 멀어지며 화각도 넓혀(37°→44°) 학교 전경으로. 교가 절정 즈음 거의 멈추고,
    # 15.6초부터는 문구가 학교 위에 뜨는 동안 아주 조금 더 멀어진다(화각 46°). 시간 키는 초.
    'gradout': dict(T=20.0,
                    s=_sec([(0.0, 0.99), (1.0, 0.975), (1.45, 0.86), (1.95, 0.6), (2.75, 0.32), (3.55, 0.285),
                            (8.8, 0.15), (14.6, 0.005), (15.6, 0.0), (20.0, 0.0)]),
                    yaw=_sec([(0.0, 12.0), (2.8, 11.5), (8.8, 8.8), (15.6, 5.0), (20.0, 4.8)]),
                    vc=_sec([(0.0, 4.0), (1.5, 5.0), (2.8, 6.3), (8.8, 7.2), (15.6, 8.2), (20.0, 8.4)]),
                    hf=_sec([(0.0, 75.0), (1.05, 72.0), (1.5, 60.0), (2.0, 50.0), (2.8, 37.0), (15.6, 44.0), (20.0, 46.0)]),
                    roll=([0, 1.0], [0.0, 0.0]), w=(3.2 / 20.0, -1.6 / 20.0)),   # 처음 1.6초는 문을 보고, 3.2초까지 풀림
}
_PI = {k: {kk: (_Pchip(*v) if kk in ('s', 'yaw', 'vc', 'hf', 'roll') else v) for kk, v in c.items()}
       for k, c in _P.items()}
PATHS = {k: c['T'] for k, c in _P.items()}


def path_cam_params(name, t):
    c = _PI[name]
    s_ = float(c['s'](t))
    pos = org + _ray * s_
    pos[2] = org[2] + _ray[2] * s_ ** 2.5          # 접근하는 동안은 낮게, 마지막에 문 높이로
    to = DOOR - pos
    yaw_D = math.degrees(P[3] - math.atan2(to[1], to[0]))
    el_D = math.degrees(math.atan2(to[2], math.hypot(to[0], to[1])))
    w0, wd = c['w']
    w = min(max((t - w0) / wd, 0.0), 1.0)
    w = w * w * (3 - 2 * w)
    yaw_d = (1 - w) * float(c['yaw'](t)) + w * yaw_D
    vc_d = (1 - w) * float(c['vc'](t)) + w * (el_D + 0.5)
    hf = float(c['hf'](t))
    lens_ = 18 / math.tan(math.radians(hf) / 2)
    shift_ = math.tan(math.radians(vc_d) - P[4]) * lens_ / 36.0
    return [pos[0], pos[1], pos[2], P[3] - math.radians(yaw_d), P[4], math.radians(float(c['roll'](t))),
            math.radians(hf), shift_, 1.0]



# ---------------------------------------------------------------------------
# 거미줄 스윙 (1인칭): 지붕에 줄을 쏘고, 떨어졌다가 앞으로 휙 올라가기를 몇 번,
# 마지막엔 현관 캐노피에 줄을 걸고 문 안으로 돌진. 사진 한 장 장면이라 카메라는
# 원래 사진 위치 앞쪽(문까지 거리의 30% 안, 좌우 ±3 m, 높이 1~9 m)에서만 크게 움직인다.
# 시간 키는 초. s=문 쪽으로 간 비율, lat=오른쪽(m), z=높이(m), yaw=오른쪽으로 돌린 각(°),
# pitch=올려다본 각(°), roll=기울기(°), hf=가로 화각(°)
def _anchor(px, py):
    return org + dirs[py, px] / inv[py, px]


SW_ANCH = {'stair': _anchor(790, 75), 'roofR': _anchor(1150, 25), 'mid': _anchor(920, 45),
           'red': _anchor(530, 140), 'wingR': _anchor(1250, 60),
           'canopy': _anchor(int(os.environ.get('CAN_X', '930')), int(os.environ.get('CAN_Y', '322')))}
SWING_T = 15.8
# 스윙 한 번 = 진자 반 주기: 바닥에서 가장 빠르고 꼭대기에서 잠깐 멈춘다.
# (시작, 끝, 손, 기준점, 시작 높이, 바닥 높이, 끝 높이, s 시작, s 끝, 좌우 시작, 좌우 끝, 기울기)
SWINGS = [(0.60, 2.80, 'L', 'stair', 3.0, 1.2, 6.0, 0.000, 0.060, 0.0, -2.5, 10.0),
          (2.80, 5.00, 'R', 'roofR', 6.0, 1.4, 7.0, 0.060, 0.120, -2.5, 2.5, -11.0),
          (5.00, 7.20, 'L', 'red', 7.0, 1.5, 7.5, 0.120, 0.180, 2.5, -2.0, 11.0),
          (7.20, 9.80, 'R', 'wingR', 7.5, 1.4, 9.5, 0.180, 0.265, -2.0, 0.5, -12.0)]


def _swing_keys():
    th0 = math.radians(60)
    K = {k: [] for k in ('s', 'lat', 'z', 'pitch', 'roll', 'hf')}
    K['s'] += [(0.0, 0.0)]; K['lat'] += [(0.0, 0.0)]; K['z'] += [(0.0, 3.0)]
    K['pitch'] += [(0.0, 8.0)]; K['roll'] += [(0.0, 0.0)]; K['hf'] += [(0.0, 46.0)]
    for (ta, tb, hand, key, za, zb, ze, sa, sb, la, lb, rl) in SWINGS:
        for i in range(0 if ta == SWINGS[0][0] else 1, 21):
            u = i / 20
            th = -th0 * math.cos(math.pi * u)
            pr = (math.sin(th) + math.sin(th0)) / (2 * math.sin(th0))     # 앞으로 간 정도 (바닥에서 가장 빠름)
            pr = 0.8 * pr + 0.2 * u
            h = (1 - math.cos(th)) / (1 - math.cos(th0))                  # 바닥 0, 양 끝 1
            z = zb + h * ((za if u < 0.5 else ze) - zb)
            t = ta + u * (tb - ta)
            K['s'].append((t, sa + pr * (sb - sa)))
            K['lat'].append((t, la + pr * (lb - la)))
            K['z'].append((t, z))
            K['pitch'].append((t, 9.0 - 6.0 * math.sin(math.pi * u)))     # 꼭대기에선 앞을, 바닥에선 조금 아래로
            K['roll'].append((t, rl * math.sin(math.pi * u)))
            K['hf'].append((t, 46.0 + 6.0 * math.sin(math.pi * u)))
    # 꼭대기에서 떠 있기 (교가 절정) → 캐노피에 줄 걸고 문 안으로
    K['s'] += [(11.2, 0.285), (12.6, 0.30), (13.5, 0.55), (14.0, 0.80), (14.45, 0.97), (15.0, 0.985), (15.8, 0.99)]
    K['lat'] += [(11.2, 0.0), (12.6, -0.5), (14.0, -0.1), (15.8, 0.0)]
    K['z'] += [(10.8, 9.8), (12.6, 8.2), (13.5, 4.2), (14.0, 2.6), (14.45, 2.0), (15.8, 1.97)]
    K['pitch'] += [(10.8, 7.0), (12.6, 4.0)]
    K['roll'] += [(12.6, 0.0), (13.6, -5.0), (14.45, 0.0), (15.8, 0.0)]
    K['hf'] += [(10.8, 44.0), (12.6, 42.0), (13.8, 56.0), (14.45, 70.0), (15.8, 75.0)]
    K['yaw'] = [(0, 6.0), (2.8, 4.5), (5.0, 7.5), (7.2, 7.0), (9.8, 10.0), (12.6, 11.0), (15.8, 12.0)]
    return K


SW = _swing_keys()
# 줄: (쏘기 시작, 닿음, 놓음, 손, 기준점). 꼭대기 직전에 놓고 바로 다음 줄을 쏜다
WEBS = [(ta - 0.15, ta, tb - 0.08, hand, key) for (ta, tb, hand, key, *_r) in SWINGS] + \
       [(12.45, 12.60, 14.55, 'R', 'canopy')]
_SWI = {k: _Pchip([a for a, _ in v], [b for _, b in v]) for k, v in SW.items()}
_hdir = (DOOR - org)[:2] / np.linalg.norm((DOOR - org)[:2])
_lat = np.array([_hdir[1], -_hdir[0]])


def swing_cam_params(t):
    sec = t * SWING_T
    g = {k: float(f(min(max(sec, f.x[0]), f.x[-1]))) for k, f in _SWI.items()}
    pos = org + (DOOR - org) * g['s']
    pos[:2] += _lat * g['lat']
    pos[2] = g['z']
    yaw_d, pit = g['yaw'], g['pitch']
    # 마지막 돌진: 시선을 문으로
    w = min(max((sec - 12.9) / 1.1, 0.0), 1.0)
    w = w * w * (3 - 2 * w)
    if w > 0:
        to = DOOR - pos
        yaw_D = math.degrees(P[3] - math.atan2(to[1], to[0]))
        pit_D = math.degrees(math.atan2(to[2], math.hypot(to[0], to[1]))) + 0.5
        yaw_d = (1 - w) * yaw_d + w * yaw_D
        pit = (1 - w) * pit + w * pit_D
    return [pos[0], pos[1], pos[2], P[3] - math.radians(yaw_d), math.radians(pit),
            math.radians(g['roll']), math.radians(g['hf']), 0.0, 1.0]


_web_ob = None


def web_update(t, frame=None):
    """줄(가는 원뿔)을 손 위치(화면 아래 밖)에서 기준점 쪽으로. 쏘는 동안은 길이가 늘어난다."""
    global _web_ob
    if _web_ob is None:
        import bmesh
        me_ = bpy.data.meshes.new('web')
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=False, segments=8, radius1=0.004, radius2=0.07, depth=1.0)
        bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, 0.5))       # 밑면이 원점, 끝이 z=1
        bm.to_mesh(me_)
        bm.free()
        m = bpy.data.materials.new('web')
        m.use_nodes = True
        nt = m.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        em = nt.nodes.new('ShaderNodeEmission')
        em.inputs['Color'].default_value = (0.86, 0.88, 0.92, 1)
        em.inputs['Strength'].default_value = 1.0
        out = nt.nodes.new('ShaderNodeOutputMaterial')
        nt.links.new(em.outputs[0], out.inputs['Surface'])
        me_.materials.append(m)
        _web_ob = bpy.data.objects.new('web', me_)
        _web_ob.rotation_mode = 'QUATERNION'
        COL.objects.link(_web_ob)
    sec = t * SWING_T
    o_, q_, _, _, _ = cam_basis(swing_cam_params(t))
    vis = None
    for t0, t1, t2, hand, key in WEBS:
        if t0 <= sec < t2:
            vis = (t0, t1, hand, SW_ANCH[key])
    if vis is None:
        _web_ob.scale = (0, 0, 0)
        _web_ob.location = o_
    else:
        t0, t1, hand, A = vis
        hl = Vector((0.26 if hand == 'R' else -0.26, -0.42, -0.45))     # 카메라 기준 (오른/왼손, 아래, 앞)
        H = o_ + q_.to_matrix() @ hl
        d = Vector(A) - H
        L = d.length
        f = min(max((sec - t0) / (t1 - t0), 0.0), 1.0)
        f = 1 - (1 - f) ** 2
        _web_ob.location = H
        _web_ob.rotation_quaternion = d.to_track_quat('Z', 'Y')
        _web_ob.scale = (max(f, 0.02), max(f, 0.02), max(L * f, 1e-3))
    if frame is not None:
        for path in ('location', 'rotation_quaternion', 'scale'):
            _web_ob.keyframe_insert(path, frame=frame)


def shot_cam_params(name, t):
    if name == 'swing':
        return swing_cam_params(t)
    if name in PATHS:
        return path_cam_params(name, t)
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
    mb = float(os.environ.get('MB', '0'))     # 모션 블러 셔터 (0 = 끔)
    if mb > 0:
        sc.render.use_motion_blur = True
        sc.render.motion_blur_shutter = mb
    for name in names:
        co.animation_data_clear()
        cam.animation_data_clear()
        nfr = int(round(DUR[name] * fps))
        for fi in range(nfr):
            o_, q_, lens_, shift_, _ = cam_basis(shot_cam_params(name, fi / (nfr - 1)))
            co.location, co.rotation_euler = o_, q_.to_euler('XYZ', co.rotation_euler)   # 오일러 각이 튀지 않게
            if name == 'swing':
                web_update(fi / (nfr - 1), fi + 1)
            cam.lens, cam.shift_y = lens_, shift_
            for ob_, path in ((co, 'location'), (co, 'rotation_euler'), (cam, 'lens'), (cam, 'shift_y')):
                ob_.keyframe_insert(path, frame=fi + 1)
        sc.frame_start, sc.frame_end = 1, nfr
        if os.environ.get('FRAMES'):                 # 일부 프레임만: FRAMES=a-b
            sc.frame_start, sc.frame_end = (int(v) for v in os.environ['FRAMES'].split('-'))
        sc.render.filepath = os.path.join(outd, f'{name}_')
        bpy.ops.render.render(animation=True)
        print('shot done', name, nfr, flush=True)
if len(argv) > 6 and argv[6].endswith('.blend'):
    bpy.ops.wm.save_as_mainfile(filepath=argv[6])
if mode == 'stills':
    # 한 번 장면을 올려 여러 시점 확인: stills NAME OUTDIR W H t1,t2,...
    name, outd, Wd, Hd = argv[2], argv[3], int(argv[4]), int(argv[5])
    os.makedirs(outd, exist_ok=True)
    for tv in argv[6].split(','):
        make_cam(shot_cam_params(name, float(tv)), (Wd, Hd))
        if name == 'swing':
            web_update(float(tv))
        render(os.path.join(outd, f'{name}_t{float(tv):.2f}.png'))
