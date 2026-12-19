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
var blade_uses := 0      # 지금 쥔 조각을 다 쓰고 나서 남는 쥘 횟수 (0이면 이번이 마지막 = 이빠진 조각)
var calm_t := 0.0        # 검을 쥐고 안 휘두른 시간
var sag := 0.0           # 0 = 치켜듦, 1 = 칼끝을 바닥에 툭 기댐
var sag_v := 0.0
var drag_t := 0.0
var look := 0            # 비교용: 0 지금(선택 박스), 1 수호대원, 2 말랑 선택 박스, 3 커서·브래킷
var anim_t := 0.0
var head_off := Vector2.ZERO   # 몸에 늦게 따라오는 머리 (스프링)
var head_v := Vector2.ZERO
var prev_vel := Vector2.ZERO
var blink := 2.0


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
		velocity.y = minf(velocity.y + GRAVITY * Game.grav_k * delta, MAX_FALL)
		var acc := ACCEL if is_on_floor() else AIR_ACCEL
		var charged := Game.charge_t > 0.0
		if absf(ix) > 0.01:
			velocity.x = move_toward(velocity.x, ix * SPEED * (1.5 if charged else 1.0), acc * (1.4 if charged else 1.0) * delta)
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
			velocity.y = JUMP_V * (1.12 if charged else 1.0)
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
	# 과충전: 잔상과 번개
	if Game.charge_t > 0.0:
		if absf(velocity.x) > 60.0 and int(Game.now * 30.0) % 3 == 0:
			ghosts.append([global_position, 0.14])
		if Game.fx and randf() < 0.12:
			Game.fx.zap(global_position + Vector2(randf_range(-6.0, 6.0), randf_range(-10.0, 6.0)),
				global_position + Vector2.from_angle(randf() * TAU) * randf_range(12.0, 22.0), Game.ACCENT, 0.08)
	for g in ghosts:
		g[1] -= delta
	ghosts = ghosts.filter(func(g): return g[1] > 0.0)
	_anim(delta)
	queue_redraw()


## 말랑함: 머리가 몸 움직임에 한 박자 늦게 따라오고(가속도 반대로 밀림) 출렁이다 멈춘다. 눈 깜빡임
func _anim(delta: float) -> void:
	anim_t += delta
	blink -= delta
	if blink < -0.1:
		blink = randf_range(1.8, 4.2)
	var dv := velocity - prev_vel
	prev_vel = velocity
	if dash_t <= 0.0:
		head_v -= dv * 0.045
	var lean := facing * 1.0 if is_on_floor() and absf(velocity.x) > 40.0 else 0.0
	head_v += ((Vector2(lean, 0) - head_off) * 320.0 - head_v * 11.0) * delta
	head_off += head_v * delta
	head_off = head_off.clamp(Vector2(-2.5, -2.5), Vector2(2.5, 2.5))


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
	if Game.charge_t > 0.0:
		dash_ready = true   # 과충전: 쿨타임 없음 (발판도 안 생긴다)
		return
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
	_update_sag(delta)
	blade_t -= delta
	if blade_t <= 0.0:
		blade_t = 0.0
		if blade_uses > 0:
			_drop_piece()
		else:
			Sfx.play("crack", -2.0, 0.9)
			if Game.fx:
				Game.fx.debris(_hand_pos() + Vector2(facing * 10.0, -10.0), Game.PINK, 8, 120.0)
				Game.fx.float_text(global_position + Vector2(0, -30), "뚝", Game.PINK)


## 안 휘두르고 있으면 잠깐 뒤 칼끝이 무게에 처져 바닥에 툭 기댄다. 그대로 걸으면 칼끝이 바닥에 끌린다
func _update_sag(delta: float) -> void:
	if swing_t >= 0.0:
		calm_t = 0.0
	else:
		calm_t += delta
	var down := calm_t > 0.45 and is_on_floor()
	if not down:
		sag = move_toward(sag, 0.0, delta * 8.0)
		sag_v = 0.0
		return
	if sag >= 1.0 and sag_v == 0.0:
		# 끌기
		if absf(velocity.x) > 30.0:
			drag_t -= delta
			if drag_t <= 0.0:
				drag_t = 0.09
				if Game.fx:
					Game.fx.burst(_blade_tip(), Game.TEXT if randf() < 0.5 else Game.PINK, 2, 50.0, 1.0)
		return
	sag_v += 26.0 * delta
	sag += sag_v * delta
	if sag >= 1.0:
		sag = 1.0
		if sag_v > 2.5:
			sag_v = -sag_v * 0.28   # 툭 하고 살짝 튄다
			Sfx.play("land", -10.0, 1.6)
			if Game.fx:
				Game.fx.dust(_blade_tip(), 8.0, 3)
		else:
			sag_v = 0.0


## 쉬는 자세 각도 (치켜듦 ~ 바닥에 기댐)
func _rest_angle() -> float:
	var up := -1.0
	var tip_down := asin(clampf(10.0 / _blade_reach(), 0.0, 1.0))   # 손(배꼽 아래)에서 바닥까지 10
	var a := lerpf(up, tip_down, clampf(sag, 0.0, 1.0))
	return a if facing > 0.0 else PI - a


func _blade_reach() -> float:
	return BladeArt.reach(blade_uses <= 0)


func _blade_tip() -> Vector2:
	return _hand_pos() + Vector2.from_angle(_rest_angle()) * _blade_reach()


## 3초가 끝났는데 한 번 더 쓸 수 있는 조각: 이가 빠진 채 손에서 떨어진다 (다시 주워서 쥘 수 있다)
func _drop_piece() -> void:
	var s := AdStrip.new()
	s.uses = blade_uses
	var a := _rest_angle()
	s.position = _hand_pos() + Vector2.from_angle(a) * 18.0
	s.rotation = a if facing > 0.0 else a - PI
	s.linear_velocity = Vector2(facing * 50.0, -110.0)
	s.angular_velocity = facing * 4.0
	Game.main.spawn.call_deferred(s)
	Sfx.play("land", -4.0, 1.4)
	Sfx.play("crack", -10.0, 1.3)


