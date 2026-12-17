extends CharacterBody3D
## 1인칭 마법사. 이동/시점/대시/피격만 맡고, 마법은 spell_caster.gd가 맡는다.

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
	yaw -= mm.relative.x * MOUSE_SENS
	pitch = clampf(pitch - mm.relative.y * MOUSE_SENS, -1.4, 1.4)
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

	# 원형 경기장 밖으로 못 나가게
	var flat := Vector2(global_position.x, global_position.z)
	if flat.length() > ARENA_RADIUS:
		flat = flat.normalized() * ARENA_RADIUS
		global_position = Vector3(flat.x, global_position.y, flat.y)
	if global_position.y < -20.0:
		global_position = Vector3(0, 1, 8)
		velocity = Vector3.ZERO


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


# --- 다른 스크립트가 부르는 함수 ---

func chest_position() -> Vector3:
	return global_position + Vector3(0, 1.2, 0)


func aim_origin() -> Vector3:
	return camera.global_position


func aim_forward() -> Vector3:
	return -camera.global_transform.basis.z


func add_shake(amount: float) -> void:
	shake = minf(1.5, shake + amount)


## 맞으면 true. 대시 중이거나 방금 맞았으면 무시한다.
func take_hit(reason: String) -> bool:
	if invuln > 0.0 or not Game.is_playing():
		return false
	invuln = HIT_INVULN
	shake = 1.0
	Game.damage_player(reason)
	return true
