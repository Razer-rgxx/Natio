extends RigidBody3D
## 슬롭 하나 (물리 물체). 노골적 AI 슬롭, 위장 슬롭(AI 사진), 사람이 만든 진짜(함정)를 모두 이걸로 만든다.
## 말풍선 탄막은 bullet.gd.
##
## 상태:
##   LAUNCH  보스 입에서 포물선으로 날아온다 (중력 O)
##   HOVER   둥실 떠다닌다. 노골적 슬롭은 플레이어를 쫓아온다 (중력 X, 항상 카메라를 본다)
##   STUN    맞고 날아가 데굴데굴 구른다 (중력 O). 잠시 뒤 다시 떠오른다
##   HELD    염력으로 붙잡힘
##   THROWN  던져짐/반사됨. 세게 부딪히면 부서지고, 보스에 맞으면 큰 피해
##   ABSORB  오래 살아남으면 보스에게 빨려 들어가 보스 체력 회복
##   FADE    사람 작품이 시간이 지나 조용히 사라짐
##
## 세게 부딪히면(속도가 확 바뀌면) 피해를 입는다. 그래서 던진 슬롭이 다른 슬롭을 연쇄로 부순다.
## 경기장 밖으로 떨어지면 장외(부서진 것으로 침).

const Fx := preload("res://scripts/fx.gd")
const SlopData := preload("res://scripts/slop_data.gd")

enum Mode { LAUNCH, HOVER, STUN, HELD, THROWN, ABSORB, FADE }

const WANDER_MIN := 9.0          # 사진들은 경기장 바깥쪽을 떠돈다
const WANDER_MAX := 16.0
const IMPACT_MIN := 7.0          # 이보다 큰 속도 변화(m/s)부터 피해
const IMPACT_SCALE := 0.25
const KNOCK_DV := 4.0            # 떠 있다가 이만큼 세게 부딪히면 튕겨 나감
const STUN_RECOVER := 1.6
const RING_OUT_Y := -5.0
const THROW_BOSS_SCALE := 0.33   # 던진 속도 x 이 값 = 보스 피해

var category: int = Game.Cat.OBVIOUS
var kind := "hand"
var mode: int = Mode.HOVER
var hp := 1.5
var radius := 1.0
var size := Vector2(2, 2)
var dead := false
var age := 0.0
var lifetime := 14.0
var reveal_time := 0.0
var flash := 0.0
var main_color := Color(1, 1, 1)

var start_pos := Vector3.ZERO
var start_vel := Vector3.ZERO
var launch_time := 0.0
var launch_dur := 1.2
var hover_y := 2.0
var hover_target := Vector3.ZERO
var wander_timer := 0.0
var bob_phase := 0.0
var stun_time := 0.0
var thrown_time := 0.0
var throw_power := 1.0
var rain := false
var hold_point := Vector3.ZERO
var desired_vel := Vector3.ZERO
var absorb_speed := 2.0

var visual: Node3D
var sprite: Sprite3D
var caption: Label3D
var tag_label: Label3D
var marker: MeshInstance3D

var _prev_vel := Vector3.ZERO
var _grace := 0
var _pending_damage := 0.0
var _want_stun := false
var _touching := false


# --- 생성 (add_child 전에 하나를 호출) ---

## 보스 입에서 to 지점까지 dur 초 동안 포물선으로 날아오게
func setup_launch(cat: int, k: String, from: Vector3, to: Vector3, dur: float) -> void:
	category = cat
	kind = k
	mode = Mode.LAUNCH
	launch_dur = dur
	start_pos = from
	hover_y = to.y
	start_vel = (to - from) / dur + Vector3(0, 0.5 * _gravity() * dur, 0)


func setup_drift(cat: int, k: String, pos: Vector3) -> void:
	category = cat
	kind = k
	mode = Mode.HOVER
	start_pos = pos
	hover_y = pos.y


