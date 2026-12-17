extends RigidBody3D
## 슬롭 한 장 (물리 물체). 찻지피티가 쏟아붓는 밈 슬롭, AI 사진(가짜), 사람 사진(진짜)을 모두 이걸로 만든다.
## 말풍선 탄막은 bullet.gd.
##
## 상태:
##   FALL     쏟아지는 중. 바닥이나 더미에 닿으면 FREE (떨어지는 충격으로는 안 부서진다)
##   FREE     그냥 물리 물체. 경기장에 쌓여서 더미가 된다
##   HELD     염력으로 붙잡힘
##   THROWN   던져짐. 세게 부딪히면 부서지고, 보스에 맞으면 피해
##   ARCHIVE  진짜라고 보관함(갤러리 벽)으로 날아가는 중
##
## 세게 부딪히면(속도가 확 바뀌면) 피해를 입는다. 그래서 던진 슬롭과 날아간 슬롭이 더미를 연쇄로 부순다.
## 경기장 밖으로 떨어지면 장외.

const Fx := preload("res://scripts/fx.gd")
const SlopData := preload("res://scripts/slop_data.gd")

enum Mode { FALL, FREE, HELD, THROWN, ARCHIVE }

const IMPACT_MIN := 8.0         # 이보다 큰 속도 변화(m/s)부터 피해
const IMPACT_SCALE := 0.3
const LAND_DV := 2.5            # 쏟아지던 슬롭이 이만큼 속도가 바뀌면 착지한 것
const RING_OUT_Y := -6.0
const BOSS_DAMAGE := 2.0        # 던진 슬롭 한 장이 보스에 주는 피해 (x 던지기 위력)
const THICK := 0.16

var category: int = Game.Cat.OBVIOUS
var kind := "hand"
var tex := ""
var mode: int = Mode.FALL
var hp := 1.0
var weight := 1.0
var radius := 0.7
var size := Vector2(1, 1)
var dead := false
var age := 0.0
var reveal_time := 0.0
var main_color := Color(1, 1, 1)
var warn := false               # 떨어질 곳에 빨간 원 표시 (토큰 폭주)
var hurts := false              # 떨어지다 플레이어에 닿으면 수위가 오른다 (덤프/토큰 폭주)
var hot := 0.0                  # 마법에 날아간 뒤 이 시간 동안만 세게 부딪히면 부서진다

var start_pos := Vector3.ZERO
var start_vel := Vector3.ZERO
var hold_point := Vector3.ZERO
var hold_offset := Vector3.ZERO
var desired_vel := Vector3.ZERO
var thrown_time := 0.0
var throw_power := 1.0
var kick_cd := 0.0
var archive_to := Transform3D.IDENTITY

var visual: Node3D
var face: MeshInstance3D
var caption: Label3D
var tag_label: Label3D
var marker: MeshInstance3D
var beam: MeshInstance3D

var _prev_vel := Vector3.ZERO
var _grace := 0
var _pending_damage := 0.0
var _landed := false
var _counted := false


# --- 생성 (add_child 전에 하나를 호출) ---

## 보스 입에서 쏟아짐 (vel로 날아가서 떨어진다)
func setup_pour(cat: int, k: String, from: Vector3, vel: Vector3) -> void:
	category = cat
	kind = k
	start_pos = from
	start_vel = vel
	mode = Mode.FALL


## 하늘에서 떨어짐 (덤프, 토큰 폭주). show_warning이면 떨어질 곳에 빨간 원을 그리고, 깔리면 수위가 오른다
## (덤프는 보스가 큰 빨간 원 하나로 판정한다)
func setup_drop(cat: int, k: String, pos: Vector3, show_warning := true) -> void:
	category = cat
	kind = k
	start_pos = pos
	start_vel = Vector3(randf_range(-0.5, 0.5), -4.0, randf_range(-0.5, 0.5))
	mode = Mode.FALL
	warn = show_warning
	hurts = show_warning


