class_name Player
extends CharacterBody2D
## 나. 기본 프로필 사진처럼 생긴 회색 사람.
## A/D 이동, W·Space 점프, Shift 대시. 대시 중에는 안 맞고, 지나가는 숫자·글자를 걷어찬다.
## 대시가 끝나면 발밑에 쿨타임 막대가 생긴다 (차오르는 동안 밟을 수 있는 발판).
## 맞으면 체력이 바로 줄지 않고 빨간 숫자가 머리 위로 튀어나온다 (main.spawn_pending).
## 박살 난 팝업의 분홍 띠 조각을 갖다 대 주면 잠깐 검으로 쥔다: 그동안 좌클릭은 커서 쪽 부채꼴 베기.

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
# 팝업 조각 검
const BLADE_REACH := 50.0     # 베는 거리 (몸 한가운데부터). 그려지는 칼끝·잔상 바깥선과 맞춘다
const BLADE_ARC := 1.2        # 부채꼴 반각 (라디안, 약 70도)
const SWING_TIME := 0.12
const SWING_CD := 0.22
const TRAIL_FADE := 0.14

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
var blade_t := 0.0       # 조각 검을 쥐고 있는 남은 시간 (0이면 맨손)
var swing_t := -1.0      # 휘두른 지 얼마나 됐나 (음수면 안 휘두르는 중)
var swing_ang := 0.0
var swing_side := 1.0    # 휘두르는 방향. 휘두를 때마다 반대로 (왕복)
var swing_cd := 0.0
var swings := 0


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
	_update_blade(delta)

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


# --- 팝업 조각 검 ---

func has_blade() -> bool:
	return blade_t > 0.0


## 주먹 자리: 몸 앞쪽 가장자리
func _hand_pos() -> Vector2:
	return global_position + Vector2(facing * 7.0, 2.0)


func _update_blade(delta: float) -> void:
	swing_cd = maxf(0.0, swing_cd - delta)
	if swing_t >= 0.0:
		swing_t += delta
		if swing_t > SWING_TIME + TRAIL_FADE:
			swing_t = -1.0
	if blade_t <= 0.0:
		return
	if Game.state != Game.State.PLAYING:
		blade_t = 0.0
		return
	blade_t -= delta
	if blade_t <= 0.0:
		blade_t = 0.0
		Sfx.play("crack", -2.0, 0.9)
		if Game.fx:
			Game.fx.debris(_hand_pos() + Vector2(facing * 10.0, -10.0), Game.PINK, 8, 120.0)
			Game.fx.float_text(global_position + Vector2(0, -30), "뚝", Game.PINK)


## 팝업 조각을 받아 쥔다 (ad_strip.gd가 부른다). 이미 쥐고 있으면 새 걸로 시간만 다시
func grip_blade(_from: Vector2) -> void:
	var fresh := blade_t <= 0.0
	blade_t = Game.BLADE_TIME
	swing_cd = 0.0
	Game.stats.blades += 1
	Sfx.play("snap", 0.0, 0.85)
	Sfx.play("grab", -4.0, 0.8)
	Game.hitstop(0.03, 0.05)
	if Game.fx:
		Game.fx.burst(_hand_pos(), Game.PINK, 8, 90.0)
	if fresh:
		Game.show_hint("swing", self, "lmb", Vector2(0, -34), func(): return swings > 0, func(): return blade_t > 0.0)


## 커서 쪽으로 부채꼴 베기 (손이 좌클릭에서 부른다)
func swing_at(point: Vector2) -> void:
	if blade_t <= 0.0 or swing_cd > 0.0 or Game.state != Game.State.PLAYING or not can_control():
		return
	var c := global_position
	var d := point - c
	if d.length() < 2.0:
		d = Vector2(facing, 0)
	if absf(d.x) > 2.0:
		facing = signf(d.x)
	swing_ang = d.angle()
	swing_side = -swing_side
	swing_t = 0.0
	swing_cd = SWING_CD
	swings += 1
	Sfx.play("swish", -2.0)
	_slash(c, swing_ang)


