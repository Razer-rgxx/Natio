extends CharacterBody3D
## 1인칭 마법사. 이동/시점/대시/피격만 맡고, 마법은 spell_caster.gd가 맡는다.
## 손동작 인식이 켜져 있으면 손 위치가 조준점이 되고, 손을 화면 끝으로 가져가면 시점이 돈다.

const SpellCaster := preload("res://scripts/spell_caster.gd")

const WALK_SPEED := 7.0
const GROUND_ACCEL := 45.0
const AIR_ACCEL := 15.0
const JUMP_VELOCITY := 6.5
const GRAVITY := 18.0
const DASH_SPEED := 20.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 0.9
const MOUSE_SENS := 0.0025
const ARENA_RADIUS := 18.5
const EYE_HEIGHT := 1.6
const HIT_INVULN := 1.1
const HAND_EDGE := 0.12        # 손이 화면 양 끝 이 비율 안으로 가면 시점이 돈다
const HAND_TURN_SPEED := 2.4   # rad/s
const HAND_PITCH_SPEED := 1.2
const KICK_RANGE := 1.1        # 걸어가면 이 거리 안의 슬롭을 발로 차서 밀어낸다
const KICK_WALK := 2.0
const KICK_DASH := 9.0         # 대시로 더미를 뚫고 지나가면 슬롭이 날아간다

var head: Node3D
var camera: Camera3D
var caster: SpellCaster
var yaw := 0.0
var pitch := 0.0
var dash_time := 0.0
var dash_cd := 0.0
var dash_dir := Vector3.ZERO
var invuln := 0.0
var shake := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = Game.LAYER_PLAYER
	collision_mask = Game.LAYER_WORLD

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0, 0.9, 0)
	add_child(col)

	head = Node3D.new()
	head.position = Vector3(0, EYE_HEIGHT, 0)
	add_child(head)

	camera = Camera3D.new()
	camera.fov = 80.0
	camera.near = 0.05
	camera.far = 400.0
	head.add_child(camera)
	camera.current = true

	caster = SpellCaster.new()
	caster.player = self
	camera.add_child(caster)
	yaw = rotation.y


func _unhandled_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm == null:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not Game.is_playing():
		return
	_look(-mm.relative.x * MOUSE_SENS, -mm.relative.y * MOUSE_SENS)


func _look(d_yaw: float, d_pitch: float) -> void:
	yaw += d_yaw
	pitch = clampf(pitch + d_pitch, -1.4, 1.4)
	rotation.y = yaw
	head.rotation.x = pitch


func _physics_process(delta: float) -> void:
	var playing := Game.is_playing()
	var input_dir := Vector2.ZERO
	if playing:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
	wish.y = 0.0
	if wish.length() > 0.01:
		wish = wish.normalized() * WALK_SPEED

	dash_cd = maxf(0.0, dash_cd - delta)
	invuln = maxf(0.0, invuln - delta)

	# 대시: 짧게 빠르게 미끄러지며 그동안은 무적 (회피용)
	if playing and Input.is_action_just_pressed("dash") and dash_cd <= 0.0:
		if wish.length() > 0.1:
			dash_dir = wish.normalized()
		else:
			dash_dir = -transform.basis.z
		dash_dir.y = 0.0
		dash_dir = dash_dir.normalized()
		dash_time = DASH_TIME
		dash_cd = DASH_COOLDOWN
		invuln = maxf(invuln, DASH_TIME + 0.12)

	if dash_time > 0.0:
		dash_time -= delta
		velocity.x = dash_dir.x * DASH_SPEED
		velocity.z = dash_dir.z * DASH_SPEED
	else:
		var accel: float = GROUND_ACCEL if is_on_floor() else AIR_ACCEL
		velocity.x = move_toward(velocity.x, wish.x, accel * delta)
		velocity.z = move_toward(velocity.z, wish.z, accel * delta)

	if is_on_floor():
		if playing and Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= GRAVITY * delta

	move_and_slide()
	if playing:
		_kick_slop()

	# 원형 경기장 밖으로 못 나가게
	var flat := Vector2(global_position.x, global_position.z)
	if flat.length() > ARENA_RADIUS:
		flat = flat.normalized() * ARENA_RADIUS
		global_position = Vector3(flat.x, global_position.y, flat.y)
	if global_position.y < -20.0:
		global_position = Vector3(0, 1, 8)
		velocity = Vector3.ZERO