## 하늘에서 떨어지는 토큰 폭주 슬롭 (찻지피티 4)
func setup_rain(k: String, pos: Vector3) -> void:
	category = Game.Cat.OBVIOUS
	kind = k
	mode = Mode.STUN
	rain = true
	start_pos = pos
	start_vel = Vector3(0, -6, 0)


func _ready() -> void:
	add_to_group("slop")
	add_to_group("slop_body")
	collision_layer = Game.LAYER_SLOP
	collision_mask = Game.LAYER_WORLD | Game.LAYER_SLOP
	mass = 1.0
	contact_monitor = true
	max_contacts_reported = 4
	continuous_cd = true
	can_sleep = false
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.3
	pm.friction = 0.7
	physics_material_override = pm
	if category == Game.Cat.OBVIOUS:
		lifetime = 14.0
	elif category == Game.Cat.DISGUISED:
		lifetime = 17.0
	else:
		lifetime = 19.0

	visual = Node3D.new()
	add_child(visual)
	SlopData.build(self)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x * 0.9, size.y * 0.9, 0.24)
	col.shape = box
	add_child(col)

	global_position = start_pos
	if Game.player != null:
		var to: Vector3 = Game.player.global_position - start_pos
		rotation.y = atan2(to.x, to.z)
	linear_velocity = start_vel
	_prev_vel = start_vel
	bob_phase = randf() * TAU
	hover_target = start_pos
	_set_mode(mode)
	if rain:
		_make_marker()


func _set_mode(m: int) -> void:
	mode = m
	match m:
		Mode.HOVER, Mode.HELD:
			gravity_scale = 0.0
			lock_rotation = true
			angular_velocity = Vector3.ZERO
		Mode.LAUNCH, Mode.STUN:
			gravity_scale = 1.0
			lock_rotation = false
			linear_damp = 0.1
			angular_damp = 0.8
		Mode.THROWN:
			gravity_scale = 0.25
			lock_rotation = false
			linear_damp = 0.0
			angular_damp = 0.0
		Mode.ABSORB, Mode.FADE:
			gravity_scale = 0.0
			lock_rotation = true
			collision_layer = 0
			collision_mask = 0


# --- 물리 ---

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if dead:
		return
	var v := state.linear_velocity
	_touching = state.get_contact_count() > 0
	# 부딪힘 판정: 무언가에 닿은 채로 속도가 확 바뀌었으면 그만큼 세게 맞은 것
	if _grace > 0:
		_grace -= 1
	elif _touching and not rain and mode != Mode.HELD and mode != Mode.ABSORB and mode != Mode.FADE:
		# (토큰 폭주로 떨어지는 슬롭은 바닥에 닿는 충격으로는 안 부서진다)
		var dv := (v - _prev_vel).length()
		if dv > IMPACT_MIN:
			_pending_damage += (dv - IMPACT_MIN) * IMPACT_SCALE + 0.4
		if dv > KNOCK_DV and (mode == Mode.HOVER or mode == Mode.LAUNCH):
			_want_stun = true
	# 떠 있는 상태들은 원하는 속도로 부드럽게 맞추고, 카메라 쪽을 보게 돌린다
	if mode == Mode.HOVER or mode == Mode.HELD or mode == Mode.ABSORB or mode == Mode.FADE:
		var k: float = 1.0 if mode == Mode.HELD else minf(1.0, state.step * 4.0)
		v = v.lerp(desired_vel, k)
		_face_camera(state)
	state.linear_velocity = v
	_prev_vel = v


