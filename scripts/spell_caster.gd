extends Node3D
## 마법 시전 담당. 카메라 자식으로 붙고, 1인칭 손 모양과 방어막도 여기서 그린다.
##
## 입력(마우스/키보드)과 시전 함수(cast_lightning, release_fireball, set_shield, cast_reveal,
## cast_regenerate)를 일부러 나눠 두었다. 나중에 웹캠 손동작 인식을 붙일 때는
## 손동작 → 이 함수들을 그대로 호출하면 된다.

const Fx := preload("res://scripts/fx.gd")
const Fireball := preload("res://scripts/fireball.gd")

const TAP_TIME := 0.2            # 이보다 짧게 누르면 번개, 길면 불덩이 충전
const CHARGE_TIME := 1.0         # 최대 충전까지 걸리는 시간
const LIGHTNING_COST := 4.0
const LIGHTNING_CD := 0.22
const LIGHTNING_DAMAGE := 1.0
const LIGHTNING_RANGE := 70.0
const AIM_ASSIST := 0.05         # 조준 보정 (거리 1m당 허용 오차 m)
const FIRE_MIN_COST := 12.0
const FIRE_MAX_COST := 32.0
const SHIELD_DRAIN := 24.0
const SHIELD_MIN_MANA := 6.0
const SHIELD_RANGE := 2.6
const PERFECT_WINDOW := 0.22     # 방어막을 막 올린 직후 반사하면 퍼펙트
const REVEAL_COST := 25.0
const REVEAL_CD := 5.0
const REVEAL_DURATION := 7.0

const COLOR_LIGHTNING := Color(0.55, 0.85, 1.0)
const COLOR_FIRE := Color(1.0, 0.45, 0.1)
const COLOR_SHIELD := Color(0.4, 0.7, 1.0)
const COLOR_REVEAL := Color(1.0, 0.85, 0.2)

var player = null

var hand_l: Node3D
var hand_r: Node3D
var hand_r_base := Vector3(0.27, -0.25, -0.55)
var hand_l_base := Vector3(-0.27, -0.25, -0.55)
var orb: MeshInstance3D
var orb_mat: StandardMaterial3D
var shield_root: Node3D
var shield_mat: StandardMaterial3D

var pressing := false
var press_time := 0.0
var charging := false
var charge := 0.0
var lightning_cd := 0.0
var reveal_cd := 0.0
var shield_on := false
var shield_time := 0.0
var cast_anim := 0.0
var fizzle_cd := 0.0
var t := 0.0


func _ready() -> void:
	_build_hands()
	_build_shield()


func _build_hands() -> void:
	var robe := Fx.mat(Color(0.35, 0.2, 0.6))
	var skin := Fx.mat(Color(1.0, 0.82, 0.7))
	hand_r = Node3D.new()
	hand_r.position = hand_r_base
	add_child(hand_r)
	hand_l = Node3D.new()
	hand_l.position = hand_l_base
	add_child(hand_l)
	for h in [hand_r, hand_l]:
		var sleeve := Fx.mesh(h, Fx.cylinder(0.04, 0.16), robe, Vector3(0, -0.02, 0.09))
		sleeve.rotation.x = PI * 0.5
		var palm := Fx.mesh(h, Fx.sphere(0.042), skin)
		palm.scale = Vector3(1.0, 0.75, 1.2)
	orb_mat = Fx.mat(COLOR_FIRE, 5.0, true)
	orb = Fx.mesh(hand_r, Fx.sphere(1.0), orb_mat, Vector3(0, 0.03, -0.08))
	orb.scale = Vector3.ZERO


func _build_shield() -> void:
	shield_root = Node3D.new()
	shield_root.position = Vector3(0, -0.1, -1.3)
	add_child(shield_root)
	shield_mat = Fx.mat(COLOR_SHIELD, 1.5, true, 0.12)
	shield_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var disc := Fx.mesh(shield_root, Fx.cylinder(0.75, 0.02), shield_mat)
	disc.rotation.x = PI * 0.5
	var rim := Fx.mesh(shield_root, Fx.torus(0.72, 0.78), Fx.mat(COLOR_SHIELD, 3.0, true, 0.7))
	rim.rotation.x = PI * 0.5
	shield_root.scale = Vector3.ZERO
	shield_root.visible = false


