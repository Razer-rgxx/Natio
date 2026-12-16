class_name Player
extends CharacterBody3D
## 웹스윙 주인공: 달리기 · 점프 · 스윙 · 벽 달리기 · 당기기(포인트 런치) · 다이브 + 3인칭 카메라

signal hard_landing(strength: float)

enum M { GROUND, AIR, SWING, WALL, ZIP, PERCH }

const G := 24.0
const RUN := 8.0
const SPRINT := 14.5
const GROUND_ACC := 42.0
const AIR_ACC := 9.0
const JUMP := 9.5
const MAXV := 62.0
const ROPE_MAX := 58.0
const WALL_SPEED := 10.0
const ZIP_SPEED := 42.0
const HAND_H := 1.35
const MASK_WEB := 3          # 건물(1) + 나무 꼭대기(2)
const MASK_WORLD := 1

var mode := M.AIR
var swing_retry := 0.0
var enabled := false
var yaw := 0.6
var pitch := -0.18
var sens := 0.0025
var invert_y := false
var auto_cam := true

var anchor := Vector3.ZERO
var rope_len := 0.0
var rope_len0 := 0.0
var rope_target := 0.0
var swing_t := 0.0
var hand := 1
var next_hand := 1
var web_t := 0.0
var wall_n := Vector3.ZERO
var wall_cd := 0.0
var wall_push := 0.0
var zip_target := Vector3.ZERO
var zip_wall_n := Vector3.ZERO
var zip_perch := false
var zip_t := 0.0
var launch_window := 0.0
var coyote := 0.0
var jump_hold := 0.0
var roll_t := 0.0
var diving := false
var look_idle := 0.0
var shake := 0.0
var cam_roll := 0.0
var fov := 70.0
var aim_point := Vector3.ZERO
var aim_ok := false
var aim_t := 0.0

var visual: Node3D
var anim: HeroAnim
var camera: Camera3D
var cam_pivot := Vector3.ZERO
var web_mesh: MeshInstance3D
var web_im: ImmediateMesh
var web_mat: StandardMaterial3D
var marker: Sprite3D
var sfx := {}
var wind: AudioStreamPlayer


func _ready() -> void:
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.35
	collision_mask = MASK_WORLD
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.55
	cs.shape = cap
	cs.position.y = 0.78
	add_child(cs)
	visual = Node3D.new()
	add_child(visual)
	visual.top_level = true
	anim = HeroAnim.new()
	visual.add_child(anim)
	anim.step_cb = func(): _play("step", -14.0 + randf() * 3.0)
	camera = Camera3D.new()
	camera.top_level = true
	camera.near = 0.08
	camera.far = 1500.0
	add_child(camera)
	web_im = ImmediateMesh.new()
	web_mesh = MeshInstance3D.new()
	web_mesh.mesh = web_im
	web_mesh.top_level = true
	web_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(web_mesh)
	web_mat = StandardMaterial3D.new()
	web_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	web_mat.albedo_color = Color(0.97, 0.97, 0.95)
	web_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	marker = Sprite3D.new()
	marker.texture = _ring_tex()
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.pixel_size = 0.004
	marker.top_level = true
	marker.render_priority = 10
	marker.visible = false
	add_child(marker)
	for n in ["thwip", "zip", "whoosh", "land", "step", "grab", "fail"]:
		var a := AudioStreamPlayer.new()
		a.stream = load("res://assets/sfx/%s.wav" % n)
		a.max_polyphony = 3
		add_child(a)
		sfx[n] = a
	wind = AudioStreamPlayer.new()
	var ws: AudioStreamWAV = load("res://assets/sfx/wind.wav")
	ws = ws.duplicate()
	ws.loop_mode = AudioStreamWAV.LOOP_FORWARD
	ws.loop_begin = 0
	ws.loop_end = ws.data.size() / 2
	wind.stream = ws
	wind.volume_db = -60
	add_child(wind)
	cam_pivot = global_position + Vector3.UP * 1.55
	fov = 70.0


