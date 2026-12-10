"""사진 실루엣(하늘 분리 결과)에 모델 실루엣이 최대한 겹치도록 카메라를 최적화하고,
최적 카메라로 전체 해상도 깊이맵을 뽑는다.
python camfit.py -- school.blend S [fit|cast]"""
import sys, json, math, time
import bpy
import numpy as np
from mathutils import Vector, Quaternion

argv = sys.argv[sys.argv.index('--') + 1:]
blend, S, mode = argv[0], argv[1], argv[2]
bpy.ops.wm.open_mainfile(filepath=blend)
sc = bpy.context.scene
SKIP = ('leaf', 'trunk', 'bark', 'hedge', 'fence', 'goal_net', 'pole', 'solar', 'lamp_head', 'haze', 'pitch_line')
for ob in list(sc.objects):
    if ob.type == 'MESH' and any(k in ob.name for k in SKIP):
        bpy.data.objects.remove(ob)
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()

PW, PH = 1400, 420


def cam_basis(p):
    x, y, z, yaw, pitch, roll, hfov, shift, asp = p
    f = Vector((math.cos(pitch) * math.cos(yaw), math.cos(pitch) * math.sin(yaw), math.sin(pitch)))
    q = f.to_track_quat('-Z', 'Y') @ Quaternion((0, 0, 1), roll)
    return Vector((x, y, z)), q.to_matrix(), 18 / math.tan(hfov / 2), shift, asp


def rays(p, W, H):
    o, R, lens, shift, asp = cam_basis(p)
    A = PW * asp / PH                      # 사진 전체 화면비 (픽셀 비율 포함)
    i = (np.arange(W) + 0.5) / W
    j = (np.arange(H) + 0.5) / H
    xs = (i - 0.5) * 36.0
    ys = (0.5 - j) * (36.0 / A) + shift * 36.0
    X, Y = np.meshgrid(xs, ys)
    d = np.stack([X, Y, np.full_like(X, -lens)], -1)
    Rm = np.array(R)
    d = d @ Rm.T
    d /= np.linalg.norm(d, axis=-1, keepdims=True)
    return o, d


def cast(p, W, H, want_cls=False):
    o, d = rays(p, W, H)
    dep = np.full((H, W), np.inf, np.float32)
    cls = np.zeros((H, W), np.int16)
    nrm = np.zeros((H, W, 3), np.float32)
    names = {}
    for jj in range(H):
        for ii in range(W):
            hit, loc, n, idx, ob, _ = sc.ray_cast(dg, o, Vector(d[jj, ii]))
            if hit:
                dep[jj, ii] = (loc - o).length
                if want_cls:
                    cls[jj, ii] = names.setdefault(ob.name, len(names) + 1)
                    nrm[jj, ii] = n
    return dep, cls, nrm, names


fg = np.load(f'{S}/proj/mask_fg.npy')
over = np.load(f'{S}/proj/mask_overlay.npy') | np.load(f'{S}/proj/mask_text.npy')
FW, FH_ = 280, 84


def down(m):
    return m.reshape(FH_, PH // FH_, FW, PW // FW).mean(axis=(1, 3))


fg_s = down(fg.astype(np.float32))
valid = down((~over).astype(np.float32)) > 0.99
valid[int(FH_ * 0.93):, :] = False            # 바닥 줄은 어차피 다 건물/땅
valid[:, :int(FW * 245 / PW)] = False          # 꽃 그림 쪽 제외

cam0 = sc.objects['cam_photo']
o0 = cam0.location.copy()
fwd = cam0.matrix_world.to_3x3() @ Vector((0, 0, -1))
p0 = [o0.x, o0.y, o0.z, math.atan2(fwd.y, fwd.x), math.asin(fwd.z), 0.0,
      2 * math.atan(18 / cam0.data.lens), cam0.data.shift_y, 1.08]


# 사진 속 운동장(울타리 아래) 영역: 울타리 바닥선이 x=240 에서 y≈397, x=1370 에서 y≈401
yy_, xx_ = np.mgrid[0:PH, 0:PW]
turf_ph = (yy_ >= 397 + (xx_ - 240) * 4 / 1130.0) & (xx_ >= 240) & (xx_ <= 1370)
turf_s = down(turf_ph.astype(np.float32))
tvalid = np.zeros_like(valid)
tvalid[int(FH_ * 0.72):, int(FW * 245 / PW):int(FW * 1370 / PW)] = True
TURF_IDS = set()


def score(p, parts=False):
    dep, cls, _, names = cast(p, FW, FH_, True)
    m = np.isfinite(dep).astype(np.float32)
    inter = (np.minimum(m, fg_s) * valid).sum()
    union = (np.maximum(m, fg_s) * valid).sum()
    tid = [v for k, v in names.items() if 'turf' in k]
    mt = np.isin(cls, tid).astype(np.float32)
    ti = (np.minimum(mt, turf_s) * tvalid).sum()
    tu = (np.maximum(mt, turf_s) * tvalid).sum()
    s1, s2 = inter / union, ti / max(tu, 1e-6)
    return (s1, s2) if parts else 0.5 * (s1 + s2)


if mode == 'fit':
    from scipy.optimize import minimize
    t0 = time.time()
    print('start (sil, turf)', [round(v, 4) for v in score(p0, True)], flush=True)
    scale = np.array([3, 3, 1.0, 0.03, 0.02, 0.0, 0.05, 0.02, 0.04])
    best = [1.0, None]

    def f(u):
        p = list(np.array(p0) + u * scale)
        s = 1 - score(p)
        if s < best[0]:
            best[0], best[1] = s, p
        return s
    r = minimize(f, np.zeros(9), method='Powell', options={'maxfev': 700, 'xtol': 1e-3, 'ftol': 1e-4})
    p = best[1]
    print('best (sil, turf)', [round(v, 4) for v in score(p, True)], 'evals', r.nfev, round(time.time() - t0), 's', flush=True)
    json.dump({'p': [float(v) for v in p], 'p0': [float(v) for v in p0], 'iou': float(1 - best[0])}, open(f'{S}/proj/cam_best.json', 'w'), indent=1)
else:
    p = json.load(open(f'{S}/proj/cam_best.json'))['p'] if mode == 'cast' else p0
    dep, cls, nrm, names = cast(p, PW, PH, True)
    o, d = rays(p, PW, PH)
    np.savez_compressed(f'{S}/proj/cast_best.npz' if mode == 'cast' else f'{S}/proj/cast_p0.npz', depth=dep, cls=cls,
                        nrm=nrm, names=json.dumps(names), dirs=d.astype(np.float32), origin=np.array(o), p=np.array(p))
    print('cast saved', np.isfinite(dep).mean())