## 이미 바닥 가까이 놓인 슬롭 (시작할 때 깔아 두는 것)
func setup_rest(cat: int, k: String, pos: Vector3) -> void:
	category = cat
	kind = k
	start_pos = pos
	mode = Mode.FALL


func _ready() -> void:
	add_to_group("slop")
	add_to_group("slop_body")
	collision_layer = Game.LAYER_SLOP
	collision_mask = Game.LAYER_WORLD | Game.LAYER_SLOP
	mass = 1.0
	can_sleep = true
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.15
	pm.friction = 0.8
	physics_material_override = pm
	linear_damp = 0.05
	angular_damp = 0.6

	visual = Node3D.new()
	add_child(visual)
	SlopData.build(self)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x * 0.92, size.y * 0.92, THICK)
	col.shape = box
	add_child(col)

	global_position = start_pos
	rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	linear_velocity = start_vel
	angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
	_prev_vel = start_vel
	_set_mode(mode)
	Game.add_slop_weight(weight)
	_counted = true
	if warn:
		_make_marker()
	if is_photo():
		beam = SlopData.beam(self)
		beam.global_position = global_position + Vector3(0, 2.5, 0)


func _set_mode(m: int) -> void:
	mode = m
	sleeping = false
	# 쏟아지는 슬롭은 가볍게: 더미에 꽂혀도 쌓인 슬롭을 멀리 밀어내지 않게
	mass = 0.25 if m == Mode.FALL else 1.0
	match m:
		Mode.FALL, Mode.THROWN:
			gravity_scale = 1.0 if m == Mode.FALL else 0.35
			collision_layer = Game.LAYER_SLOP
			# 던진 직후엔 같이 던진 슬롭끼리 부딪히지 않게 잠깐 바닥만 (_tick_thrown에서 다시 켠다)
			collision_mask = Game.LAYER_WORLD | (Game.LAYER_SLOP if m == Mode.FALL else 0)
			continuous_cd = true
		Mode.FREE:
			gravity_scale = 1.0
			collision_layer = Game.LAYER_SLOP
			collision_mask = Game.LAYER_WORLD | Game.LAYER_SLOP
			continuous_cd = false
		Mode.HELD:
			# 들고 있는 동안은 다른 슬롭을 통과한다 (손앞에서 덜덜 떨지 않게)
			gravity_scale = 0.0
			collision_layer = 0
			collision_mask = Game.LAYER_WORLD
			continuous_cd = false
		Mode.ARCHIVE:
			gravity_scale = 0.0
			collision_layer = 0
			collision_mask = 0
	_update_tint()


# --- 물리 ---

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if dead:
		return
	# 속도는 꼭 바꿔야 할 때만 건드린다 (건드리면 물리 엔진이 슬롭을 재우지 못한다)
	var v := state.linear_velocity
	var dv := (v - _prev_vel).length()
	if _grace > 0:
		_grace -= 1
	elif mode == Mode.FALL:
		if dv > LAND_DV and not _landed:
			_landed = true
			v *= 0.25  # 미끄러지지 말고 그 자리에 쌓이게
			state.linear_velocity = v
	elif hot > 0.0 and (mode == Mode.FREE or mode == Mode.THROWN):
		if dv > IMPACT_MIN:
			var dmg := (dv - IMPACT_MIN) * IMPACT_SCALE + 0.5
			if is_photo():
				dmg *= 0.5  # 액자는 조금 더 튼튼하다
			_pending_damage += dmg
	if mode == Mode.HELD or mode == Mode.ARCHIVE:
		v = v.lerp(desired_vel, minf(1.0, state.step * 14.0))
		state.linear_velocity = v
		state.angular_velocity = state.angular_velocity.lerp(Vector3(0.4, 1.2, 0.2), state.step * 3.0)
	_prev_vel = v