func _ring_tex() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length()
			var a := clampf(1.0 - absf(d - 22.0) / 3.0, 0.0, 1.0) + clampf(1.0 - d / 4.0, 0.0, 1.0)
			var e := clampf(1.0 - absf(d - 22.0) / 5.5, 0.0, 1.0) * 0.6
			img.set_pixel(x, y, Color(1.0, 0.82, 0.12, clampf(a, 0, 1)).blend(Color(0, 0, 0, e * (1.0 - a))))
	return ImageTexture.create_from_image(img)


func _play(n: String, db := 0.0, pitch_scale := 1.0) -> void:
	var a: AudioStreamPlayer = sfx.get(n)
	if a:
		a.volume_db = db
		a.pitch_scale = pitch_scale
		a.play()


func respawn(pos: Vector3, y: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	mode = M.AIR
	yaw = y
	pitch = -0.18
	cam_pivot = pos + Vector3.UP * 1.55


# ------------------------------------------------------------------ 입력
func _unhandled_input(e: InputEvent) -> void:
	if not enabled:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if e.relative.length() > 220.0:      # 마우스가 잠기는 순간 튀는 값은 버림
			return
		yaw -= e.relative.x * sens
		pitch -= e.relative.y * sens * (-1.0 if invert_y else 1.0)
		pitch = clampf(pitch, -1.35, 1.1)
		look_idle = 0.0


func _wish() -> Vector3:
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	return right * iv.x - fwd * iv.y


func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)


func cam_dir() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


# ------------------------------------------------------------------ 거미줄 붙일 곳 찾기
func find_anchor() -> Dictionary:
	var h := global_position + Vector3.UP * HAND_H
	# 1) 조준점이 위쪽 건물이면 그곳
	var cf := -camera.global_basis.z
	var r := _ray(camera.global_position, camera.global_position + cf * 90.0, MASK_WEB)
	if r and (r.position as Vector3).y > h.y + 3.0:
		var d: float = h.distance_to(r.position)
		if d > 5.0 and d < ROPE_MAX:
			return {"pos": r.position, "hand": 1 if (r.position - h).dot(Vector3(cos(yaw), 0, -sin(yaw))) >= 0 else -1}
	# 2) 앞쪽 위로 여러 방향을 쏴 보고 제일 좋은 곳
	var hv := Vector3(velocity.x, 0, velocity.z)
	var fwd := hv.normalized() if hv.length() > 3.0 else Vector3(-sin(yaw), 0, -cos(yaw))
	var best := {}
	var best_s := -1e9
	for yo in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2]:
		for el in [1.25, 1.05, 0.85, 0.68, 0.52]:
			var dir := fwd.rotated(Vector3.UP, yo) * cos(el) + Vector3.UP * sin(el)
			var hit := _ray(h, h + dir * ROPE_MAX, MASK_WEB)
			if not hit:
				continue
			var p: Vector3 = hit.position
			if p.y - h.y < 4.0:
				continue
			var dist := h.distance_to(p)
			if dist < 6.0:
				continue
			var side := 1 if yo <= 0.0 else -1
			var sc := cos(yo) * 1.6 + minf(dist, 40.0) / 40.0 + (0.35 if el > 0.6 and el < 1.1 else 0.0) + (0.25 if side == next_hand else 0.0)
			if sc > best_s:
				best_s = sc
				best = {"pos": p, "hand": side if absf(yo) > 0.01 else next_hand}
	return best


func find_zip() -> Dictionary:
	var cf := -camera.global_basis.z
	var r := _ray(camera.global_position, camera.global_position + cf * 85.0, MASK_WORLD)
	if not r:
		var a := find_anchor()
		if a.is_empty():
			return {}
		return {"pos": a.pos, "perch": false, "n": Vector3.ZERO}
	var p: Vector3 = r.position
	var n: Vector3 = r.normal
	if global_position.distance_to(p) < 3.0:
		return {}
	if n.y > 0.7:
		return {"pos": p + Vector3.UP * 0.05, "perch": true, "n": n}
	# 벽이면 바로 위 모서리를 찾아 올라서기
	var inside := p - Vector3(n.x, 0, n.z).normalized() * 0.5
	var top := _ray(inside + Vector3.UP * 2.6, inside - Vector3.UP * 0.2, MASK_WORLD)
	if top and (top.normal as Vector3).y > 0.7:
		return {"pos": (top.position as Vector3) + Vector3.UP * 0.05, "perch": true, "n": n}
	return {"pos": p + n * 0.45, "perch": false, "n": n}