## 팝업 조각을 받아 쥔다 (ad_strip.gd가 부른다). 이미 쥐고 있으면 새 걸로 시간만 다시
func grip_blade(_from: Vector2, uses_left := 0) -> void:
	var fresh := blade_t <= 0.0
	blade_t = Game.BLADE_TIME
	blade_uses = uses_left
	swing_cd = 0.0
	calm_t = 0.0
	sag = 0.0
	sag_v = 0.0
	Game.stats.blades += 1
	Sfx.play("snap", 0.0, 0.85)
	Sfx.play("grab", -4.0, 0.8)
	Game.hitstop(0.03, 0.05)
	if Game.fx:
		Game.fx.burst(_hand_pos(), Game.PINK, 8, 90.0)
	if fresh:
		Game.show_hint("swing", self, "lmb", Vector2(0, -34), func(): return swings > 0, func(): return blade_t > 0.0)


## 작업 관리자가 쥐고 있는 검을 강제 종료한다 (부러져 없어짐)
func end_blade() -> void:
	if blade_t <= 0.0:
		return
	blade_t = 0.0
	blade_uses = 0
	Sfx.play("crack", -2.0, 0.8)
	if Game.fx:
		Game.fx.debris(_hand_pos() + Vector2(facing * 10.0, -10.0), Game.PINK, 8, 120.0)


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
	calm_t = 0.0
	sag = 0.0
	sag_v = 0.0
	Sfx.play("swish", -2.0)
	_slash(c, swing_ang)