func _physics_process(delta: float) -> void:
	if dead:
		return
	age += delta
	kick_cd = maxf(0.0, kick_cd - delta)
	hot = maxf(0.0, hot - delta)
	if reveal_time > 0.0:
		reveal_time -= delta
		if reveal_time <= 0.0:
			if tag_label != null:
				tag_label.visible = false
			_update_tint()
	if _pending_damage > 0.0:
		var d := _pending_damage
		_pending_damage = 0.0
		take_damage(d, "impact")
		if dead:
			return

	if mode != Mode.ARCHIVE:
		# 염력으로 들고 있는 동안은 작게 줄여서 앞이 덜 가린다
		var want := 0.55 if mode == Mode.HELD else 1.0
		if absf(visual.scale.x - want) > 0.01:
			visual.scale = visual.scale.lerp(Vector3.ONE * want, minf(1.0, delta * 10.0))
	match mode:
		Mode.FALL:
			_tick_fall()
		Mode.HELD:
			desired_vel = ((hold_point + hold_offset - global_position) * 12.0).limit_length(40.0)
		Mode.THROWN:
			_tick_thrown(delta)
		Mode.ARCHIVE:
			_tick_archive(delta)
	if dead:
		return
	if global_position.y < RING_OUT_Y:
		_remove("ringout")
		return
	if marker != null:
		marker.global_position = Vector3(global_position.x, 0.05, global_position.z)
	if beam != null:
		beam.visible = mode == Mode.FREE or mode == Mode.FALL
		beam.global_position = global_position + Vector3(0, 2.5, 0)


func _tick_fall() -> void:
	var player = Game.player
	if hurts and player != null and Game.is_playing() and linear_velocity.y < -1.0:
		if global_position.distance_to(player.chest_position()) < radius * 0.6 + 0.7:
			player.take_hit("슬롭에 깔렸다!", Game.SPAM_FALL)
			_landed = true
	if _landed or (age > 0.4 and linear_velocity.length() < 0.5):
		_landed = false
		_clear_marker()
		_set_mode(Mode.FREE)
		if randf() < 0.25:
			Sfx.play("thud", -10.0, randf_range(0.8, 1.2), global_position)


func _tick_thrown(delta: float) -> void:
	thrown_time += delta
	if thrown_time > 0.2 and collision_mask & Game.LAYER_SLOP == 0:
		collision_mask |= Game.LAYER_SLOP
	var boss = Game.boss
	if boss != null and not boss.dead and boss.is_point_near(global_position, radius * 0.5):
		_hit_boss(boss)
		return
	if thrown_time > 3.0 or (thrown_time > 0.25 and linear_velocity.length() < 3.0):
		_set_mode(Mode.FREE)


func _hit_boss(boss) -> void:
	if category == Game.Cat.HUMAN:
		# 사람 작품을 찻지피티에게 던지면 학습 데이터로 먹힌다
		boss.eat_human()
		_remove("boss")
		return
	boss.take_damage(BOSS_DAMAGE * throw_power, "throw")
	Game.on_throw_hit()
	_remove("boss")


func _tick_archive(delta: float) -> void:
	var to: Vector3 = archive_to.origin - global_position
	var d := to.length()
	desired_vel = to.normalized() * minf(30.0, 8.0 + d * 3.0)
	visual.scale = visual.scale.lerp(Vector3.ONE * 0.9, delta * 3.0)
	if d < 0.6 or age > 30.0:
		_remove("archive")


# --- 다른 스크립트가 부르는 함수 ---

func take_damage(amount: float, source: String) -> void:
	if dead or mode == Mode.HELD or mode == Mode.ARCHIVE:
		return
	hp -= amount
	if hp <= 0.0:
		_break(source)


## 폭발/번개/발에 밀려 날아간다
func push(impulse: Vector3) -> void:
	if dead or mode == Mode.HELD or mode == Mode.ARCHIVE:
		return
	if mode == Mode.FALL:
		_clear_marker()
		_set_mode(Mode.FREE)
	sleeping = false
	apply_central_impulse(impulse)
	angular_velocity += Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	_grace = 2
	if impulse.length() > 2.0:
		hot = 2.5


func is_photo() -> bool:
	return category != Game.Cat.OBVIOUS