func _start_swing() -> void:
	var a := find_anchor()
	if a.is_empty():
		_play("fail", -8.0)
		return
	anchor = a.pos
	hand = a.hand
	next_hand = -hand
	var h := global_position + Vector3.UP * HAND_H
	rope_len0 = h.distance_to(anchor)
	rope_len = rope_len0
	rope_target = maxf(4.0, minf(rope_len0 * 0.86, anchor.y - HAND_H - 1.6 - _ground_below(anchor)))
	swing_t = 0.0
	web_t = 0.0
	if mode == M.GROUND or mode == M.PERCH:
		velocity.y = maxf(velocity.y, 7.0)
	if mode == M.WALL:
		velocity = wall_n * 5.0 + Vector3.UP * 4.0
	mode = M.SWING
	_play("thwip", -4.0, randf_range(0.92, 1.08))


func _ground_below(p: Vector3) -> float:
	var r := _ray(p + Vector3.DOWN * 0.5, p + Vector3.DOWN * 80.0, MASK_WORLD)
	return (r.position as Vector3).y if r else 0.0


func _release_swing(boost: bool) -> void:
	mode = M.AIR
	wall_cd = 0.12
	swing_retry = 0.3
	if boost:
		var b := 1.0
		if velocity.y > 1.5 and swing_t > 0.45:
			b = 1.12          # 잘 놓으면 더 멀리
		velocity *= b
		velocity.y += 4.0
		_play("whoosh", -6.0 + minf(velocity.length() / 6.0, 6.0))


func _start_zip() -> void:
	var z := find_zip()
	if z.is_empty():
		_play("fail", -8.0)
		return
	zip_target = z.pos
	zip_perch = z.perch
	zip_wall_n = z.n
	zip_t = 0.0
	web_t = 0.0
	mode = M.ZIP
	_play("zip", -3.0)


func _enter_wall(n: Vector3) -> void:
	wall_n = Vector3(n.x, 0, n.z).normalized()
	mode = M.WALL
	velocity = Vector3.ZERO
	_play("grab", -6.0)


func _wall_tall(n: Vector3) -> bool:
	var f := -Vector3(n.x, 0, n.z).normalized()
	var r := _ray(global_position + Vector3.UP * 1.7, global_position + Vector3.UP * 1.7 + f * 1.0, MASK_WORLD)
	return not r.is_empty()


# ------------------------------------------------------------------ 물리
func _physics_process(dt: float) -> void:
	if not enabled:
		velocity.y -= G * dt
		velocity.x = move_toward(velocity.x, 0, 30 * dt)
		velocity.z = move_toward(velocity.z, 0, 30 * dt)
		move_and_slide()
		return
	var wish := _wish()
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var sprint := Input.is_action_pressed("sprint")
	diving = Input.is_action_pressed("dive") and mode == M.AIR
	wall_cd = maxf(0.0, wall_cd - dt)
	coyote = maxf(0.0, coyote - dt)
	roll_t = maxf(0.0, roll_t - dt)
	launch_window = maxf(0.0, launch_window - dt)

	swing_retry = maxf(0.0, swing_retry - dt)
	if Input.is_action_just_pressed("swing") and mode != M.SWING:
		_start_swing()
	elif Input.is_action_pressed("swing") and mode == M.AIR and swing_retry <= 0.0:
		swing_retry = 0.12
		_start_swing()
	if Input.is_action_just_released("swing") and mode == M.SWING:
		_release_swing(true)
	if Input.is_action_just_pressed("zip"):
		_start_zip()
	if Input.is_action_just_pressed("jump"):
		_jump(wish)
	if Input.is_action_pressed("jump"):
		jump_hold += dt
	else:
		jump_hold = 9.0

	var v_before := velocity
	match mode:
		M.GROUND, M.PERCH:
			_ground(dt, wish, sprint, v_before)
		M.AIR:
			_air(dt, wish, v_before)
		M.SWING:
			_swing(dt, wish)
		M.WALL:
			_wall(dt, iv, sprint)
		M.ZIP:
			_zip(dt)
	if velocity.length() > MAXV:
		velocity = velocity.normalized() * MAXV
	if global_position.y < -30.0:
		respawn(Vector3(30, 1, 22), 0.6)