## 부채꼴 안을 고르게 찍은 점들 (팝업·광고창이 이 중 하나라도 품으면 베인다)
func _fan_points(c: Vector2, ang: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 9:
		var a := ang + BLADE_ARC * (i / 4.0 - 1.0)
		for r in [10.0, 22.0, 34.0, 44.0, BLADE_REACH]:
			out.append(c + Vector2.from_angle(a) * r)
	return out


func _in_fan(c: Vector2, ang: float, p: Vector2) -> bool:
	var d := p - c
	var l := d.length()
	if l > BLADE_REACH + 6.0:
		return false
	return l < 12.0 or absf(angle_difference(ang, d.angle())) <= BLADE_ARC + 0.15


func _slash(c: Vector2, ang: float) -> void:
	var pts := _fan_points(c, ang)
	var dir := Vector2.from_angle(ang)
	var hits := 0
	var q := PhysicsShapeQueryParameters2D.new()
	var circ := CircleShape2D.new()
	circ.radius = BLADE_REACH + 6.0
	q.shape = circ
	q.transform = Transform2D(0.0, c)
	q.collision_mask = Game.L_BULLET | Game.L_SOLID
	for r in get_world_2d().direct_space_state.intersect_shape(q, 32):
		var o = r.collider
		if not is_instance_valid(o) or o.is_queued_for_deletion():
			continue
		if o is Bullet:
			if not o.reflected and _in_fan(c, ang, o.global_position):
				_deflect(o, dir)
				hits += 1
		elif o is PopupAd:
			if not o.crushed and not o.held and _any_inside(o, pts):
				if Game.fx:
					Game.fx.cut(o.global_position, _cut_angle(c, o.global_position), 60.0)
				o.crush("반토막", false)
				hits += 1
	var b = Game.boss
	if is_instance_valid(b) and b.is_open():
		var br := Rect2(b.global_position - Boss.SIZE * 0.5, Boss.SIZE)
		for p in pts:
			if br.has_point(p):
				# 내려찍고 바닥에 박혀 있을 때가 제일 아프다
				var big: bool = b.state == Boss.SLAM_LAND or b.state == Boss.SLAM_BACK
				b.take_hit(Game.BLADE_BIG if big else Game.BLADE_DMG, p, 20.0 if big else 5.0)
				if Game.fx:
					Game.fx.burst(p, Game.LINE if big else Game.PINK, 10 if big else 5, 180.0)
					Game.fx.cut(p, _cut_angle(c, p), 44.0 if big else 28.0)
				hits += 1
				break
	if hits > 0:
		Game.stats.slashes += 1
		Sfx.play("slash", 0.0, randf_range(0.95, 1.1))
		Game.hitstop(0.035, 0.05)
		if Game.fx:
			Game.fx.shake(2.5, dir)


## 칼이 그 점을 지나가는 방향 (벤 자리 선 방향)
func _cut_angle(c: Vector2, p: Vector2) -> float:
	return (p - c).angle() + swing_side * PI * 0.5


func _any_inside(o: UiBody, pts: PackedVector2Array) -> bool:
	var r := o.rect()
	for p in pts:
		if r.has_point(o.to_local(p)):
			return true
	return false


## 벤 총알은 광고창 쪽으로 되돌아간다
func _deflect(o: Bullet, dir: Vector2) -> void:
	o.reflected = true
	o.life = 1.6
	var b = Game.boss
	var to: Vector2 = (b.global_position - o.global_position) if is_instance_valid(b) and b.is_open() else dir
	o.linear_velocity = to.normalized() * 480.0
	o.queue_redraw()
	Game.stats.deflects += 1
	Sfx.play("block", -2.0, 1.4)
	if Game.fx:
		Game.fx.burst(o.global_position, Game.ACCENT, 6, 110.0)
		Game.fx.cut(o.global_position, _cut_angle(global_position, o.global_position), 16.0)


static func _ease_out(k: float) -> float:
	return k * (2.0 - k)


## 손에 쥔 검과 휘두른 자리. 쉴 때는 몸 앞에서 위로 비스듬히 세워 든다
func _draw_blade() -> void:
	if blade_t <= 0.0 and swing_t < 0.0:
		return
	var hand := Vector2(facing * 7.0, 2.0)
	var rest := -1.0 if facing > 0.0 else PI + 1.0
	var a0 := swing_ang - swing_side * BLADE_ARC
	var a_end := swing_ang + swing_side * BLADE_ARC
	var ang := rest
	if swing_t >= 0.0:
		var k := _ease_out(clampf(swing_t / SWING_TIME, 0.0, 1.0))
		ang = lerpf(a0, a_end, k)
		var tail := a0
		if swing_t > SWING_TIME:
			tail = lerpf(a0, a_end, clampf((swing_t - SWING_TIME) / TRAIL_FADE, 0.0, 1.0))
		elif absf(ang - a0) > 1.8:
			tail = ang - swing_side * 1.8
		_draw_smear(hand, tail, ang)
		if swing_t > SWING_TIME:
			ang = lerp_angle(a_end, rest, clampf((swing_t - SWING_TIME) / TRAIL_FADE, 0.0, 1.0))
	if blade_t <= 0.0:
		return
	if blade_t < 0.8 and int(blade_t * 12.0) % 2 == 0:
		return
	# 왼쪽을 겨누면 위아래를 뒤집어서 밝은 날등이 늘 위로
	var flip := 1.0 if cos(ang) >= 0.0 else -1.0
	draw_set_transform(hand, ang, Vector2(1.0, flip))
	draw_texture(BladeArt.tex(), -BladeArt.GRIP)
	draw_set_transform(Vector2.ZERO)
	# 주먹: 몸과 같은 색·테두리
	var fist := Rect2(hand - Vector2(1, 1), Vector2(3, 3))
	draw_rect(fist.grow(2.0), Color(0.65, 0.7, 1.0, 0.55))
	draw_rect(fist.grow(1.0), Color(0.08, 0.07, 0.12))
	draw_rect(fist, Color(0.78, 0.78, 0.84))


## 휘두른 자리: 칼끝 쪽이 두껍고 꼬리로 갈수록 가는 초승달. 반투명 없이 세 겹 단색
func _draw_smear(hand: Vector2, tail: float, head: float) -> void:
	if absf(head - tail) < 0.06:
		return
	var r_out := BladeArt.reach() + 3.0
	var layers := [[1.0, BladeArt.PD], [0.62, BladeArt.P], [0.3, BladeArt.W]]
	for layer in layers:
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		var n := 12
		for i in n + 1:
			var u := float(i) / n
			var a := lerpf(tail, head, u)
			var th: float = lerpf(1.0, 13.0, u * u) * layer[0]
			if layer[0] < 0.5 and u < 0.25:
				th = 0.0
			outer.append(hand + Vector2.from_angle(a) * r_out)
			inner.append(hand + Vector2.from_angle(a) * (r_out - maxf(th, 0.6)))
		var poly := outer.duplicate()
		for i in range(inner.size() - 1, -1, -1):
			poly.append(inner[i])
		draw_colored_polygon(poly, layer[1])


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
		_draw_blade()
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
	_draw_blade()
