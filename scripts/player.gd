class_name Player
extends CharacterBody2D
## 나. 기본 프로필 사진처럼 생긴 회색 사람.
## A/D 이동, W·Space 점프, Shift 대시. 대시 중에는 안 맞고, 지나가는 숫자·글자를 걷어찬다.
## 대시가 끝나면 발밑에 쿨타임 막대가 생긴다 (차오르는 동안 밟을 수 있는 발판).
## 맞으면 체력이 바로 줄지 않고 빨간 숫자가 머리 위로 튀어나온다 (main.spawn_pending).

const SIZE := Vector2(14, 24)
const SPEED := 130.0
const ACCEL := 1300.0
const AIR_ACCEL := 900.0
const FRICTION := 1600.0
const GRAVITY := 1000.0
const JUMP_V := -365.0
const MAX_FALL := 460.0
const COYOTE := 0.1
const BUFFER := 0.12
const DASH_SPEED := 380.0
const DASH_TIME := 0.14
const INVULN := 0.5

var facing := 1.0
var coyote := 0.0
var buffer := 0.0
var dash_t := 0.0
var dash_dir := Vector2.RIGHT
var dash_ready := true
var invuln := 0.0
var walked := 0.0
var jumped := false
var walk_t := 0.0
var squash := 0.0
var kicked := {}
var ghosts: Array = []
var hurtbox: Area2D
var kickbox: Area2D
var was_on_floor := true
var fall_speed := 0.0


func _ready() -> void:
	collision_layer = Game.L_PLAYER
	collision_mask = Game.L_WORLD | Game.L_SOLID
	floor_snap_length = 4.0
	z_index = 3
	var cs := CollisionShape2D.new()
	var s := RectangleShape2D.new()
	s.size = SIZE
	cs.shape = s
	add_child(cs)

	hurtbox = Area2D.new()
	hurtbox.collision_layer = 0
	hurtbox.collision_mask = Game.L_BULLET
	var hs := CollisionShape2D.new()
	var hr := RectangleShape2D.new()
	hr.size = SIZE - Vector2(6, 6)   # 그림보다 작게: 커진 몸집만큼 더 맞지 않게
	hs.shape = hr
	hurtbox.add_child(hs)
	add_child(hurtbox)
	hurtbox.body_entered.connect(_on_bullet, CONNECT_DEFERRED)

	kickbox = Area2D.new()
	kickbox.collision_layer = 0
	kickbox.collision_mask = Game.L_SMALL | Game.L_SOLID
	var ks := CollisionShape2D.new()
	var kr := RectangleShape2D.new()
	kr.size = SIZE + Vector2(14, 8)
	ks.shape = kr
	kickbox.add_child(ks)
	add_child(kickbox)


func center() -> Vector2:
	return global_position


func hurt_rect() -> Rect2:
	return Rect2(global_position - SIZE * 0.5 + Vector2(3, 3), SIZE - Vector2(6, 6))


func can_control() -> bool:
	return (Game.state == Game.State.PLAYING or Game.state == Game.State.DYING or Game.state == Game.State.TITLE) \
		and not get_tree().paused


## 처음 켰을 때만: 발밑에 이동 키, 다 움직여 보면 점프 키
func _basic_hints() -> void:
	if Game.state != Game.State.TITLE and Game.state != Game.State.PLAYING:
		return
	if not Game.hints_done.has("move"):
		Game.show_hint("move", self, "A D", Vector2(0, -30), func(): return walked > 40.0)
	elif not Game.hints_done.has("jump"):
		Game.show_hint("jump", self, "Space", Vector2(0, -30), func(): return jumped)


func _physics_process(delta: float) -> void:
	var ctrl := can_control()
	if ctrl:
		_basic_hints()
	var ix := Input.get_axis("move_left", "move_right") if ctrl else 0.0
	invuln = maxf(0.0, invuln - delta)
	squash = move_toward(squash, 0.0, delta * 6.0)

	if dash_t > 0.0:
		dash_t -= delta
		velocity = dash_dir * DASH_SPEED
		if int(dash_t * 100.0) % 3 == 0:
			ghosts.append([global_position, 0.18])
		_kick_overlaps()
		if dash_t <= 0.0:
			_end_dash()
	else:
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
		var acc := ACCEL if is_on_floor() else AIR_ACCEL
		if absf(ix) > 0.01:
			velocity.x = move_toward(velocity.x, ix * SPEED, acc * delta)
			facing = signf(ix)
			walked += absf(velocity.x) * delta
		else:
			velocity.x = move_toward(velocity.x, 0.0, (FRICTION if is_on_floor() else AIR_ACCEL * 0.5) * delta)
		if is_on_floor():
			coyote = COYOTE
		else:
			coyote -= delta
		buffer -= delta
		if ctrl and Input.is_action_just_pressed("jump"):
			buffer = BUFFER
		if buffer > 0.0 and coyote > 0.0:
			velocity.y = JUMP_V
			buffer = 0.0
			coyote = 0.0
			squash = -0.6
			jumped = true
			Sfx.play("jump", -6.0)
		if ctrl and Input.is_action_just_released("jump") and velocity.y < 0.0:
			velocity.y *= 0.5
		if ctrl and Input.is_action_just_pressed("dash") and dash_ready:
			_start_dash(ix)

	fall_speed = velocity.y
	move_and_slide()
	var on_floor := is_on_floor()
	if on_floor and not was_on_floor and fall_speed > 220.0:
		squash = 0.7
		Sfx.play("land", -8.0)
	was_on_floor = on_floor
	if absf(velocity.x) > 10.0 and on_floor:
		walk_t += delta * absf(velocity.x) / 40.0
	for g in ghosts:
		g[1] -= delta
	ghosts = ghosts.filter(func(g): return g[1] > 0.0)
	queue_redraw()