func is_grabbable() -> bool:
	return not dead and (mode == Mode.FALL or mode == Mode.FREE or mode == Mode.THROWN)


func is_held() -> bool:
	return not dead and mode == Mode.HELD


## 염력으로 붙잡기
func grab() -> bool:
	if not is_grabbable():
		return false
	_clear_marker()
	_set_mode(Mode.HELD)
	hold_point = global_position
	return true


## 던지기. power = 보스 피해 배율
func throw(dir: Vector3, speed: float, power := 1.0) -> void:
	if dead:
		return
	_set_mode(Mode.THROWN)
	thrown_time = 0.0
	throw_power = power
	hot = 3.5
	linear_velocity = dir * speed
	angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	_prev_vel = linear_velocity
	_grace = 3


## 염력에서 그냥 놓기
func release() -> void:
	if is_held():
		_set_mode(Mode.FREE)


## 진짜라고 보관함으로 보낸다 (가짜면 보관함에서 들통난다)
func archive(target: Transform3D) -> void:
	if dead:
		return
	archive_to = target
	_set_mode(Mode.ARCHIVE)
	age = 0.0


## AI 판별 마법에 걸렸을 때. 가짜 사진이면 true.
func reveal(duration: float) -> bool:
	if dead or not is_photo():
		return false
	reveal_time = duration
	if tag_label != null:
		tag_label.visible = true
	_update_tint()
	return category == Game.Cat.DISGUISED


## 점수 없이 사라지기 (정리용)
func vanish() -> void:
	if dead:
		return
	dead = true
	_clear_marker()
	if _counted:
		Game.add_slop_weight(-weight)
		_counted = false
	queue_free()


## 대청소(Regenerate, 버전 격파)로 찢겨 나간다
func purge() -> void:
	if dead or mode == Mode.ARCHIVE or category == Game.Cat.HUMAN:
		return
	if Game.shreds != null:
		Game.shreds.burst(tex, visual.global_transform, size, Vector3.UP * 3.0)
	_remove("purge")


# --- 내부 ---

func _break(source: String) -> void:
	if dead:
		return
	if Game.shreds != null:
		Game.shreds.burst(tex, visual.global_transform, size, linear_velocity * 0.3)
	# 던진 슬롭이 더미에 꽂혀 부서지면 주변을 튕겨 낸다 (튕겨 나간 슬롭이 떨어지며 또 부서진다)
	if source == "impact" and mode == Mode.THROWN:
		Game.call_deferred("splash", global_position)
	_remove("break", source)


## 사라질 때 한 곳에서 점수/감점 처리. how = break / ringout / boss / archive / purge
func _remove(how: String, _source := "") -> void:
	if dead:
		return
	dead = true
	_clear_marker()
	if _counted:
		Game.add_slop_weight(-weight)
		_counted = false
	var at := global_position
	Game.slop_removed(self, how, at)
	if how == "break" and category == Game.Cat.OBVIOUS and Game.up("pop_boom") > 0:
		if randf() < 0.15 * Game.up("pop_boom"):
			Game.call_deferred("chain_blast", at)
	queue_free()


func _make_marker() -> void:
	if Game.world == null:
		return
	marker = MeshInstance3D.new()
	marker.mesh = Fx.torus(radius * 0.7, radius * 0.9)
	marker.material_override = Fx.mat(Color(1.0, 0.25, 0.2), 2.0, true, 0.75)
	marker.scale = Vector3(1, 0.05, 1)
	Game.world.add_child(marker)
	marker.global_position = Vector3(start_pos.x, 0.05, start_pos.z)


func _clear_marker() -> void:
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null


func _update_tint() -> void:
	if face == null:
		return
	if mode == Mode.HELD:
		face.material_overlay = SlopData.tint(tex, "held")
	elif reveal_time > 0.0 and is_photo():
		face.material_overlay = SlopData.tint(tex, "fake" if category == Game.Cat.DISGUISED else "real")
	else:
		face.material_overlay = null