func _face_camera(state: PhysicsDirectBodyState3D) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var to := cam.global_position - state.transform.origin
	var target := Quaternion(Vector3.UP, atan2(to.x, to.z))
	var cur := state.transform.basis.get_rotation_quaternion()
	var q := cur.slerp(target, minf(1.0, state.step * 6.0))
	state.transform = Transform3D(Basis(q), state.transform.origin)
	state.angular_velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if dead:
		return
	age += delta
	flash = maxf(0.0, flash - delta * 5.0)
	if reveal_time > 0.0:
		reveal_time -= delta
		if reveal_time <= 0.0 and tag_label != null:
			tag_label.visible = false
	if _pending_damage > 0.0:
		var d := _pending_damage
		_pending_damage = 0.0
		take_damage(d, "impact")
		if dead:
			return
	if _want_stun:
		_want_stun = false
		if mode == Mode.HOVER or mode == Mode.LAUNCH:
			_stun()

	var player = Game.player
	var playing := Game.is_playing()
	match mode:
		Mode.LAUNCH:
			launch_time += delta
			if launch_time >= launch_dur:
				_set_mode(Mode.HOVER)
				age = 0.0
		Mode.HOVER:
			_tick_hover(delta, player, playing)
		Mode.STUN:
			_tick_stun(delta, player, playing)
		Mode.HELD:
			desired_vel = ((hold_point - global_position) * 12.0).limit_length(35.0)
		Mode.THROWN:
			_tick_thrown(delta)
		Mode.ABSORB:
			_tick_absorb(delta)
		Mode.FADE:
			desired_vel = Vector3(0, 2.0, 0)
			visual.scale = visual.scale.move_toward(Vector3.ZERO, delta * 0.8)
			if visual.scale.x <= 0.02:
				dead = true
				queue_free()
	if dead:
		return
	if global_position.y < RING_OUT_Y:
		_ring_out()
		return
	if marker != null:
		marker.global_position = Vector3(global_position.x, 0.04, global_position.z)
	_update_tint()


func _tick_hover(delta: float, player, playing: bool) -> void:
	var pos := global_position
	var bob := sin(age * 2.0 + bob_phase) * 0.25
	var want := Vector3.ZERO
	if category == Game.Cat.OBVIOUS and player != null and playing:
		# 노골적 슬롭은 플레이어를 쫓아온다
		var target: Vector3 = player.chest_position()
		var to := target - pos
		to.y = 0.0
		var flat := to.length()
		if flat > 0.05:
			want = to / flat * _chase_speed()
		# 높이 떠 있어도 머리 위로 지나가면 맞는다 (수평 거리 + 높이 차를 따로 본다)
		if flat < radius * 0.6 + 0.6 and absf(pos.y - target.y) < 1.9:
			player.take_hit("슬롭에 부딪혔다! 하트 -1")
			_pop(false)
			return
	else:
		# 사진들(진짜/위장)은 똑같이 느릿느릿 바깥쪽을 떠돈다 (움직임으로는 구분 불가)
		wander_timer -= delta
		if wander_timer <= 0.0:
			wander_timer = randf_range(2.5, 5.0)
			var ang := randf() * TAU
			var r := randf_range(WANDER_MIN, WANDER_MAX)
			hover_target = Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var to := hover_target - pos
		to.y = 0.0
		if to.length() > 0.3:
			want = to.normalized() * 1.0
	want.y = (hover_y + bob - pos.y) * 2.0
	desired_vel = want

	# 방어막에 닿으면 보스 쪽으로 튕겨 나간다 (진짜 작품은 그냥 통과)
	if category != Game.Cat.HUMAN and player != null and playing:
		var res: int = player.caster.shield_check(pos)
		if res > 0:
			reflect(res == 2)
			return

	if age > lifetime:
		if category == Game.Cat.HUMAN:
			_set_mode(Mode.FADE)
		elif playing:
			_start_absorb()


func _tick_stun(delta: float, player, playing: bool) -> void:
	stun_time += delta
	if rain:
		if player != null and playing and global_position.distance_to(player.chest_position()) < radius * 0.5 + 0.8:
			player.take_hit("토큰 폭주에 깔렸다! 하트 -1")
			rain = false
		if _touching or not rain:
			rain = false
			_clear_marker()
	if stun_time > STUN_RECOVER and linear_velocity.length() < 2.5:
		hover_y = randf_range(1.6, 2.8)
		_set_mode(Mode.HOVER)