## 발에 걸린 슬롭을 밀어낸다 (더미 속을 걸어 다닐 수 있게)
func _kick_slop() -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < 1.0:
		return
	var dashing := dash_time > 0.0
	var me := global_position
	var kicked := 0
	for s in get_tree().get_nodes_in_group("slop_body"):
		if s.dead or s.kick_cd > 0.0 or not s.is_grabbable():
			continue
		var p: Vector3 = s.global_position
		if p.y > me.y + 1.5:
			continue
		var flat := Vector2(p.x - me.x, p.z - me.z)
		var d := flat.length()
		if d > KICK_RANGE + s.radius * 0.4:
			continue
		var away := Vector3(flat.x, 0.0, flat.y) / maxf(d, 0.01)
		var fwd := Vector3(velocity.x, 0.0, velocity.z) / speed
		var dir := (away + fwd * 0.8 + Vector3.UP * (0.9 if dashing else 0.5)).normalized()
		s.push(dir * (KICK_DASH if dashing else KICK_WALK))
		s.kick_cd = 0.35
		kicked += 1
	if dashing and kicked > 0:
		Sfx.play("thud", -6.0, 1.3)


func _process(delta: float) -> void:
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 2.5)
		var s := shake * shake * 0.25
		camera.h_offset = randf_range(-s, s)
		camera.v_offset = randf_range(-s, s)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
	var target_fov: float = 92.0 if dash_time > 0.0 else 80.0
	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 10.0))
	# 손을 화면 끝으로 가져가면 그쪽으로 시점이 돈다
	if _hand_aiming():
		var uv: Vector2 = Hand.screen_uv()
		var turn := 0.0
		if uv.x < HAND_EDGE:
			turn = (HAND_EDGE - uv.x) / HAND_EDGE
		elif uv.x > 1.0 - HAND_EDGE:
			turn = -(uv.x - (1.0 - HAND_EDGE)) / HAND_EDGE
		var tilt := 0.0
		if uv.y < HAND_EDGE:
			tilt = (HAND_EDGE - uv.y) / HAND_EDGE
		elif uv.y > 1.0 - HAND_EDGE:
			tilt = -(uv.y - (1.0 - HAND_EDGE)) / HAND_EDGE
		if turn != 0.0 or tilt != 0.0:
			_look(turn * HAND_TURN_SPEED * delta, tilt * HAND_PITCH_SPEED * delta)


# --- 다른 스크립트가 부르는 함수 ---

func _hand_aiming() -> bool:
	return Hand.is_active() and Game.is_playing()


func chest_position() -> Vector3:
	return global_position + Vector3(0, 1.2, 0)


## 조준점의 화면 좌표 (마우스면 화면 가운데, 손동작이면 손 위치)
func aim_screen_point() -> Vector2:
	var size := get_viewport().get_visible_rect().size
	if _hand_aiming():
		return Hand.screen_pos(size)
	return size * 0.5


func aim_origin() -> Vector3:
	return camera.global_position


func aim_forward() -> Vector3:
	if _hand_aiming():
		return camera.project_ray_normal(aim_screen_point())
	return -camera.global_transform.basis.z


func add_shake(amount: float) -> void:
	shake = minf(1.5, shake + amount)


## 맞으면 true. 대시 중이거나 방금 맞았으면 무시한다. amount = 오르는 슬롭 수위
func take_hit(reason: String, amount: float) -> bool:
	if invuln > 0.0 or not Game.is_playing():
		return false
	invuln = HIT_INVULN
	shake = 1.0
	Game.damage_player(reason, amount)
	return true
