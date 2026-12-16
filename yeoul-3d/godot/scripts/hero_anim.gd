class_name HeroAnim
extends Node3D
## hero.glb (뼈대 있는 주인공) 를 코드로 움직인다.
## 각 뼈의 회전은 '모델 기준 축'(X=오른쪽, Y=위, -Z=앞) 으로 주고, 쉬는 자세 기준으로 바꿔 넣는다.
## 앞으로 차는 다리 / 앞으로 드는 팔 = +X 회전, 무릎 굽힘 = -X, 상체 앞으로 숙임 = -X

var skel: Skeleton3D
var bones := {}          # 이름 → 번호
var rest_local := {}     # 번호 → Quaternion
var rest_global := {}    # 번호 → Quaternion
var cur := {}            # 번호 → 지금 회전 (부드럽게 섞기용)
var phase := 0.0
var step_cb: Callable    # 발 디딜 때 소리


func _ready() -> void:
	var hero: Node3D = load("res://assets/hero.glb").instantiate()
	add_child(hero)
	skel = hero.find_children("*", "Skeleton3D", true, false)[0]
	for mi in hero.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s) as BaseMaterial3D
			if src:
				var d := src.duplicate() as BaseMaterial3D
				d.roughness = clampf(src.roughness, 0.3, 0.95)
				if src.resource_name == "hero_skin":
					d.subsurf_scatter_enabled = true
					d.subsurf_scatter_strength = 0.35
				m.set_surface_override_material(s, d)
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i).replace("_R", ".R").replace("_L", ".L")
		bones[n] = i
		rest_local[i] = skel.get_bone_rest(i).basis.get_rotation_quaternion()
		rest_global[i] = skel.get_bone_global_rest(i).basis.get_rotation_quaternion()
		cur[i] = Quaternion.IDENTITY


func bone_world(name: String) -> Vector3:
	var i: int = bones.get(name, -1)
	if i < 0:
		return global_position + Vector3.UP * 1.3
	return skel.global_transform * skel.get_bone_global_pose(i).origin


func _q(p: float, y := 0.0, r := 0.0) -> Quaternion:
	return Quaternion(Vector3.UP, y) * Quaternion(Vector3.RIGHT, p) * Quaternion(Vector3.BACK, r)


## 목표 자세(모델 축 회전)를 뼈에 섞어 넣는다
func _apply_pose(pose: Dictionary, dt: float, speed := 14.0) -> void:
	var k := 1.0 - exp(-dt * speed)
	for n in bones:
		var i: int = bones[n]
		var want: Quaternion = pose.get(n, Quaternion.IDENTITY)
		cur[i] = (cur[i] as Quaternion).slerp(want, k)
		var g: Quaternion = rest_global[i]
		var local: Quaternion = rest_local[i] * (g.inverse() * cur[i] * g)
		skel.set_bone_pose_rotation(i, local.normalized())


## 팔이 모델 기준 방향 d 를 가리키게 (쉴 때 팔은 아래 방향)
func _point(d: Vector3) -> Quaternion:
	return Quaternion(Vector3.DOWN, d.normalized())