func _jump(wish: Vector3) -> void:
	match mode:
		M.GROUND, M.PERCH:
			if mode == M.PERCH and launch_window > 0.0:
				# 포인트 런치: 당겨서 도착한 순간 점프 → 크게 날아오름
				var f := Vector3(-sin(yaw), 0, -cos(yaw))
				velocity = f * 17.0 + Vector3.UP * 15.0
				_play("whoosh", 0.0, 1.1)
			else:
				velocity.y = JUMP * (1.2 if mode == M.PERCH else 1.0)
			mode = M.AIR
			jump_hold = 0.0
			_play("step", -8.0, 0.8)
		M.AIR:
			if coyote > 0.0:
				velocity.y = JUMP
				coyote = 0.0
				jump_hold = 0.0
		M.WALL:
			var right := (-wall_n).cross(Vector3.UP)
			velocity = wall_n * 9.0 + Vector3.UP * 8.5 + right * wish.dot(right) * 4.0
			mode = M.AIR
			wall_cd = 0.35
			_play("whoosh", -8.0)
		M.SWING:
			_release_swing(true)
			velocity.y += 2.0
		M.ZIP:
			pass


func _land(v_before: Vector3) -> void:
	var s := -v_before.y
	if s > 16.0:
		roll_t = 0.45 if Vector3(v_before.x, 0, v_before.z).length() > 6.0 else 0.0
		shake = clampf(s / 40.0, 0.0, 0.6)
		_play("land", -12.0 + minf(s / 3.0, 12.0))
		hard_landing.emit(s)
	elif s > 4.0:
		_play("step", -6.0)