## 부채꼴 안을 고르게 찍은 점들 (팝업·광고창이 이 중 하나라도 품으면 베인다)
func _fan_points(c: Vector2, ang: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 9:
		var a := ang + BLADE_ARC * (i / 4.0 - 1.0)
		for r in [10.0, 22.0, 34.0, 44.0, _hit_reach()]:
			out.append(c + Vector2.from_angle(a) * r)
	return out


func _in_fan(c: Vector2, ang: float, p: Vector2) -> bool:
	var d := p - c
	var l := d.length()
	if l > _hit_reach() + 6.0:
		return false
	return l < 12.0 or absf(angle_difference(ang, d.angle())) <= BLADE_ARC + 0.15


func _slash(c: Vector2, ang: float) -> void:
	var pts := _fan_points(c, ang)
	var dir := Vector2.from_angle(ang)
	var hits := 0
	var q := PhysicsShapeQueryParameters2D.new()
	var circ := CircleShape2D.new()
	circ.radius = _hit_reach() + 6.0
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


## 베는 거리 (몸 한가운데부터). 이빠진 조각은 그만큼 짧다
func _hit_reach() -> float:
	return BLADE_REACH - (BladeArt.CHIP if blade_uses <= 0 else 0.0)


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
	var rest := _rest_angle()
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
	draw_texture(BladeArt.tex(blade_uses <= 0), -BladeArt.GRIP)
	draw_set_transform(Vector2.ZERO)
	# 주먹: 흰 장갑, 몸과 같은 테두리
	var dead := Game.state == Game.State.DYING
	if look == 3:
		_draw_clamp(hand, ang, flip, dead)
		return
	if look > 0:
		var g := _oval(hand + Vector2(0.5, 0.5), 2.0, 2.0)
		_poly(g, 2.0, RIM if not dead else Color(0.42, 0.36, 0.48))
		_poly(g, 1.0, OUTLINE)
		draw_colored_polygon(g, _dim(GLOVE, dead))
		return
	var fist := Rect2(hand - Vector2(1, 1), Vector2(3, 3))
	draw_rect(fist.grow(2.0), RIM if not dead else Color(0.42, 0.36, 0.48))
	draw_rect(fist.grow(1.0), OUTLINE)
	draw_rect(fist, GLOVE if not dead else Color(0.55, 0.53, 0.58))


## 휘두른 자리: 칼끝 쪽이 두껍고 꼬리로 갈수록 가는 초승달.
## 안쪽은 옅게 깔고(어두운 배경에 묻히는 쪽), 칼날이 지나간 바깥 선만 밝게 해서 베는 선이 또렷하게
func _draw_smear(hand: Vector2, tail: float, head: float) -> void:
	if absf(head - tail) < 0.06:
		return
	var r_out := _blade_reach() + 3.0
	# [두께 비율 (0이면 바깥 선), 색, 꼬리 쪽 어디부터 그리나]
	var layers := [[1.0, Color(BladeArt.P, 0.2), 0.0], [0.32, BladeArt.P, 0.35], [0.0, Color(1.0, 0.97, 0.93), 0.08]]
	for layer in layers:
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		var n := 12
		var u0: float = layer[2]
		for i in n + 1:
			var u := lerpf(u0, 1.0, float(i) / n)
			var a := lerpf(tail, head, u)
			var th: float = lerpf(1.0, 14.0, u * u) * layer[0]
			if layer[0] == 0.0:
				th = 1.0 if u < 0.6 else 2.0   # 바깥 칼날 선: 칼끝 쪽만 두 칸
			outer.append(hand + Vector2.from_angle(a) * r_out)
			inner.append(hand + Vector2.from_angle(a) * (r_out - maxf(th, 1.0)))
		var poly := outer.duplicate()
		for i in range(inner.size() - 1, -1, -1):
			poly.append(inner[i])
		draw_colored_polygon(poly, layer[1])


# --- 그리기: 시스템 청소부 ---
## 머리가 선택 박스(점선이 돌고 모서리에 손잡이), 몸은 얇은 남색 슈트. 포인트 색은 청록 눈 하나 (분홍 칼날과 안 겹친다).
## 바깥 테두리를 밝게 한 겹 더 둘러서 어두운 남보라 바닥에서 안 묻히게 한다.
## 검을 들면 상체가 한 칸 뒤로 쏠리고(무게중심), 검 든 쪽 어깨가 솟고 팔이 주먹까지 내려온다.

const SUIT := Color(0.26, 0.28, 0.4)
const PANTS := Color(0.19, 0.2, 0.29)
const SCREEN := Color(0.1, 0.12, 0.22)       # 선택 박스 안쪽
const OUTLINE := Color(0.06, 0.05, 0.09)
const RIM := Color(0.66, 0.68, 0.92)          # 밝은 바깥 테두리
const EYE := Color(0.35, 0.95, 1.0)
const GLOVE := Color(0.94, 0.91, 0.85)   # 흰 장갑 (글자색)


## 검을 들면 상체가 뒤로 한 칸
func _lean() -> float:
	return -facing if blade_t > 0.0 else 0.0


func _head_rect() -> Rect2:
	return Rect2(-4 + _lean(), -14, 9, 9)


func _torso() -> Array:
	var bx := _lean()
	var t := [Rect2(-5 + bx, -3, 10, 2), Rect2(-4 + bx, -1, 8, 7)]
	if blade_t > 0.0:
		var sh := facing * 5.0 + bx
		var hx := facing * 7.0
		t.append(Rect2(sh - 2.0, -4, 4, 3))                              # 솟은 어깨
		t.append(Rect2(minf(sh, hx) - 1.0, -2, absf(hx - sh) + 2.0, 4))  # 팔
	return t


func _legs() -> Array:
	var legs := [Rect2(-5, 6, 3, 6), Rect2(2, 6, 3, 6)]
	var step := int(walk_t * 2.0) % 2 if is_on_floor() and absf(velocity.x) > 10.0 else -1
	if step == 0:
		legs[0] = Rect2(-5, 6, 3, 4)
	elif step == 1:
		legs[1] = Rect2(2, 6, 3, 4)
	if not is_on_floor():
		legs = [Rect2(-5, 6, 3, 4), Rect2(2, 6, 3, 6)]
	return legs


func _draw() -> void:
	if look == 3:
		_draw_cursor_guy()
		return
	if look > 0:
		_draw_soft()
		return
	for g in ghosts:
		var gp: Vector2 = g[0] - global_position
		var a: float = g[1] / 0.18 * 0.4
		for r in _torso() + [_head_rect()]:
			draw_rect(Rect2(r.position + gp, r.size), Color(Game.BLUE, a))
	if invuln > 0.0 and int(invuln * 20.0) % 2 == 0:
		_draw_blade()
		return
	var dead := Game.state == Game.State.DYING
	var suit := SUIT if not dead else Color(0.24, 0.23, 0.28)
	var pants := PANTS if not dead else Color(0.18, 0.17, 0.21)
	var rim := RIM if not dead else Color(0.42, 0.36, 0.48)
	var sy := 1.0 - squash * 0.25
	var sx := 1.0 + squash * 0.2
	draw_set_transform(Vector2(0, 12.0 * (1.0 - sy)), 0.0, Vector2(sx, sy))
	var parts := []
	for r in _torso():
		parts.append([r, suit])
	for r in _legs():
		parts.append([r, pants])
	for p in parts:
		draw_rect(p[0].grow(2.0), rim)
	for p in parts:
		draw_rect(p[0].grow(1.0), OUTLINE)
	for p in parts:
		draw_rect(p[0], p[1])
	_draw_head(dead, rim)
	draw_set_transform(Vector2.ZERO)
	_draw_blade()


## 선택 박스 머리: 점선이 돌고(개미 행렬) 네 모서리에 손잡이. 죽으면 점선이 멈추고 눈이 ×
func _draw_head(dead: bool, rim: Color) -> void:
	var r := _head_rect()
	var bx := _lean()
	var ex := 1.0 if facing > 0.0 else -1.0
	var dash := Game.TEXT if not dead else Color(0.5, 0.48, 0.56)
	draw_rect(r.grow(2.0), rim)
	draw_rect(r.grow(1.0), OUTLINE)
	draw_rect(r, SCREEN)
	var t := 0 if dead else int(Game.now * 10.0)
	var w := int(r.size.x)
	var h := int(r.size.y)
	for x in w:
		for y in [0, h - 1]:
			draw_rect(Rect2(r.position + Vector2(x, y), Vector2.ONE), dash if ((x + y + t) / 2) % 2 == 0 else OUTLINE)
	for y in range(1, h - 1):
		for x in [0, w - 1]:
			draw_rect(Rect2(r.position + Vector2(x, y), Vector2.ONE), dash if ((x + y + t) / 2) % 2 == 0 else OUTLINE)
	for c in [r.position, Vector2(r.end.x - 1.0, r.position.y), Vector2(r.position.x, r.end.y - 1.0), r.end - Vector2.ONE]:
		draw_rect(Rect2(c - Vector2(1, 1), Vector2(3, 3)), OUTLINE)
		draw_rect(Rect2(c, Vector2.ONE), dash)
	# 눈 (보는 쪽으로 한 칸)
	if dead:
		for e in [-2.0, 1.0]:
			var x: float = e + ex + bx
			var c := Color(0.45, 0.5, 0.55)
			draw_rect(Rect2(x - 1.0, -12, 1, 1), c)
			draw_rect(Rect2(x + 1.0, -12, 1, 1), c)
			draw_rect(Rect2(x, -11, 1, 1), c)
			draw_rect(Rect2(x - 1.0, -10, 1, 1), c)
			draw_rect(Rect2(x + 1.0, -10, 1, 1), c)
	else:
		draw_rect(Rect2(-2 + ex + bx, -11, 1, 2), EYE)
		draw_rect(Rect2(1 + ex + bx, -11, 1, 2), EYE)


# --- 말랑 몸 (후보) ---
## 큰 머리·짧은 몸·뭉툭한 손발. 모양은 전부 다각형(타원)이라 늘이고 찌그러뜨려도 픽셀로 깔끔하게 찍힌다.
## 밝은 바깥 테두리는 몸 전체에 한 번, 어두운 테두리는 부위마다 (손이 몸 앞에 오면 손 둘레에 선이 생긴다).

const S_SKIN := Color(1.0, 0.86, 0.72)
const S_SUIT := Color(0.22, 0.7, 0.78)
const S_SUIT_D := Color(0.14, 0.47, 0.58)
const S_CAP := Color(0.3, 0.84, 0.9)
const S_SHOE := Color(0.24, 0.2, 0.34)
const S_BLUSH := Color(1.0, 0.55, 0.6)
const B_SUIT := Color(0.26, 0.28, 0.4)


static func _oval(c: Vector2, rx: float, ry: float, a0 := 0.0, a1 := TAU, n := 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var full := a1 - a0 >= TAU - 0.001
	var steps := n if full else n + 1
	for i in steps:
		var a := a0 + (a1 - a0) * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func _bar(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var d := (b - a).normalized() if a.distance_to(b) > 0.01 else Vector2.RIGHT
	var n := d.orthogonal() * w * 0.5
	return PackedVector2Array([a + n, b + n, b - n, a - n])


func _poly(p: PackedVector2Array, grow: float, col: Color) -> void:
	if grow <= 0.0:
		draw_colored_polygon(p, col)
		return
	for q in Geometry2D.offset_polygon(p, grow, Geometry2D.JOIN_ROUND):
		if not Geometry2D.is_polygon_clockwise(q):
			draw_colored_polygon(q, col)


static func _dim(c: Color, dead: bool) -> Color:
	return c if not dead else c.lerp(Color(0.45, 0.43, 0.5), 0.7).darkened(0.2)


## 부위 목록: [다각형, 색]. 뒤에 있는 것부터
func _soft_parts(dead: bool) -> Array:
	var f := facing
	var hold := blade_t > 0.0
	var bx := -f if hold else 0.0
	var moving := is_on_floor() and absf(velocity.x) > 10.0
	var air := not is_on_floor() and dash_t <= 0.0
	var ph := walk_t * TAU
	var breath := sin(anim_t * TAU / 1.5) if not moving and not air else 0.0
	var bob := -absf(sin(ph)) * 1.2 if moving else breath * 0.4
	var body_c := Vector2(bx * 0.6, 3.6 + bob)
	var head_c := Vector2(bx, -6.0 + bob * 0.6 + breath * 0.3) + head_off
	var suit := S_SUIT if look == 1 else B_SUIT
	var suit_d := S_SUIT_D if look == 1 else Color(0.19, 0.2, 0.29)
	var parts := []
	# 발: 걸으면 번갈아 앞뒤로 차고 들린다. 공중에선 하나 접기
	var feet := [Vector2(-2.6, 10.6), Vector2(2.6, 10.6)]
	if moving:
		for i in 2:
			var s := sin(ph + PI * i)
			feet[i] += Vector2(s * 2.6 * f, -maxf(0.0, cos(ph + PI * i)) * 2.2)
	elif air:
		feet[0] += Vector2(-0.6, -2.0) if velocity.y < 0.0 else Vector2(-1.0, -0.6)
		feet[1] += Vector2(0.6, 0.0) if velocity.y < 0.0 else Vector2(1.2, -1.6)
	# 손: 걸을 때 발과 반대로 흔들고, 뛰어오르면 위로, 떨어지면 허우적
	var hands := [body_c + Vector2(-5.2, 0.6), body_c + Vector2(5.2, 0.6)]
	if moving:
		hands[0] += Vector2(-sin(ph) * 2.2 * f, 0)
		hands[1] += Vector2(sin(ph) * 2.2 * f, 0)
	elif air:
		var up := -4.5 if velocity.y < 0.0 else -3.0 + sin(anim_t * 30.0) * 1.0
		hands[0] += Vector2(-1.0, up)
		hands[1] += Vector2(1.0, up)
	else:
		hands[0].y += breath * 0.3
		hands[1].y += breath * 0.3
	hands[0] += head_off * 0.5
	hands[1] += head_off * 0.5
	var back := 0 if f > 0.0 else 1      # 보는 쪽 반대편 손이 몸 뒤
	parts.append([_oval(hands[back], 1.7, 1.7), _dim(GLOVE, dead)])
	# 다리 (몸통에서 발까지 짧은 막대)
	for i in 2:
		var hip := body_c + Vector2(-2.0 if i == 0 else 2.0, 3.0)
		parts.append([_bar(hip, feet[i] - Vector2(0, 0.8), 2.4), _dim(suit_d, dead)])
	for i in 2:
		parts.append([_oval(feet[i] + Vector2(f * 0.6, 0), 2.3, 1.5), _dim(S_SHOE, dead)])
	# 몸통: 숨 쉬면 살짝 부풀고, 착지 반동에 따라 납작
	parts.append([_oval(body_c, 4.6, 4.2 + breath * 0.25), _dim(suit, dead)])
	if hold:
		var sh := body_c + Vector2(f * 3.2, -1.5)
		parts.append([_bar(sh, Vector2(f * 7.0, 2.0), 2.6), _dim(suit, dead)])
	else:
		parts.append([_oval(hands[1 - back], 1.7, 1.7), _dim(GLOVE, dead)])
	# 머리
	if look == 1:
		parts.append([_oval(head_c, 6.6, 6.0, 0.0, TAU, 22), _dim(S_SKIN, dead)])
		# 모자: 머리 위쪽 덮개 + 보는 쪽 챙
		parts.append([_oval(head_c + Vector2(0, -0.6), 6.9, 6.2, PI + 0.32, TAU - 0.32, 14), _dim(S_CAP, dead)])
		var vy := head_c.y - 2.2
		parts.append([_bar(Vector2(head_c.x + f * 3.0, vy), Vector2(head_c.x + f * 9.0, vy + 0.4), 2.0), _dim(S_CAP.darkened(0.15), dead)])
	else:
		var sq := 1.0 + clampf(head_off.y, -2.0, 2.0) * 0.06
		var hw := 5.0 / sq
		var hh := 5.0 * sq
		var r := PackedVector2Array()
		for k in 4:   # 둥근 네모
			var cx := head_c.x + (hw - 1.6) * (1.0 if k == 0 or k == 3 else -1.0)
			var cy := head_c.y + (hh - 1.6) * (1.0 if k < 2 else -1.0)
			r.append_array(_oval(Vector2(cx, cy), 1.6, 1.6, k * PI * 0.5, (k + 1) * PI * 0.5, 3))
		parts.append([r, _dim(SCREEN, dead)])
	return parts


func _draw_soft() -> void:
	var dead := Game.state == Game.State.DYING
	for g in ghosts:
		var gp: Vector2 = g[0] - global_position
		var a: float = g[1] / 0.18 * 0.4
		draw_colored_polygon(_oval(gp + Vector2(0, -6), 6.6, 6.0), Color(Game.BLUE, a))
		draw_colored_polygon(_oval(gp + Vector2(0, 3.6), 4.6, 4.2), Color(Game.BLUE, a))
	if invuln > 0.0 and int(invuln * 20.0) % 2 == 0:
		_draw_blade()
		return
	var sy := 1.0 - squash * 0.25
	var sx := 1.0 + squash * 0.2
	draw_set_transform(Vector2(0, 12.0 * (1.0 - sy)), 0.0, Vector2(sx, sy))
	var parts := _soft_parts(dead)
	var rim := RIM if not dead else Color(0.42, 0.36, 0.48)
	for p in parts:
		_poly(p[0], 2.0, rim)
	for p in parts:
		_poly(p[0], 1.0, OUTLINE)
		draw_colored_polygon(p[0], p[1])
	_soft_face(dead)
	draw_set_transform(Vector2.ZERO)
	_draw_blade()


func _soft_face(dead: bool) -> void:
	var f := facing
	var hold := blade_t > 0.0
	var bx := -f if hold else 0.0
	var moving := is_on_floor() and absf(velocity.x) > 10.0
	var air := not is_on_floor() and dash_t <= 0.0
	var breath := sin(anim_t * TAU / 1.5) if not moving and not air else 0.0
	var bob := -absf(sin(walk_t * TAU)) * 1.2 if moving else breath * 0.4
	var hc := Vector2(bx, -6.0 + bob * 0.6 + breath * 0.3) + head_off
	var ex := roundf(hc.x + f * 1.4)
	var ey := roundf(hc.y + (0.0 if look == 1 else -0.5))
	var eye_col := OUTLINE if look == 1 else EYE
	var gap := 2.0 if look == 1 else 1.5
	if look == 2:
		_marquee(hc, dead)
	var swinging := swing_t >= 0.0 and swing_t < SWING_TIME + 0.1
	for side in [-1.0, 1.0]:
		var x: float = ex + side * gap - (1.0 if side < 0.0 else 0.0)
		if dead:
			var c := Color(0.35, 0.3, 0.4) if look == 1 else Color(0.45, 0.5, 0.55)
			for d in [Vector2(-1, -1), Vector2(1, -1), Vector2.ZERO, Vector2(-1, 1), Vector2(1, 1)]:
				draw_rect(Rect2(Vector2(x, ey) + d, Vector2.ONE), c)
		elif invuln > 0.0:
			# 맞음: > <
			var s: float = side
			draw_rect(Rect2(x - s, ey - 1, 1, 1), eye_col)
			draw_rect(Rect2(x, ey, 1, 1), eye_col)
			draw_rect(Rect2(x - s, ey + 1, 1, 1), eye_col)
		elif blink < 0.0 or swinging:
			draw_rect(Rect2(x - 0.0, ey + 1, 1 if not swinging else 2, 1), eye_col)
		else:
			draw_rect(Rect2(x, ey - 1, 1, 3 if look == 1 else 2), eye_col)
	if look == 1 and not dead:
		draw_rect(Rect2(ex - 4.0 * f - (1.0 if f < 0.0 else 0.0), ey + 2, 1, 1), S_BLUSH)
		draw_rect(Rect2(ex + 3.0 * f - (1.0 if f < 0.0 else 0.0), ey + 2, 1, 1), S_BLUSH)
		# 모자 배지: 작은 커서 (흰 세모)
		var b := Vector2(roundf(hc.x - f * 1.0), roundf(hc.y - 5.0))
		draw_rect(Rect2(b, Vector2(1, 3)), GLOVE)
		draw_rect(Rect2(b + Vector2(1, 1), Vector2(1, 2)), GLOVE)
		draw_rect(Rect2(b + Vector2(2, 2), Vector2(1, 1)), GLOVE)


## 말랑 선택 박스 머리의 점선과 손잡이
func _marquee(hc: Vector2, dead: bool) -> void:
	var sq := 1.0 + clampf(head_off.y, -2.0, 2.0) * 0.06
	var r := Rect2(roundf(hc.x - 5.0 / sq) + 1.0, roundf(hc.y - 5.0 * sq) + 1.0, roundf(10.0 / sq) - 2.0, roundf(10.0 * sq) - 2.0)
	var dash := Game.TEXT if not dead else Color(0.5, 0.48, 0.56)
	var t := 0 if dead else int(Game.now * 10.0)
	var w := int(r.size.x)
	var h := int(r.size.y)
	for x in w:
		for y in [0, h - 1]:
			if ((x + y + t) / 2) % 2 == 0:
				draw_rect(Rect2(r.position + Vector2(x, y), Vector2.ONE), dash)
	for y in range(1, h - 1):
		for x in [0, w - 1]:
			if ((x + y + t) / 2) % 2 == 0:
				draw_rect(Rect2(r.position + Vector2(x, y), Vector2.ONE), dash)


# --- 커서 가면 + 옷 (후보) ---
## 몸은 얇은 후드 롱티(천), 커서는 그 위에 얹힌 가면. 갑옷처럼 토막마다 테두리를 두르지 않고
## 바깥 실루엣에만 어두운 선 한 줄, 안쪽은 어깨 솔기·허리 끈 선만 얇게.
## 옷자락(밑단)과 소매 끝은 움직임에 늦게 따라온다: 걸으면 뒤로, 휘두르면 칼 궤적 쪽으로 끌리고, 맞으면 반대로 펄럭.
## 자세는 관절 좌표(오른쪽을 볼 때 기준)로 정해 두고, 왼쪽을 보면 좌우만 뒤집는다.

const C_LINE := Color(0.96, 0.97, 1.0)
const C_FILL := Color(0.09, 0.09, 0.17)
const C_EDGE := Color(0.03, 0.03, 0.06)
const C_CYAN := Color(0.35, 0.95, 1.0)
const C_PINK := Color(0.98, 0.5, 0.74)
const T_CLOTH := Color(0.5, 0.52, 0.72)        # 후드 롱티
const T_SHADE := Color(0.36, 0.37, 0.55)       # 뒤쪽 소매·안감
const T_SEAM := Color(0.33, 0.33, 0.5)         # 솔기·끈
const T_HOOD_IN := Color(0.12, 0.12, 0.2)
const T_PANTS := Color(0.26, 0.26, 0.38)
const T_SHOE := Color(0.9, 0.86, 0.78)
const HIT_GLITCH := 0.07      # 가면 껍데기가 깨져 있는 시간
const HIT_KNOCK := 0.14       # 몸이 뒤로 튕긴 시간
## 커서 가면. 0열이 보는 쪽, X = 흰 선, W = 속. 아래 꼬리가 목에 꽂힌다
const MASK := [
	"X......",
	"XX.....",
	"XWX....",
	"XWWX...",
	"XWWWX..",
	"XWWWWX.",
	"XWXWXXX",
	"XX.XWX.",
]

## head = 가면 아랫변 가운데, tilt = 가면 기울기(+ 앞으로), neck, sh = 어깨 [뒤, 앞], waist = 허리 가운데,
## hem = 밑단 [뒤, 앞], hip/knee/ankle = [뒤, 앞], heel/toe = [뒤, 앞], arm = [[어깨, 팔꿈치, 손] 뒤, 앞]
const POSES := {
	"idle": {
		"head": Vector2(0, -6), "tilt": 0.0, "neck": Vector2(0, -4),
		"sh": [Vector2(-3, -3), Vector2(3, -3)], "waist": Vector2(0, 1), "hem": [Vector2(-4, 5), Vector2(4, 5)],
		"hip": [Vector2(-1, 4), Vector2(2, 4)], "knee": [Vector2(-2, 7), Vector2(2, 7)], "ankle": [Vector2(-2, 10), Vector2(2, 10)],
		"heel": [Vector2(-3, 11), Vector2(1, 11)], "toe": [Vector2(-1, 11), Vector2(4, 11)],
		"arm": [[Vector2(-3, -3), Vector2(-4, 0), Vector2(-4, 3)], [Vector2(3, -3), Vector2(4, 0), Vector2(4, 3)]],
	},
	"hold": {
		"head": Vector2(-1, -6), "tilt": -0.5, "neck": Vector2(-1, -4),
		"sh": [Vector2(-4, -3), Vector2(2, -3)], "waist": Vector2(-0.5, 1), "hem": [Vector2(-4, 5), Vector2(4, 5)],
		"hip": [Vector2(-1, 4), Vector2(1, 4)], "knee": [Vector2(-2, 7), Vector2(3, 7)], "ankle": [Vector2(-3, 10), Vector2(3, 10)],
		"heel": [Vector2(-4, 11), Vector2(2, 11)], "toe": [Vector2(-2, 11), Vector2(5, 11)],
		"arm": [[Vector2(-4, -3), Vector2(2, 0), Vector2(6, 2)], [Vector2(2, -3), Vector2(5, -1), Vector2(7, 2)]],
	},
	# 휘두름: 뒷다리 뻗어 뒤꿈치로 버티고, 골반이 앞으로 돌고, 상체가 칼 쪽으로 숙여진다
	"swing": {
		"head": Vector2(4, -5), "tilt": 1.5, "neck": Vector2(3, -3),
		"sh": [Vector2(0, -2), Vector2(5, -2)], "waist": Vector2(1.5, 1.5), "hem": [Vector2(-3, 5), Vector2(5, 6)],
		"hip": [Vector2(-1, 4), Vector2(2, 5)], "knee": [Vector2(-4, 8), Vector2(4, 7)], "ankle": [Vector2(-6, 10), Vector2(4, 10)],
		"heel": [Vector2(-7, 11), Vector2(3, 11)], "toe": [Vector2(-5, 11), Vector2(7, 11)],
		"arm": [[Vector2(0, -2), Vector2(3, 1), Vector2(6, 2)], [Vector2(5, -2), Vector2(6, 0), Vector2(7, 2)]],
	},
	# 맞음: 상체째 뒤로 튕기고 목이 젖혀진다. 앞발 끝이 들린다
	"hit": {
		"head": Vector2(-3, -6), "tilt": -2.0, "neck": Vector2(-2, -4),
		"sh": [Vector2(-5, -3), Vector2(1, -4)], "waist": Vector2(-1, 1), "hem": [Vector2(-4, 5), Vector2(4, 5)],
		"hip": [Vector2(-1, 4), Vector2(1, 4)], "knee": [Vector2(-2, 7), Vector2(3, 7)], "ankle": [Vector2(-3, 10), Vector2(4, 10)],
		"heel": [Vector2(-4, 11), Vector2(3, 10)], "toe": [Vector2(-2, 11), Vector2(6, 9)],
		"arm": [[Vector2(-5, -3), Vector2(-7, -1), Vector2(-8, 1)], [Vector2(1, -4), Vector2(3, -6), Vector2(5, -7)]],
	},
}


func _pose_name() -> String:
	if invuln > INVULN - HIT_KNOCK:
		return "hit"
	if swing_t >= 0.0 and swing_t < SWING_TIME + 0.05:
		return "swing"
	if blade_t > 0.0:
		return "hold"
	return "idle"


func _fx(p: Vector2) -> Vector2:
	return Vector2(p.x * facing, p.y)


## 칼끝이 지금 움직이는 방향 (휘두르는 중이 아니면 0)과 세기
func _blade_motion() -> Vector2:
	if swing_t < 0.0 or swing_t > SWING_TIME + TRAIL_FADE:
		return Vector2.ZERO
	var k := _ease_out(clampf(swing_t / SWING_TIME, 0.0, 1.0))
	var ang := lerpf(swing_ang - swing_side * BLADE_ARC, swing_ang + swing_side * BLADE_ARC, k)
	var fade := 1.0 - clampf((swing_t - SWING_TIME) / TRAIL_FADE, 0.0, 1.0) if swing_t > SWING_TIME else 1.0
	return Vector2.from_angle(ang + swing_side * PI * 0.5) * fade


func _draw_cursor_guy() -> void:
	var dead := Game.state == Game.State.DYING
	var pose: Dictionary = POSES[_pose_name()]
	for g in ghosts:
		var gp: Vector2 = g[0] - global_position
		var a: float = g[1] / 0.18 * 0.5
		draw_rect(Rect2(gp + Vector2(-4, -12), Vector2(8, 17)), Color(Game.BLUE, a))
	var knock := invuln > INVULN - HIT_KNOCK
	if invuln > 0.0 and not knock and int(invuln * 20.0) % 2 == 0:
		_draw_blade()
		return
	var breath := 1.0 if _pose_name() == "idle" and fmod(anim_t, 1.4) > 0.9 else 0.0
	_draw_clothes(pose, dead, breath)
	_draw_mask(pose, dead, breath, invuln > INVULN - HIT_GLITCH)
	_draw_blade()


## 옷이 늦게 따라오는 양: [밑단 뒤, 밑단 앞, 소매 끝 자락]
func _cloth_flow() -> Array:
	var sway := Vector2(sin(anim_t * 2.4) * 0.4, 0)
	var lag := Vector2(clampf(-velocity.x * 0.02, -3.0, 3.0), clampf(-velocity.y * 0.006, -2.0, 2.0))
	var back := sway + lag
	var front := sway * 0.5 + lag * 0.6
	var cuff := Vector2.ZERO
	var m := _blade_motion()
	if m != Vector2.ZERO:
		# 칼 궤적 쪽으로 옷자락이 끌려가고, 소매 끝은 칼을 한 박자 늦게 따라온다 (궤적 반대쪽으로 늘어짐)
		front += m * 3.5
		back += m * 1.0 - Vector2(facing * 1.5, 0)
		cuff = -m * 5.0
	if invuln > INVULN - HIT_KNOCK:
		# 몸이 뒤로 튕기니 옷자락은 앞으로 남는다
		front += Vector2(facing * 2.0, -1.5)
		back += Vector2(facing * 1.0, -0.5)
	return [back, front, cuff]


## 후드 롱티: 실루엣에만 어두운 선. 뒤쪽 소매·다리 -> 바지 -> 롱티 -> 후드 -> 앞쪽 소매 순서
func _draw_clothes(pose: Dictionary, dead: bool, breath: float) -> void:
	var cloth := T_CLOTH if not dead else Color(0.4, 0.39, 0.44)
	var shade := T_SHADE if not dead else Color(0.3, 0.29, 0.34)
	var pants := T_PANTS if not dead else Color(0.24, 0.23, 0.28)
	var up := Vector2(0, breath)
	var hold := blade_t > 0.0
	var flow := _cloth_flow()
	var f := facing
	var neck := _fx(pose["neck"]) + up
	var shb := _fx(pose["sh"][0]) + up
	var shf := _fx(pose["sh"][1]) + up
	var waist := _fx(pose["waist"]) + up * 0.5
	var hemb: Vector2 = _fx(pose["hem"][0]) + flow[0]
	var hemf: Vector2 = _fx(pose["hem"][1]) + flow[1]
	var w := Vector2(f * 2.5, 0)
	# 롱티: 목 -> 앞어깨 -> 앞허리 -> 앞밑단 -> (밑단 가운데 살짝 처짐) -> 뒷밑단 -> 뒷허리 -> 뒤어깨
	var tee := PackedVector2Array([
		neck + Vector2(f * 1.5, -0.5), shf + Vector2(f * 0.5, 0), waist + w, hemf,
		(hemb + hemf) * 0.5 + Vector2(0, 0.6), hemb, waist - w, shb - Vector2(f * 0.5, 0), neck - Vector2(f * 1.5, 0.5)])
	var arms := []
	for i in 2:
		var a: Array = pose["arm"][i]
		var fixed := up if not hold else Vector2.ZERO
		arms.append([_fx(a[0]) + up, _fx(a[1]) + fixed, _fx(a[2]) + fixed])
	var legs := []
	for i in 2:
		legs.append([_fx(pose["hip"][i]), _fx(pose["knee"][i]), _fx(pose["ankle"][i]), _fx(pose["heel"][i]), _fx(pose["toe"][i])])
	var head := (_fx(pose["head"]) + up).round()
	var hood := _hood_poly(head, pose["tilt"])
	var flap: Vector2 = flow[2]
	# 1) 바깥 실루엣 선
	for q in Geometry2D.offset_polygon(tee, 1.0):
		draw_colored_polygon(q, C_EDGE)
	for q in Geometry2D.offset_polygon(hood, 1.0):
		draw_colored_polygon(q, C_EDGE)
	for i in 2:
		_sleeve(arms[i], C_EDGE, 2.0, flap if i == 1 else Vector2.ZERO)
		_pant(legs[i], C_EDGE, 2.0)
	# 2) 채우기
	_sleeve(arms[0], shade, 0.0, Vector2.ZERO)
	_pant(legs[0], pants.darkened(0.2), 0.0)
	_pant(legs[1], pants, 0.0)
	draw_colored_polygon(tee, cloth)
	draw_colored_polygon(hood, cloth)
	# 후드 안쪽 (가면 뒤로 보이는 어두운 구멍)
	draw_colored_polygon(_hood_poly(head + Vector2(f * 1.0, 0.5), pose["tilt"], 0.7), T_HOOD_IN)
	# 3) 안쪽 선: 어깨 솔기, 허리 끈 (얇게)
	var seam := T_SEAM if not dead else Color(0.3, 0.29, 0.34)
	draw_line(shf + Vector2(-f * 0.5, 0), shf + Vector2(-f * 0.5, 2.5), seam, 1.0)
	draw_line(waist - w + Vector2(f * 0.5, 0.5), waist + w + Vector2(-f * 0.5, 0.5), seam, 1.0)
	draw_rect(Rect2((waist + Vector2(f * 1.0, 1.5)).round(), Vector2(1, 2)), seam)   # 끈 매듭
	# 앞 소매 (롱티 위로): 같은 천, 살짝 밝게
	_sleeve(arms[1], cloth.lightened(0.1), 0.0, flap)
	if not hold:
		for i in 2:
			_glove(arms[i][2], dead)
	_hands = [arms[0][2], arms[1][2]]


## 후드: 가면 뒤·위를 감싸는 둥근 천. 뒤쪽이 더 크다
func _hood_poly(head: Vector2, tilt: float, scale := 1.0) -> PackedVector2Array:
	var f := facing
	var c := head + Vector2(-f * (1.0 - tilt * 0.3), -4.0)
	var pts := PackedVector2Array()
	for k in 14:
		var a := TAU * float(k) / 14.0
		var rx := (4.5 if cos(a) * f < 0.0 else 3.5) * scale
		pts.append(c + Vector2(cos(a) * rx, sin(a) * 5.0 * scale))
	return pts


## 소매: 어깨 -> 팔꿈치 -> 손목. 손목 쪽이 넓고(헐렁), 자락이 있으면 손목에서 늘어진다
func _sleeve(j: Array, col: Color, grow: float, flap: Vector2) -> void:
	var w0 := 2.0 + grow
	var w1 := 3.0 + grow
	draw_line(j[0], j[1], col, w0)
	draw_line(j[1], j[2], col, w1)
	draw_rect(Rect2(j[1] - Vector2(w0, w0) * 0.5, Vector2(w0, w0)), col)
	if flap.length() > 0.5:
		# 자락은 아래팔 가운데에서 늘어진다 (손잡이에 안 가리게)
		var root: Vector2 = (j[1] + j[2]) * 0.5
		var n := flap.orthogonal().normalized() * (1.5 + grow * 0.5)
		var tip: Vector2 = root + flap + flap.normalized() * grow
		draw_colored_polygon(PackedVector2Array([root + n, root - n, tip]), col)


## 바지: 엉덩이 -> 무릎 -> 발목 -> 신발
func _pant(j: Array, col: Color, grow: float) -> void:
	var w := 2.0 + grow
	draw_line(j[0], j[1], col, w)
	draw_line(j[1], j[2], col, w)
	draw_rect(Rect2(j[1] - Vector2(w, w) * 0.5, Vector2(w, w)), col)
	var h: Vector2 = j[3]
	var t: Vector2 = j[4]
	draw_line(j[2], (h + t) * 0.5, col, w)
	if grow > 0.0:
		draw_line(h - Vector2(0, 0.5), t - Vector2(0, 0.5), col, 2.0 + grow)
		draw_rect(Rect2(h - Vector2(1.5, 2.0), Vector2(3, 3)), col)
		draw_rect(Rect2(t - Vector2(1.5, 2.0), Vector2(3, 3)), col)
	else:
		draw_line(h - Vector2(0, 0.5), t - Vector2(0, 0.5), T_SHOE, 1.0)
		draw_rect(Rect2(h - Vector2(0.5, 1.0), Vector2.ONE), T_SHOE)
		draw_rect(Rect2(t - Vector2(0.5, 1.0), Vector2.ONE), T_SHOE)


var _hands: Array = []


func _glove(p: Vector2, dead: bool) -> void:
	var r := Rect2(p.round() - Vector2(1, 1), Vector2(2, 2))
	draw_rect(r.grow(1.0), C_EDGE)
	draw_rect(r, C_LINE if not dead else Color(0.6, 0.58, 0.64))


## 커서 가면: 목 위에 얹힌다. tilt만큼 위쪽 줄이 앞(+)·뒤(-)로 밀린다.
## 깨지면 반전 + 줄 어긋남, 파편은 몸이 튕긴 쪽(뒤·위)으로 같이 날아간다
func _draw_mask(pose: Dictionary, dead: bool, breath: float, broken: bool) -> void:
	var a := (_fx(pose["head"]) + Vector2(0, breath)).round()
	var tilt: float = pose["tilt"]
	var line := C_LINE if not dead else Color(0.5, 0.48, 0.56)
	var cells := []
	for r in MASK.size():
		var row: String = MASK[r]
		var sh := roundf(tilt * float(MASK.size() - 1 - r) / float(MASK.size() - 1))
		if broken:
			sh += [1.0, 1.0, 1.0, -1.0, -1.0, -1.0, 0.0, 0.0][r]
		for c in row.length():
			if row[c] == ".":
				continue
			var x := a.x + facing * (3.0 - c + sh) - (1.0 if facing < 0.0 else 0.0)
			cells.append([Vector2(x, a.y - MASK.size() + r), row[c]])
	if broken:
		for cl in cells:
			draw_rect(Rect2(cl[0] + Vector2(-facing, 0), Vector2.ONE), Color(C_CYAN, 0.7))
	for cl in cells:
		draw_rect(Rect2(cl[0], Vector2.ONE).grow(1.0), C_EDGE)
	for cl in cells:
		var on_line: bool = cl[1] == "X"
		var col := (line if on_line else C_FILL) if not broken else (C_EDGE if on_line else C_LINE)
		draw_rect(Rect2(cl[0], Vector2.ONE), col)
	if not broken and not dead:
		var e := a + Vector2(facing * (2.0 + roundf(tilt * 0.5)) - (1.0 if facing < 0.0 else 0.0), -4)
		draw_rect(Rect2(e, Vector2.ONE), C_CYAN)
	if broken:
		# 파편: 몸이 튕긴 방향(뒤·위)으로, 멀수록 작게
		var dir := Vector2(-facing, -0.7)
		for k in 4:
			var p := a + Vector2(-facing * 2.0, -8.0) + dir * (3.0 + k * 3.0) + Vector2(0, (k % 2) * 2.0)
			var sz := Vector2(2, 2) if k < 2 else Vector2.ONE
			draw_rect(Rect2(p.round(), sz).grow(1.0), C_EDGE)
			draw_rect(Rect2(p.round(), sz), C_LINE if k != 1 else C_PINK)
		# 튕긴 몸 뒤에 짧은 속도선 두 줄
		for k in 2:
			var y := a.y + 2.0 + k * 5.0
			draw_line(Vector2(a.x + facing * 6.0, y), Vector2(a.x + facing * 9.0, y), Color(C_LINE, 0.5), 1.0)


var _clamp_from: Array = []


## 검을 쥔 두 손(흰 장갑)과 × 코등이에 걸친 선택 박스 모서리. 휘두르면 바짝 조이고 청록
func _draw_clamp(hand: Vector2, ang: float, _flip: float, dead: bool) -> void:
	if _hands.size() == 2:
		_glove(_hands[0], dead)
		_glove(_hands[1], dead)
	var line := C_LINE if not dead else Color(0.5, 0.48, 0.56)
	var g := (hand + Vector2(10.0 - BladeArt.GRIP.x, 0).rotated(ang)).round()
	var swinging := swing_t >= 0.0 and swing_t < SWING_TIME + TRAIL_FADE
	var r := 6.0 if swinging else 7.0
	var arm := 2.0
	var segs := []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var c := g + Vector2(sx * r, sy * r)
			segs.append([c, c + Vector2(-sx * arm, 0)])
			segs.append([c, c + Vector2(0, -sy * arm)])
	for sg in segs:
		draw_line(sg[0], sg[1], C_EDGE, 3.0)
	var col := line if not swinging else C_CYAN
	for sg in segs:
		draw_line(sg[0], sg[1], col, 1.0)