## s: 상태 사전 (mode, speed, vel(모델 기준), anchor_dir(모델 기준), hand, sprint, dive, roll …)
func animate(dt: float, s: Dictionary) -> void:
	var p := {}
	var mode: String = s.mode
	var spd: float = s.speed
	match mode:
		"wall":     # 벽 오르기: 벽을 보고 팔·다리를 번갈아 뻗음
			var cl := clampf(spd / 6.0, 0.0, 1.0)
			var prev_w := phase
			phase += dt * (2.5 + spd * 0.85)
			if cl > 0.2 and int(prev_w / PI) != int(phase / PI) and step_cb.is_valid():
				step_cb.call()
			var w := sin(phase) * cl
			p["upper_arm.L"] = _q(2.45 + w * 0.55, 0, -0.18)
			p["upper_arm.R"] = _q(2.45 - w * 0.55, 0, 0.18)
			p["forearm.L"] = _q(0.45 + maxf(0.0, -w) * 1.0)
			p["forearm.R"] = _q(0.45 + maxf(0.0, w) * 1.0)
			p["thigh.L"] = _q(0.75 - w * 0.65, 0, -0.08)
			p["thigh.R"] = _q(0.75 + w * 0.65, 0, 0.08)
			p["shin.L"] = _q(-1.05 - maxf(0.0, w) * 0.85)
			p["shin.R"] = _q(-1.05 - maxf(0.0, -w) * 0.85)
			p["foot.L"] = _q(-0.35)
			p["foot.R"] = _q(-0.35)
			p["spine"] = _q(0.08, w * 0.12)
			p["chest"] = _q(0.0, -w * 0.15)
			p["head"] = _q(0.4)
		"ground":
			var run := clampf(spd / 8.0, 0.0, 1.0)
			var spr := clampf((spd - 9.0) / 5.0, 0.0, 1.0)
			var prev := phase
			phase += dt * (4.5 + spd * 0.95)
			if run > 0.2 and int(prev / PI) != int(phase / PI) and step_cb.is_valid():
				step_cb.call()
			var a := sin(phase)
			var amp := lerpf(0.55, 1.0, spr) * run
			p["thigh.L"] = _q(a * amp + 0.1 * run)
			p["thigh.R"] = _q(-a * amp + 0.1 * run)
			p["shin.L"] = _q(-(0.25 + maxf(0.0, -cos(phase)) * 1.3 * amp))
			p["shin.R"] = _q(-(0.25 + maxf(0.0, cos(phase)) * 1.3 * amp))
			p["foot.L"] = _q(0.2 * a * run)
			p["foot.R"] = _q(-0.2 * a * run)
			p["upper_arm.L"] = _q(-a * amp * 0.9, 0, -0.12)
			p["upper_arm.R"] = _q(a * amp * 0.9, 0, 0.12)
			p["forearm.L"] = _q(0.35 + run * 0.9 + spr * 0.3)
			p["forearm.R"] = _q(0.35 + run * 0.9 + spr * 0.3)
			p["spine"] = _q(-0.08 * run - 0.22 * spr, a * 0.1 * run)
			p["chest"] = _q(-0.04 * run, -a * 0.18 * run)
			p["head"] = _q(0.1 * run + 0.15 * spr)
			if run < 0.2:      # 서 있을 때 숨쉬기
				var b := sin(Time.get_ticks_msec() / 700.0)
				p["chest"] = _q(0.02 * b)
				p["upper_arm.L"] = _q(0.05, 0, -0.08)
				p["upper_arm.R"] = _q(0.05, 0, 0.08)
				p["forearm.L"] = _q(0.2)
				p["forearm.R"] = _q(0.2)
		"perch":
			p["thigh.L"] = _q(1.5, 0.15)
			p["thigh.R"] = _q(1.5, -0.15)
			p["shin.L"] = _q(-2.3)
			p["shin.R"] = _q(-2.3)
			p["foot.L"] = _q(0.6)
			p["foot.R"] = _q(0.6)
			p["spine"] = _q(-0.55)
			p["chest"] = _q(-0.2)
			p["head"] = _q(0.5)
			p["upper_arm.L"] = _q(0.9, 0, -0.25)
			p["upper_arm.R"] = _q(0.9, 0, 0.25)
			p["forearm.L"] = _q(0.6)
			p["forearm.R"] = _q(0.6)
		"swing", "zip":
			var ad: Vector3 = s.anchor_dir
			var hand: int = s.hand
			var vel: Vector3 = s.vel
			var down_swing := clampf(-vel.y / 12.0, -1.0, 1.0)
			if mode == "zip":
				p["upper_arm.L"] = _point(ad + Vector3(-0.15, 0, 0))
				p["upper_arm.R"] = _point(ad + Vector3(0.15, 0, 0))
				p["thigh.L"] = _q(0.5)
				p["thigh.R"] = _q(0.2)
				p["shin.L"] = _q(-1.2)
				p["shin.R"] = _q(-0.6)
				p["spine"] = _q(-0.25)
			else:
				var arm := "upper_arm.R" if hand > 0 else "upper_arm.L"
				var other := "upper_arm.L" if hand > 0 else "upper_arm.R"
				p[arm] = _point(ad)
				p[other] = _q(-0.6 + down_swing * 0.4, 0, 1.1 * (-1.0 if hand > 0 else 1.0))
				p["forearm.L" if hand > 0 else "forearm.R"] = _q(0.7)
				var tuck := clampf(0.5 + down_swing * 0.6, 0.0, 1.2)
				p["thigh.L"] = _q(0.3 + tuck * 0.9)
				p["thigh.R"] = _q(0.1 + tuck * 0.6)
				p["shin.L"] = _q(-0.4 - tuck * 1.2)
				p["shin.R"] = _q(-0.2 - tuck * 0.8)
				p["spine"] = _q(-0.15 * tuck, 0, 0.0)
			p["head"] = _q(0.15)
		_:   # 공중
			var vy: float = (s.vel as Vector3).y
			var rising := clampf(vy / 8.0, -1.0, 1.0)
			if s.get("dive", false):
				p["upper_arm.L"] = _q(-0.5, 0, -0.35)
				p["upper_arm.R"] = _q(-0.5, 0, 0.35)
				p["thigh.L"] = _q(-0.05)
				p["thigh.R"] = _q(-0.05)
				p["shin.L"] = _q(-0.15)
				p["shin.R"] = _q(-0.25)
				p["spine"] = _q(0.15)
				p["head"] = _q(-0.5)
			elif rising > 0.2:
				p["thigh.L"] = _q(1.1)
				p["thigh.R"] = _q(0.4)
				p["shin.L"] = _q(-1.5)
				p["shin.R"] = _q(-0.9)
				p["upper_arm.L"] = _q(0.6, 0, -0.7)
				p["upper_arm.R"] = _q(1.4, 0, 0.5)
				p["forearm.L"] = _q(0.5)
				p["forearm.R"] = _q(0.4)
				p["spine"] = _q(-0.2)
			else:
				var fl := sin(Time.get_ticks_msec() / 160.0) * 0.15
				p["thigh.L"] = _q(0.35 + fl, 0, -0.15)
				p["thigh.R"] = _q(-0.15 - fl, 0, 0.15)
				p["shin.L"] = _q(-0.7)
				p["shin.R"] = _q(-0.4)
				p["upper_arm.L"] = _q(0.45, 0, -0.85 + fl)
				p["upper_arm.R"] = _q(0.45, 0, 0.85 - fl)
				p["forearm.L"] = _q(0.8)
				p["forearm.R"] = _q(0.8)
				p["spine"] = _q(0.12)
				p["head"] = _q(0.2)
	if s.get("roll", 0.0) > 0.0:
		for n in ["thigh.L", "thigh.R"]:
			p[n] = _q(1.9)
		for n in ["shin.L", "shin.R"]:
			p[n] = _q(-2.4)
		p["spine"] = _q(-0.9)
		p["head"] = _q(0.6)
	_apply_pose(p, dt, 18.0 if mode in ["swing", "zip"] else 14.0)