func _process(delta: float) -> void:
	t += delta
	lightning_cd = maxf(0.0, lightning_cd - delta)
	reveal_cd = maxf(0.0, reveal_cd - delta)
	fizzle_cd = maxf(0.0, fizzle_cd - delta)
	cast_anim = maxf(0.0, cast_anim - delta * 6.0)

	# 시작 클릭이 그대로 번개로 나가지 않게 0.25초 무시
	var active := Game.is_playing() and Game.time_in_state() > 0.25
	if not active:
		_cancel_charge()
		set_shield(false)
		_update_visuals(delta)
		return

	# --- 좌클릭: 톡 = 번개 / 꾹 눌렀다 떼기 = 불덩이 ---
	if Input.is_action_just_pressed("cast"):
		pressing = true
		press_time = 0.0
	if pressing:
		press_time += delta
		if Input.is_action_pressed("cast"):
			if not charging and press_time >= TAP_TIME and Game.mana >= FIRE_MIN_COST:
				charging = true
			if charging:
				charge = clampf((press_time - TAP_TIME) / CHARGE_TIME, 0.0, 1.0)
		else:
			if charging:
				release_fireball(charge)
			else:
				cast_lightning()
			_cancel_charge()

	# --- 우클릭(또는 F) 누르고 있기: 방어막 ---
	var want_shield := Input.is_action_pressed("shield")
	if want_shield and (shield_on or Game.mana >= SHIELD_MIN_MANA):
		set_shield(true)
		shield_time += delta
		Game.mana = maxf(0.0, Game.mana - SHIELD_DRAIN * delta)
		if Game.mana <= 0.0:
			set_shield(false)
	else:
		set_shield(false)

	if Input.is_action_just_pressed("reveal"):
		cast_reveal()
	if Input.is_action_just_pressed("ultimate"):
		cast_regenerate()

	# 마나는 방어막/충전 중이 아닐 때만 찬다
	if not shield_on and not charging:
		Game.mana = minf(Game.MAX_MANA, Game.mana + Game.MANA_REGEN * delta)

	_update_visuals(delta)


func _cancel_charge() -> void:
	pressing = false
	charging = false
	charge = 0.0


# --- 시전 함수 (손동작 입력도 여기로 연결하면 된다) ---

func cast_lightning() -> void:
	if lightning_cd > 0.0:
		return
	if Game.mana < LIGHTNING_COST:
		_fizzle("마나 부족!")
		return
	Game.mana -= LIGHTNING_COST
	lightning_cd = LIGHTNING_CD
	cast_anim = 1.0
	var origin: Vector3 = player.aim_origin()
	var fwd: Vector3 = player.aim_forward()
	var hit_pos := origin + fwd * LIGHTNING_RANGE
	var target = _aim_assist_target(origin, fwd)
	if target != null:
		hit_pos = target.global_position
		target.take_damage(LIGHTNING_DAMAGE, "lightning")
	else:
		var hit := _raycast(origin, origin + fwd * LIGHTNING_RANGE)
		if not hit.is_empty():
			hit_pos = hit["position"]
			var col = hit["collider"]
			if col != null and col.has_method("take_damage"):
				col.take_damage(LIGHTNING_DAMAGE, "lightning")
	Fx.bolt(Game.world, hand_r.global_position + _hand_forward() * 0.1, hit_pos, COLOR_LIGHTNING)
	Fx.burst_at(Game.world, hit_pos, COLOR_LIGHTNING, 8, 4.0)


func release_fireball(c: float) -> void:
	if Game.mana < FIRE_MIN_COST:
		_fizzle("마나 부족!")
		return
	var cost := minf(lerpf(FIRE_MIN_COST, FIRE_MAX_COST, c), Game.mana)
	Game.mana -= cost
	cast_anim = 1.0
	var origin: Vector3 = player.aim_origin()
	var fwd: Vector3 = player.aim_forward()
	var aim_point := origin + fwd * 60.0
	var hit := _raycast(origin, aim_point)
	if not hit.is_empty():
		aim_point = hit["position"]
	var start := orb.global_position
	var dir := aim_point - start
	if dir.length() < 0.5:
		dir = fwd
	var fb = Fireball.new()
	fb.setup(start, dir.normalized(), c)
	Game.world.add_child(fb)


func set_shield(on: bool) -> void:
	if on and not shield_on:
		shield_time = 0.0
	shield_on = on