func _tick_thrown(delta: float) -> void:
	thrown_time += delta
	var boss = Game.boss
	if boss != null and not boss.dead and boss.is_point_near(global_position, radius * 0.4):
		_hit_boss(boss)
		return
	if thrown_time > 2.5 or (thrown_time > 0.3 and linear_velocity.length() < 4.0):
		_stun()


func _hit_boss(boss) -> void:
	var speed := linear_velocity.length()
	var dmg := maxf(3.0, speed * THROW_BOSS_SCALE) * throw_power
	boss.take_damage(dmg, "throw")
	Fx.explosion(Game.world, global_position, 2.0, main_color)
	if Game.player != null:
		Game.player.add_shake(0.25)
	_pop(true)


func _start_absorb() -> void:
	_clear_marker()
	_set_mode(Mode.ABSORB)
	absorb_speed = 2.0
	if category == Game.Cat.DISGUISED:
		Fx.float_text(Game.world, global_position + Vector3.UP, "학습 데이터로 회수 중...", Color(0.6, 1.0, 0.6), 40)


func _tick_absorb(delta: float) -> void:
	var boss = Game.boss
	if boss == null or boss.dead:
		_set_mode(Mode.FADE)
		return
	var to: Vector3 = boss.mouth_position() - global_position
	var d := to.length()
	absorb_speed = minf(absorb_speed + delta * 10.0, 22.0)
	if d < 1.5:
		var heal: float = 4.0 if category == Game.Cat.DISGUISED else 2.0
		boss.absorb_slop(heal, category)
		dead = true
		queue_free()
		return
	desired_vel = to / d * absorb_speed
	visual.scale = visual.scale.lerp(Vector3.ONE * 0.4, minf(1.0, delta))


# --- 다른 스크립트가 부르는 함수 ---

func take_damage(amount: float, _source: String) -> void:
	if dead or mode == Mode.ABSORB or mode == Mode.FADE:
		return
	hp -= amount
	flash = 1.0
	if hp <= 0.0:
		_pop(true)


## 폭발/번개에 밀려 날아간다
func push(impulse: Vector3) -> void:
	if dead or mode == Mode.HELD or mode == Mode.ABSORB or mode == Mode.FADE:
		return
	if mode != Mode.THROWN:
		_stun()
	apply_central_impulse(impulse)
	angular_velocity += Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
	_grace = 2


func is_grabbable() -> bool:
	return not dead and (mode == Mode.HOVER or mode == Mode.STUN or mode == Mode.LAUNCH or mode == Mode.THROWN)


func is_held() -> bool:
	return not dead and mode == Mode.HELD


## 염력으로 붙잡기
func grab() -> bool:
	if not is_grabbable():
		return false
	rain = false
	_clear_marker()
	_set_mode(Mode.HELD)
	hold_point = global_position
	return true


## 던지기 (염력, 방어막 반사 둘 다 이걸 쓴다). power = 보스 피해 배율
func throw(dir: Vector3, speed: float, power := 1.0) -> void:
	if dead:
		return
	_set_mode(Mode.THROWN)
	thrown_time = 0.0
	throw_power = power
	linear_velocity = dir * speed
	angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	_prev_vel = linear_velocity
	_grace = 3


## 염력에서 그냥 놓기
func release() -> void:
	if is_held():
		_stun()


## 방어막에 막혀 보스 쪽으로 튕겨 나간다
func reflect(is_perfect: bool) -> void:
	if dead:
		return
	Game.reflects += 1
	var power := 1.0
	if is_perfect:
		power = 2.0 * (2.0 if Game.up("shield") > 0 else 1.0)
		Game.add_gauge(5.0)
		Fx.float_text(Game.world, global_position, "퍼펙트 반사!", Color(0.5, 0.9, 1.0), 56)
	else:
		Fx.float_text(Game.world, global_position, "반사!", Color(0.6, 0.8, 1.0), 44)
	Fx.burst_at(Game.world, global_position, Color(0.5, 0.8, 1.0), 10, 5.0)
	var dir := Vector3.FORWARD
	if Game.boss != null and not Game.boss.dead:
		dir = (Game.boss.core_position() - global_position).normalized()
	throw(dir, 28.0, power)
	if Game.player != null:
		Game.player.add_shake(0.15)