func _start_dash(ix: float) -> void:
	var dir := signf(ix) if absf(ix) > 0.01 else facing
	facing = dir
	dash_dir = Vector2(dir, 0)
	dash_t = DASH_TIME
	dash_ready = false
	kicked.clear()
	Sfx.play("dash", -3.0)


func _end_dash() -> void:
	velocity.x = dash_dir.x * SPEED
	velocity.y = 0.0
	# 발밑에 쿨타임 막대: 공중이면 바로 밟을 수 있는 발판이 된다
	var feet := global_position.y + SIZE.y * 0.5
	var y := feet - 3.0 if is_on_floor() else feet + 3.0
	Game.main.spawn_cool_bar(Vector2(global_position.x, y), self)


func _kick_overlaps() -> void:
	for b in kickbox.get_overlapping_bodies():
		if b == self or kicked.has(b) or not b.has_method("kick"):
			continue
		kicked[b] = true
		b.kick(Vector2(dash_dir.x, -0.7).normalized())
		Game.stats.kicks += 1
		Sfx.play("hit", -4.0, 1.3)


func _on_bullet(b: Node) -> void:
	if not is_instance_valid(b) or not (b is Bullet) or b.reflected:
		return
	if hurt(b.dmg, b.global_position):
		b.pop()


## 맞음. 체력은 아직 그대로고, 빨간 숫자가 튀어나온다. 안 맞았으면 false (대시 중, 막 맞은 직후)
func hurt(dmg: int, from: Vector2) -> bool:
	if Game.state != Game.State.PLAYING or invuln > 0.0 or dash_t > 0.0:
		return false
	invuln = INVULN
	Game.main.spawn_pending(dmg, global_position + Vector2(0, -20), from)
	velocity += Vector2(signf(global_position.x - from.x) * 90.0, -80.0)
	Sfx.play("hurt")
	Game.hitstop(0.06, 0.1)
	if Game.fx:
		Game.fx.shake(3.0)
	return true


# --- 그리기: 기본 프로필 사진 사람 ---

const HEAD := [Rect2(-3, -12, 6, 1), Rect2(-4, -11, 8, 6), Rect2(-3, -5, 6, 1)]
const BODY := [Rect2(-4, -3, 8, 1), Rect2(-6, -2, 12, 1), Rect2(-7, -1, 14, 7)]


func _draw() -> void:
	for g in ghosts:
		var gp: Vector2 = g[0] - global_position
		var a: float = g[1] / 0.18 * 0.4
		for r in HEAD + BODY:
			draw_rect(Rect2(r.position + gp, r.size), Color(Game.BLUE, a))
	if invuln > 0.0 and int(invuln * 20.0) % 2 == 0:
		return
	var dead := Game.state == Game.State.DYING
	var col := Color(0.78, 0.78, 0.84) if not dead else Color(0.45, 0.43, 0.5)
	var dark := Color(0.08, 0.07, 0.12)
	var sy := 1.0 - squash * 0.25
	var sx := 1.0 + squash * 0.2
	draw_set_transform(Vector2(0, 12.0 * (1.0 - sy)), 0.0, Vector2(sx, sy))
	var step := int(walk_t * 2.0) % 2 if is_on_floor() and absf(velocity.x) > 10.0 else -1
	var legs := [Rect2(-5, 6, 4, 6), Rect2(1, 6, 4, 6)]
	if step == 0:
		legs[0] = Rect2(-5, 6, 4, 4)
	elif step == 1:
		legs[1] = Rect2(1, 6, 4, 4)
	if not is_on_floor():
		legs = [Rect2(-5, 6, 4, 4), Rect2(1, 6, 4, 6)]
	var parts: Array = HEAD + BODY + legs
	# 림라이트: 어두운 배경에서도 사람이 바로 보이게 밝은 테두리를 한 겹 더
	var rim := Color(0.65, 0.7, 1.0, 0.55) if not dead else Color(0.5, 0.4, 0.5, 0.4)
	for r in parts:
		draw_rect(r.grow(2.0), rim)
	for r in parts:
		draw_rect(r.grow(1.0), dark)
	for r in parts:
		draw_rect(r, col)
	# 눈 (보는 쪽으로 한 칸)
	var ex := 1.0 if facing > 0.0 else -1.0
	if dead:
		for e in [-3.0, 2.0]:
			draw_rect(Rect2(e + ex - 1.0, -10, 1, 1), dark)
			draw_rect(Rect2(e + ex + 1.0, -10, 1, 1), dark)
			draw_rect(Rect2(e + ex, -9, 1, 1), dark)
			draw_rect(Rect2(e + ex - 1.0, -8, 1, 1), dark)
			draw_rect(Rect2(e + ex + 1.0, -8, 1, 1), dark)
	else:
		draw_rect(Rect2(-3 + ex, -9, 1, 2), dark)
		draw_rect(Rect2(2 + ex, -9, 1, 2), dark)
	draw_set_transform(Vector2.ZERO)