func cast_reveal() -> void:
	if reveal_cd > 0.0:
		_fizzle("AI 판별 재사용 대기 중")
		return
	if Game.mana < REVEAL_COST:
		_fizzle("마나 부족!")
		return
	Game.mana -= REVEAL_COST
	reveal_cd = REVEAL_CD
	cast_anim = 1.0
	var center: Vector3 = player.global_position + Vector3(0, 1.0, 0)
	Fx.shockwave(Game.world, center, 40.0, COLOR_REVEAL)
	var found := 0
	for s in get_tree().get_nodes_in_group("slop"):
		if is_instance_valid(s) and not s.dead:
			if s.reveal(REVEAL_DURATION):
				found += 1
	if found > 0:
		Game.popup.emit("AI 판별: 위장 슬롭 %d개 발견!" % found, COLOR_REVEAL)
	else:
		Game.popup.emit("AI 판별: 지금은 위장 슬롭 없음", Color(0.85, 0.85, 0.85))


func cast_regenerate() -> void:
	if Game.gauge < Game.GAUGE_MAX:
		_fizzle("Regenerate 게이지가 아직 안 찼어요")
		return
	if Game.boss == null or Game.boss.dead:
		return
	Game.gauge = 0.0
	cast_anim = 1.0
	Game.boss.receive_regenerate()


## 방어막 판정. 0 = 못 막음, 1 = 반사, 2 = 퍼펙트 반사
func shield_check(pos: Vector3) -> int:
	if not shield_on:
		return 0
	var cam_pos: Vector3 = player.aim_origin()
	var to := pos - cam_pos
	var d := to.length()
	if d > SHIELD_RANGE:
		return 0
	var fwd: Vector3 = player.aim_forward()
	if d > 0.01 and fwd.dot(to / d) < 0.2:
		return 0
	if shield_time <= PERFECT_WINDOW:
		return 2
	return 1


# --- 내부 ---

func _fizzle(msg: String) -> void:
	if fizzle_cd > 0.0:
		return
	fizzle_cd = 0.8
	Game.popup.emit(msg, Color(0.75, 0.75, 0.8))


func _hand_forward() -> Vector3:
	return -global_transform.basis.z


## 조준선 근처의 슬롭을 찾아준다 (작은 표적을 맞추기 쉽게)
func _aim_assist_target(origin: Vector3, fwd: Vector3):
	var best = null
	var best_along := INF
	for s in get_tree().get_nodes_in_group("slop"):
		if not is_instance_valid(s) or s.dead:
			continue
		var to: Vector3 = s.global_position - origin
		var along := to.dot(fwd)
		if along < 0.5 or along > LIGHTNING_RANGE:
			continue
		var perp := (to - fwd * along).length()
		var r: float = s.radius
		if perp <= r + along * AIM_ASSIST and along < best_along:
			best = s
			best_along = along
	return best


func _raycast(from: Vector3, to: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD | Game.LAYER_SLOP | Game.LAYER_BOSS)
	q.collide_with_areas = true
	return space.intersect_ray(q)


func _update_visuals(delta: float) -> void:
	var k := minf(1.0, delta * 14.0)
	# 충전 구슬
	var orb_target := 0.0
	if charging:
		orb_target = 0.025 + charge * 0.05 + sin(t * 30.0) * 0.003
	orb.scale = orb.scale.lerp(Vector3.ONE * orb_target, k)
	orb_mat.emission_energy_multiplier = 3.0 + charge * 6.0
	# 방어막
	var shield_target: float = 1.0 if shield_on else 0.0
	var sc := lerpf(shield_root.scale.x, shield_target, k)
	shield_root.scale = Vector3.ONE * sc
	shield_root.visible = sc > 0.02
	var perfect := shield_on and shield_time <= PERFECT_WINDOW
	shield_mat.albedo_color.a = 0.3 if perfect else 0.12
	# 손: 시전 반동 + 숨쉬기
	var bob := sin(t * 2.0) * 0.008
	hand_r.position = hand_r_base + Vector3(0, bob, cast_anim * 0.08)
	hand_r.rotation.x = cast_anim * 0.5 + charge * 0.3
	var l_off: Vector3 = Vector3(0.12, 0.08, -0.1) if shield_on else Vector3.ZERO
	hand_l.position = hand_l.position.lerp(hand_l_base + l_off + Vector3(0, -bob, 0), k)