## AI 판별 마법에 걸렸을 때. 위장 슬롭이면 true.
func reveal(duration: float) -> bool:
	if dead:
		return false
	if category == Game.Cat.DISGUISED or category == Game.Cat.HUMAN:
		reveal_time = duration
		if tag_label != null:
			tag_label.visible = true
	return category == Game.Cat.DISGUISED


## 점수 없이 사라지기 (보스 버전업/격파 시 정리용)
func vanish() -> void:
	_pop(false)


# --- 내부 ---

func _stun() -> void:
	if mode == Mode.ABSORB or mode == Mode.FADE:
		return
	_set_mode(Mode.STUN)
	stun_time = 0.0


func _ring_out() -> void:
	var edge := Vector3(global_position.x, 0.0, global_position.z)
	edge = edge.normalized() * 18.0 if edge.length() > 0.1 else Vector3(0, 0, -18)
	edge.y = 1.5
	if category != Game.Cat.HUMAN:
		Game.ring_outs += 1
		Game.score += Game.SCORE_RING_OUT
		Fx.float_text(Game.world, edge, "장외! +%d" % Game.SCORE_RING_OUT, Color(1.0, 0.85, 0.4), 60)
	_pop(true, true)


func _pop(scored: bool, ring_out := false) -> void:
	if dead:
		return
	dead = true
	_clear_marker()
	var at := global_position
	if not ring_out:
		Fx.shatter(Game.world, at, main_color, radius * 0.8)
	if scored:
		var gained := Game.register_kill(category)
		if category == Game.Cat.HUMAN:
			Fx.float_text(Game.world, at + Vector3.UP * 0.5, "사람 작품이었는데...", Color(1.0, 0.4, 0.4), 56)
			if Game.boss != null:
				Game.boss.on_human_destroyed()
		elif gained > 0 and not ring_out:
			var col: Color = Color(1.0, 0.85, 0.3) if category == Game.Cat.DISGUISED else Color(1, 1, 1)
			Fx.float_text(Game.world, at, "+%d" % gained, col, 60)
		if category == Game.Cat.OBVIOUS and not ring_out and Game.up("pop_boom") > 0:
			Game.call_deferred("chain_blast", at)
	queue_free()


func _chase_speed() -> float:
	var s := 1.6 + 0.3 * float(Game.version - 1)
	if Game.boss != null and Game.boss.phase >= 2:
		s *= 1.4
	return s


func _gravity() -> float:
	return float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))


func _make_marker() -> void:
	marker = MeshInstance3D.new()
	marker.mesh = Fx.torus(radius * 0.55, radius * 0.7)
	marker.material_override = Fx.mat(Color(1.0, 0.25, 0.2), 2.0, true, 0.75)
	marker.scale = Vector3(1, 0.05, 1)
	Game.world.add_child(marker)
	marker.global_position = Vector3(start_pos.x, 0.04, start_pos.z)


func _clear_marker() -> void:
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null


func _update_tint() -> void:
	if sprite == null:
		return
	var c := Color(1, 1, 1)
	if mode == Mode.HELD:
		c = Color(0.85, 0.8, 1.35)
	elif mode == Mode.ABSORB:
		c = Color(0.6, 1.3, 0.6)
	elif reveal_time > 0.0 and category == Game.Cat.DISGUISED:
		var p := 0.5 + 0.5 * sin(age * 10.0)
		c = Color(1.3, 0.55 + 0.2 * p, 0.55 + 0.2 * p)
	if flash > 0.0:
		c = c.lerp(Color(2.5, 2.5, 2.5), flash)
	sprite.modulate = c