func _ground(dt: float, wish: Vector3, sprint: bool, v_before: Vector3) -> void:
	if mode == M.PERCH and wish.length() > 0.2:
		mode = M.GROUND
	var target := wish * (SPRINT if sprint else RUN)
	var hv := Vector3(velocity.x, 0, velocity.z)
	var acc := GROUND_ACC if hv.length() <= target.length() + 0.5 else (14.0 if roll_t > 0.0 else 26.0)
	hv = hv.move_toward(target, acc * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	velocity.y -= G * dt
	move_and_slide()
	if not is_on_floor():
		mode = M.AIR
		coyote = 0.12
		return
	if is_on_wall() and wish.length() > 0.3:
		var n := get_wall_normal()
		if absf(n.y) < 0.4 and wish.dot(-n) > 0.5:
			# 낮은 턱은 뛰어넘고, 높은 벽은 달려 올라감
			var f := -Vector3(n.x, 0, n.z).normalized()
			var knee := _ray(global_position + Vector3.UP * 1.15, global_position + Vector3.UP * 1.15 + f * 0.9, MASK_WORLD)
			if knee.is_empty():
				velocity.y = 6.5
				velocity += f * 2.0
				mode = M.AIR
			else:
				wall_push += dt
				if wall_push > 0.12 or sprint:
					_enter_wall(n)
		else:
			wall_push = 0.0
	else:
		wall_push = 0.0


func _air(dt: float, wish: Vector3, v_before: Vector3) -> void:
	var g := G * (1.15 if velocity.y < 0.0 else 1.0)
	if diving:
		g = G * 2.1
	velocity.y -= g * dt
	if jump_hold < 0.25 and velocity.y > 0.0:
		velocity.y += 16.0 * dt          # 길게 누르면 더 높이
	var along := Vector3(velocity.x, 0, velocity.z).dot(wish)
	if along < RUN * 1.15:
		velocity += wish * AIR_ACC * dt
	if diving:
		var f := Vector3(-sin(yaw), 0, -cos(yaw))
		velocity += f * 6.0 * dt
	move_and_slide()
	if is_on_floor():
		_land(v_before)
		mode = M.GROUND
		return
	if is_on_wall() and wall_cd <= 0.0:
		var n := get_wall_normal()
		var into := v_before.dot(-n)
		if absf(n.y) < 0.4 and (into > 2.0 or wish.dot(-n) > 0.4) and _wall_tall(n):
			_enter_wall(n)


func _swing(dt: float, wish: Vector3) -> void:
	swing_t += dt
	web_t += dt
	velocity.y -= G * dt
	var h := global_position + Vector3.UP * HAND_H
	var u := (anchor - h).normalized()
	var wt := wish - u * wish.dot(u)
	velocity += wt * 11.0 * dt
	var hv := Vector3(velocity.x, 0, velocity.z)
	if hv.length() > 2.0:
		velocity += hv.normalized() * 2.5 * dt
	if rope_len > rope_target:
		rope_len = maxf(rope_target, rope_len - maxf(10.0, rope_len0 * 0.8) * dt)
	var v_before := velocity
	move_and_slide()
	h = global_position + Vector3.UP * HAND_H
	var d := h - anchor
	var dist := d.length()
	if dist > rope_len:
		var nrm := d / dist
		var corr := anchor + nrm * rope_len - h
		move_and_collide(corr)
		var vr := velocity.dot(nrm)
		if vr > 0.0:
			velocity -= nrm * vr
	if is_on_floor() and swing_t > 0.3:
		_land(v_before)
		mode = M.GROUND
	elif is_on_wall() and swing_t > 0.15 and wall_cd <= 0.0:
		var n := get_wall_normal()
		if absf(n.y) < 0.4 and v_before.dot(-n) > 3.0 and _wall_tall(n):
			_enter_wall(n)
	elif anchor.y < h.y - 1.0 and swing_t > 0.5:
		_release_swing(false)


func _wall(dt: float, iv: Vector2, sprint: bool) -> void:
	var up_in := -iv.y
	if absf(up_in) < 0.1 and sprint:
		up_in = 1.0
	var right := (-wall_n).cross(Vector3.UP)
	velocity = Vector3.UP * up_in * WALL_SPEED + right * iv.x * 6.0 - wall_n * 2.0
	move_and_slide()
	if is_on_wall():
		var n := get_wall_normal()
		if absf(n.y) < 0.5:
			wall_n = wall_n.slerp(Vector3(n.x, 0, n.z).normalized(), 0.3).normalized()
	else:
		var f := -wall_n
		var chest := _ray(global_position + Vector3.UP * 0.6, global_position + Vector3.UP * 0.6 + f * 0.9, MASK_WORLD)
		if chest.is_empty() and up_in > 0.0:
			# 꼭대기 → 올라서기
			velocity = Vector3.UP * 6.0 + f * 4.5
			mode = M.AIR
			wall_cd = 0.3
			_play("step", -6.0)
		elif chest.is_empty():
			mode = M.AIR
			wall_cd = 0.3
	if is_on_floor() and up_in <= 0.0:
		mode = M.GROUND


func _zip(dt: float) -> void:
	zip_t += dt
	web_t += dt
	var to := zip_target - (global_position + Vector3.UP * 0.9)
	var dist := to.length()
	var spd := minf(ZIP_SPEED, 10.0 + zip_t * 110.0)
	velocity = to / maxf(dist, 0.001) * spd
	move_and_slide()
	var hit := get_slide_collision_count() > 0 and zip_t > 0.12
	if dist < 1.1 or zip_t > 3.0 or hit:
		if zip_perch:
			global_position = zip_target
			velocity = Vector3.ZERO
			mode = M.PERCH
			launch_window = 0.5
			_play("grab", -4.0)
		elif zip_wall_n != Vector3.ZERO and absf(zip_wall_n.y) < 0.5:
			_enter_wall(zip_wall_n)
		else:
			velocity = to.normalized() * 6.0 + Vector3.UP * 7.0
			mode = M.AIR


# ------------------------------------------------------------------ 화면 (카메라 · 캐릭터 · 거미줄)
func _process(dt: float) -> void:
	var spd := velocity.length()
	_update_visual(dt)
	_update_camera(dt, spd)
	_update_web()
	_update_marker(dt)
	var k := clampf((spd - 8.0) / 40.0, 0.0, 1.0)
	wind.volume_db = lerpf(-50.0, -6.0, k) if enabled else -60.0
	wind.pitch_scale = 0.8 + k * 0.6
	if enabled and not wind.playing:
		wind.play()


func _update_camera(dt: float, spd: float) -> void:
	look_idle += dt
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if pad.length() > 0.15 and enabled:
		yaw -= pad.x * 2.6 * dt
		pitch = clampf(pitch - pad.y * 2.0 * dt * (-1.0 if invert_y else 1.0), -1.35, 1.1)
		look_idle = 0.0
	var hv := Vector3(velocity.x, 0, velocity.z)
	if auto_cam and enabled and look_idle > 1.6 and hv.length() > 10.0 and mode in [M.SWING, M.AIR, M.ZIP]:
		var want := atan2(-hv.x, -hv.z)
		yaw += wrapf(want - yaw, -PI, PI) * minf(1.0, dt * 0.9)
	if enabled and mode == M.WALL and look_idle > 0.5:
		var wy := atan2(wall_n.x, wall_n.z)
		yaw += wrapf(wy - yaw, -PI, PI) * minf(1.0, dt * 2.5)
		pitch = lerpf(pitch, 0.42, minf(1.0, dt * 2.0))
	var target := global_position + Vector3.UP * 1.55
	cam_pivot = cam_pivot.lerp(target, 1.0 - exp(-dt * 13.0))
	var d := cam_dir()
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var k := clampf((spd - 8.0) / 35.0, 0.0, 1.0)
	var dist := lerpf(3.8, 6.2, k)
	var origin := cam_pivot + right * 0.55
	var desired := origin - d * dist
	var r := _ray(origin, desired, MASK_WORLD)
	if r:
		desired = origin + (r.position - origin) * 0.88
	var want_roll := 0.0
	if mode == M.SWING:
		want_roll = clampf(hv.dot(right) * -0.004, -0.09, 0.09)
	cam_roll = lerpf(cam_roll, want_roll, 1.0 - exp(-dt * 3.0))
	shake = maxf(0.0, shake - dt * 1.5)
	var sh := Vector3(randf() - 0.5, randf() - 0.5, 0) * shake * 0.25
	camera.global_position = desired + sh
	camera.global_basis = Basis.from_euler(Vector3(pitch, yaw, cam_roll))
	fov = lerpf(fov, 70.0 + k * 22.0 + (6.0 if diving else 0.0), 1.0 - exp(-dt * 3.0))
	camera.fov = fov


func _update_visual(dt: float) -> void:
	visual.global_position = global_position
	var hv := Vector3(velocity.x, 0, velocity.z)
	var fwd: Vector3
	var up := Vector3.UP
	var face_cam := Vector3(-sin(yaw), 0, -cos(yaw))
	match mode:
		M.WALL:
			fwd = -wall_n
			up = (Vector3.UP + wall_n * 0.2).normalized()
		M.SWING:
			fwd = hv.normalized() if hv.length() > 1.0 else face_cam
			var h := global_position + Vector3.UP * HAND_H
			up = Vector3.UP.lerp((anchor - h).normalized(), 0.75).normalized()
		M.ZIP:
			fwd = (zip_target - global_position).normalized()
			fwd = Vector3(fwd.x, 0, fwd.z).normalized() if absf(fwd.y) < 0.95 else face_cam
			up = Vector3.UP.lerp((zip_target - global_position).normalized(), 0.6).normalized()
		M.PERCH:
			fwd = face_cam
		_:
			fwd = hv.normalized() if hv.length() > 0.8 else -visual.global_basis.z
			fwd = Vector3(fwd.x, 0, fwd.z).normalized()
			if mode == M.AIR and diving:
				up = Vector3.UP.lerp(-velocity.normalized(), 0.85).normalized()
			elif mode == M.AIR and hv.length() > 14.0:
				up = (Vector3.UP + hv.normalized() * 0.3).normalized()
	if fwd.length() < 0.1:
		fwd = face_cam
	var z := -fwd
	var x := up.cross(z).normalized()
	if x.length() < 0.1:
		x = Vector3.RIGHT
	z = x.cross(up).normalized()
	var want := Basis(x, up, z).get_rotation_quaternion()
	var cur := visual.global_basis.get_rotation_quaternion()
	var q := cur.slerp(want, 1.0 - exp(-dt * 12.0))
	if roll_t > 0.0:
		var t := 1.0 - roll_t / 0.45
		q = q * Quaternion(Vector3.RIGHT, -t * TAU)
	visual.global_basis = Basis(q)
	var inv := visual.global_basis.inverse()
	var st := {
		"mode": ["ground", "air", "swing", "wall", "zip", "perch"][mode],
		"speed": hv.length() if mode != M.WALL else (velocity + wall_n * 2.0).length(),
		"vel": inv * velocity,
		"hand": hand,
		"dive": diving,
		"roll": roll_t,
	}
	if mode == M.SWING:
		st["anchor_dir"] = inv * (anchor - anim.bone_world("upper_arm.R" if hand > 0 else "upper_arm.L")).normalized()
	elif mode == M.ZIP:
		st["anchor_dir"] = inv * (zip_target - (global_position + Vector3.UP * 1.3)).normalized()
	anim.animate(dt, st)


func _web_strip(a: Vector3, b: Vector3, t: float, cam: Vector3) -> void:
	var len := a.distance_to(b)
	var sag := (1.0 - clampf(t / 0.18, 0.0, 1.0)) * len * 0.06
	var n := 14
	var prev := a
	for i in range(1, n + 1):
		var s := float(i) / n
		var p := a.lerp(b, s) + Vector3.DOWN * sag * 4.0 * s * (1.0 - s)
		var dir := (p - prev).normalized()
		var side := dir.cross((cam - p).normalized()).normalized() * 0.018
		web_im.surface_add_vertex(prev - side)
		web_im.surface_add_vertex(prev + side)
		web_im.surface_add_vertex(p + side)
		web_im.surface_add_vertex(prev - side)
		web_im.surface_add_vertex(p + side)
		web_im.surface_add_vertex(p - side)
		prev = p


func _update_web() -> void:
	web_im.clear_surfaces()
	if mode != M.SWING and mode != M.ZIP:
		return
	var tgt := anchor if mode == M.SWING else zip_target
	var k := clampf(web_t / 0.07, 0.0, 1.0)
	web_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, web_mat)
	var cam := camera.global_position
	if mode == M.SWING:
		var a := anim.bone_world("hand.R" if hand > 0 else "hand.L")
		_web_strip(a, a.lerp(tgt, k), web_t, cam)
	else:
		for hn in ["hand.R", "hand.L"]:
			var a2 := anim.bone_world(hn)
			_web_strip(a2, a2.lerp(tgt, k), web_t, cam)
	web_im.surface_end()


func _update_marker(dt: float) -> void:
	if not enabled or mode == M.SWING or mode == M.ZIP:
		marker.visible = false
		return
	aim_t -= dt
	if aim_t <= 0.0:
		aim_t = 0.1
		var a := find_anchor()
		aim_ok = not a.is_empty()
		if aim_ok:
			aim_point = a.pos
	marker.visible = aim_ok
	if aim_ok:
		marker.global_position = aim_point
		marker.pixel_size = 0.0025 + camera.global_position.distance_to(aim_point) * 0.00012
