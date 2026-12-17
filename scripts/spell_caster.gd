extends Node3D
## 마법 시전 담당. 카메라 자식으로 붙고, 1인칭 손 모양과 방어막, 염력 줄도 여기서 그린다.
##
## 입력은 두 가지이고, 둘 다 아래 "시전 함수"를 부른다.
##   키보드/마우스: 좌클릭 톡 = 번개, 꾹 눌렀다 떼기 = 불덩이 / 우클릭(F) 누르고 있기 = 방어막
##                  E 누르고 있기 = 염력으로 한 무더기 잡기, 떼면 던지기
##                  사진을 들고 우클릭 = 보관함으로 보내기 / Q = AI 판별 / R = Regenerate
##   손동작(웹캠, Hand 오토로드):
##                  검지 세우기 = 번개 연사 / 주먹 = 불덩이 모으기, 펴면 발사
##                  락앤롤(엄지·검지·새끼) = 염력으로 잡기, 풀면 던지기, 사진을 들고 엄지 위 = 보관함
##                  손바닥 = 방어막 / 브이 = AI 판별 / 엄지 아래 = Regenerate
##                  손 위치가 곧 조준점 (player.gd의 aim_forward 참고)

const Fx := preload("res://scripts/fx.gd")
const Fireball := preload("res://scripts/fireball.gd")

const TAP_TIME := 0.2            # 이보다 짧게 누르면 번개, 길면 불덩이 충전
const CHARGE_TIME := 1.0         # 최대 충전까지 걸리는 시간
const LIGHTNING_COST := 4.0
const LIGHTNING_CD := 0.22
const LIGHTNING_DAMAGE := 1.0
const LIGHTNING_RANGE := 70.0
const LIGHTNING_PUSH := 5.0
const CHAIN_RANGE := 4.0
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
const AUTO_REVEAL_EVERY := 8.0
const GRAB_COST := 10.0
const GRAB_RANGE := 25.0
const GRAB_ASSIST := 0.1
const CLUMP_BASE := 6            # 염력으로 한 번에 집는 밈 슬롭 수
const CLUMP_PER_LEVEL := 4
const CLUMP_RADIUS := 2.6        # 겨눈 슬롭 둘레 이 거리 안에서 같이 집는다
const HOLD_DIST := 3.8
const THROW_SPEED := 30.0
const MAX_HOLD := 8.0
const PHOTO_DECIDE := 0.4        # 락앤롤을 푼 뒤 이 시간 안에 엄지 위가 되면 던지지 않고 보관

const COLOR_LIGHTNING := Color(0.55, 0.85, 1.0)
const COLOR_FIRE := Color(1.0, 0.45, 0.1)
const COLOR_SHIELD := Color(0.4, 0.7, 1.0)
const COLOR_REVEAL := Color(1.0, 0.85, 0.2)
const COLOR_GRAB := Color(0.75, 0.55, 1.0)

var player = null

var hand_l: Node3D
var hand_r: Node3D
var hand_r_base := Vector3(0.27, -0.25, -0.55)
var hand_l_base := Vector3(-0.27, -0.25, -0.55)
var orb: MeshInstance3D
var orb_mat: StandardMaterial3D
var shield_root: Node3D
var shield_mat: StandardMaterial3D
var shield_scale := 0.0
var tether: MeshInstance3D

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
var auto_reveal_t := 0.0
var t := 0.0

## 염력 (여러 장을 한꺼번에 든다)
var held: Array = []
var hold_time := 0.0
var hold_by_hand := false
var grab_candidate = null
var shield_blocked := false      # 사진 보관에 우클릭을 쓴 뒤, 버튼을 뗄 때까지 방어막을 안 켠다

## 손동작
var hand_prev := "None"
var hand_charging := false
var hand_charge_t := 0.0
var hand_shield := false
var photo_decide := 0.0


func _ready() -> void:
	_build_hands()
	_build_shield()
	tether = MeshInstance3D.new()
	tether.mesh = Fx.box(Vector3(0.035, 0.035, 1.0))
	tether.material_override = Fx.mat(COLOR_GRAB, 4.0, true, 0.8)
	tether.top_level = true
	tether.visible = false
	add_child(tether)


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
	_prune_held()

	# 시작 클릭이 그대로 번개로 나가지 않게 0.25초 무시
	var active := Game.is_playing() and Game.time_in_state() > 0.25
	if not active:
		_cancel_charge()
		set_shield(false)
		if Game.state == Game.State.RESULT and not held.is_empty():
			_drop_held()
		_update_visuals(delta)
		return

	grab_candidate = _find_grab_target() if held.is_empty() else null
	_mouse_controls(delta)
	_hand_controls(delta)

	# 방어막: 우클릭(F) 또는 손바닥
	if not Input.is_action_pressed("shield"):
		shield_blocked = false
	var want_shield := (Input.is_action_pressed("shield") and not shield_blocked) or hand_shield
	if want_shield and (shield_on or Game.mana >= SHIELD_MIN_MANA):
		set_shield(true)
		shield_time += delta
		Game.mana = maxf(0.0, Game.mana - shield_drain() * delta)
		if Game.mana <= 0.0:
			set_shield(false)
	else:
		set_shield(false)

	if Input.is_action_just_pressed("reveal"):
		cast_reveal()
	if Input.is_action_just_pressed("ultimate"):
		cast_regenerate()

	if not held.is_empty():
		_update_held(delta)

	if Game.up("auto_reveal") > 0:
		auto_reveal_t += delta
		if auto_reveal_t >= AUTO_REVEAL_EVERY:
			auto_reveal_t = 0.0
			_reveal_pulse(false)

	# 마나는 방어막/충전/염력 중이 아닐 때만 찬다
	if not shield_on and not charging and held.is_empty():
		Game.mana = minf(Game.MAX_MANA, Game.mana + Game.mana_regen() * delta)

	_update_visuals(delta)


func _mouse_controls(delta: float) -> void:
	# 좌클릭: 톡 = 번개 / 꾹 눌렀다 떼기 = 불덩이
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
	# E 누르고 있기: 염력 / 떼면 던지기
	if Input.is_action_just_pressed("grab") and held.is_empty():
		if grab_candidate != null:
			grab(grab_candidate)
		else:
			_fizzle("잡을 슬롭이 없어요 (조준점을 슬롭에 맞추세요)")
	if Input.is_action_just_released("grab") and not held.is_empty() and not hold_by_hand:
		throw_held()
	# 사진을 들고 우클릭: 보관함으로
	if Input.is_action_just_pressed("shield") and holding_photo():
		archive_held()
		shield_blocked = true


func _hand_controls(delta: float) -> void:
	var g: String = Hand.gesture if Hand.is_active() else "None"
	if g != hand_prev:
		# 주먹을 펴면 모아 둔 불덩이를 쏜다
		if hand_prev == "Closed_Fist" and hand_charging:
			release_fireball(charge)
			_cancel_charge()
		# 락앤롤을 풀면 던진다. 사진이면 잠깐 기다려서 엄지 위가 되면 보관함으로
		if hand_prev == "ILoveYou" and hold_by_hand and not held.is_empty():
			if g == "Thumb_Up" and holding_photo():
				archive_held()
			elif holding_photo():
				photo_decide = PHOTO_DECIDE
			else:
				throw_held()
		match g:
			"Closed_Fist":
				if held.is_empty() and Game.mana >= FIRE_MIN_COST:
					hand_charging = true
					charging = true
					hand_charge_t = 0.0
					charge = 0.0
				elif held.is_empty():
					_fizzle("마나 부족!")
			"ILoveYou":
				if held.is_empty():
					if grab_candidate != null:
						if grab(grab_candidate):
							hold_by_hand = true
					else:
						_fizzle("잡을 슬롭이 없어요 (손을 슬롭 쪽으로)")
			"Thumb_Up":
				if photo_decide > 0.0 and holding_photo():
					archive_held()
			"Victory":
				cast_reveal()
			"Thumb_Down":
				cast_regenerate()
		hand_prev = g
	if photo_decide > 0.0:
		photo_decide -= delta
		if photo_decide <= 0.0 and hold_by_hand and not held.is_empty():
			throw_held()
	if g == "Pointing_Up" and lightning_cd <= 0.0 and Game.mana >= LIGHTNING_COST:
		cast_lightning()
	if hand_charging:
		hand_charge_t += delta
		charge = clampf(hand_charge_t / CHARGE_TIME, 0.0, 1.0)
	hand_shield = g == "Open_Palm"


func _cancel_charge() -> void:
	pressing = false
	charging = false
	charge = 0.0
	hand_charging = false


# --- 시전 함수 (마우스와 손동작이 같이 쓴다) ---

func lightning_cooldown() -> float:
	return LIGHTNING_CD * pow(0.7, Game.up("zap_cd"))


func shield_drain() -> float:
	return SHIELD_DRAIN * pow(0.6, Game.up("shield"))


func cast_lightning() -> void:
	if lightning_cd > 0.0:
		return
	if Game.mana < LIGHTNING_COST:
		_fizzle("마나 부족!")
		return
	Game.mana -= LIGHTNING_COST
	lightning_cd = lightning_cooldown()
	cast_anim = 1.0
	var origin: Vector3 = player.aim_origin()
	var fwd: Vector3 = player.aim_forward()
	var hit_pos := origin + fwd * LIGHTNING_RANGE
	var target = _aim_assist_target(origin, fwd)
	if target != null:
		hit_pos = target.global_position
		_zap(target, fwd)
	else:
		var hit := _raycast(origin, origin + fwd * LIGHTNING_RANGE)
		if not hit.is_empty():
			hit_pos = hit["position"]
			var col = hit["collider"]
			if col != null and col.has_method("take_damage"):
				target = col
				if col.has_method("push"):
					_zap(col, fwd)
				else:
					col.take_damage(LIGHTNING_DAMAGE, "lightning")
	Fx.bolt(Game.world, hand_r.global_position + _hand_forward() * 0.1, hit_pos, COLOR_LIGHTNING)
	Fx.burst_at(Game.world, hit_pos, COLOR_LIGHTNING, 8, 4.0)
	Sfx.play("zap", -5.0)
	# 번개 연쇄: 맞은 곳에서 가까운 슬롭으로 튄다 (기본 1번, 업그레이드마다 +2)
	var chains := 1 + 2 * Game.up("chain") if target != null else 0
	var done: Array = [target]
	var last := hit_pos
	for i in chains:
		var next = _nearest_slop(last, CHAIN_RANGE, done)
		if next == null:
			break
		Fx.bolt(Game.world, last, next.global_position, COLOR_LIGHTNING, 0.05)
		_zap(next, (next.global_position - last).normalized())
		done.append(next)
		last = next.global_position


func _zap(s, dir: Vector3) -> void:
	s.push((dir + Vector3.UP * 0.5).normalized() * LIGHTNING_PUSH)
	s.take_damage(LIGHTNING_DAMAGE, "lightning")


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
	fb.setup(start, dir.normalized(), c, _exclude())
	Game.world.add_child(fb)
	Sfx.play("whoosh", -6.0, lerpf(1.2, 0.8, c))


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
	Sfx.play("ping")
	_reveal_pulse(true)


func _reveal_pulse(loud: bool) -> void:
	var center: Vector3 = player.global_position + Vector3(0, 1.0, 0)
	Fx.shockwave(Game.world, center, 40.0, COLOR_REVEAL)
	var found := 0
	for s in get_tree().get_nodes_in_group("slop"):
		if is_instance_valid(s) and not s.dead:
			if s.reveal(REVEAL_DURATION):
				found += 1
	if found > 0:
		Game.popup.emit("AI 판별: 가짜 사진 %d장 발견! (빨강 = AI, 금색 = 사람)" % found, COLOR_REVEAL)
	elif loud:
		Game.popup.emit("AI 판별: 지금은 가짜 사진 없음", Color(0.85, 0.85, 0.85))


func cast_regenerate() -> void:
	if Game.gauge < Game.GAUGE_MAX:
		_fizzle("Regenerate 게이지가 아직 안 찼어요")
		return
	if Game.boss == null or Game.boss.dead:
		return
	Game.gauge = 0.0
	cast_anim = 1.0
	Game.boss.receive_regenerate()


## 염력으로 붙잡기. 밈 슬롭이면 둘레의 밈 슬롭까지 한 무더기, 사진이면 한 장만.
func grab(target) -> bool:
	if not held.is_empty() or target == null or not is_instance_valid(target):
		return false
	if Game.mana < GRAB_COST:
		_fizzle("마나 부족!")
		return false
	if not target.is_grabbable():
		return false
	var pick: Array = [target]
	if not target.is_photo():
		var limit := CLUMP_BASE + CLUMP_PER_LEVEL * Game.up("clump")
		var near: Array = []
		for s in get_tree().get_nodes_in_group("slop_body"):
			if s == target or not s.is_grabbable() or s.is_photo():
				continue
			var d: float = s.global_position.distance_to(target.global_position)
			if d < CLUMP_RADIUS:
				near.append([d, s])
		near.sort_custom(func(a, b): return a[0] < b[0])
		for e in near:
			if pick.size() >= limit:
				break
			pick.append(e[1])
	for s in pick:
		if s.grab():
			held.append(s)
	if held.is_empty():
		return false
	_assign_offsets()
	Game.mana -= GRAB_COST
	hold_time = 0.0
	hold_by_hand = false
	cast_anim = 1.0
	Fx.burst_at(Game.world, target.global_position, COLOR_GRAB, 10, 3.0)
	Sfx.play("grab", -4.0, 1.0 + 0.04 * held.size())
	return true


## 무더기 모양: 구 표면에 고르게 퍼뜨린다 (피보나치 구)
func _assign_offsets() -> void:
	var n := held.size()
	if n == 1:
		held[0].hold_offset = Vector3.ZERO
		return
	var r := 0.35 + 0.14 * sqrt(float(n))
	for i in n:
		var y := 1.0 - 2.0 * (float(i) + 0.5) / float(n)
		var rad := sqrt(maxf(0.0, 1.0 - y * y))
		var ang := float(i) * 2.39996
		held[i].hold_offset = Vector3(cos(ang) * rad, y, sin(ang) * rad) * r


func holding_photo() -> bool:
	for s in held:
		if is_instance_valid(s) and not s.dead and s.is_photo():
			return true
	return false


## 들고 있는 슬롭을 조준점으로 던진다 (무더기면 살짝 흩어지며)
func throw_held() -> void:
	if held.is_empty():
		return
	var pieces := held.duplicate()
	held.clear()
	hold_by_hand = false
	photo_decide = 0.0
	var origin: Vector3 = player.aim_origin()
	var fwd: Vector3 = player.aim_forward()
	var aim_point := origin + fwd * 60.0
	var skip: Array[RID] = []
	for s in pieces:
		if is_instance_valid(s):
			skip.append(s.get_rid())
	var hit := _raycast(origin, aim_point, skip)
	if not hit.is_empty() and origin.distance_to(hit["position"]) > HOLD_DIST + 1.5:
		aim_point = hit["position"]
	var lvl := Game.up("throw")
	var spread := 0.25 * sqrt(float(pieces.size()))
	for s in pieces:
		if not is_instance_valid(s) or not s.is_held():
			continue
		var p: Vector3 = aim_point + Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * spread
		var dir: Vector3 = (p - s.global_position).normalized()
		s.throw(dir, THROW_SPEED * (1.0 + 0.25 * lvl) * randf_range(0.95, 1.05), 1.0 + 0.5 * lvl)
	cast_anim = 1.0
	player.add_shake(0.1 + 0.02 * pieces.size())
	Sfx.play("whoosh", -3.0, 1.1)


## 들고 있는 사진을 보관함(갤러리 벽)으로 보낸다. 무더기에 섞인 밈은 그냥 놓는다.
func archive_held() -> void:
	if held.is_empty():
		return
	var pieces := held.duplicate()
	held.clear()
	hold_by_hand = false
	photo_decide = 0.0
	for s in pieces:
		if not is_instance_valid(s) or s.dead:
			continue
		if s.is_photo() and Game.world != null and Game.world.has_method("gallery_slot"):
			s.archive(Game.world.gallery_slot())
		else:
			s.release()
	cast_anim = 1.0
	Sfx.play("whoosh", -4.0, 1.5)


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

func _prune_held() -> void:
	var changed := false
	for i in range(held.size() - 1, -1, -1):
		var s = held[i]
		if not is_instance_valid(s) or not s.is_held():
			held.remove_at(i)
			changed = true
	if changed and held.is_empty():
		hold_by_hand = false


func _update_held(delta: float) -> void:
	hold_time += delta
	var n := held.size()
	var dist := HOLD_DIST + 0.25 * sqrt(float(n))
	var point: Vector3 = player.aim_origin() + player.aim_forward() * dist + Vector3(0, -0.6, 0)
	for s in held:
		s.hold_point = point
	if hold_time > MAX_HOLD:
		if holding_photo():
			_drop_held()
		else:
			throw_held()


func _drop_held() -> void:
	for s in held:
		if is_instance_valid(s):
			s.release()
	held.clear()
	hold_by_hand = false
	photo_decide = 0.0


## 들고 있는 슬롭이 방패가 된다: pos에서 r 안에 들고 있는 슬롭이 있으면 true
func blocks(pos: Vector3, r: float) -> bool:
	for s in held:
		if is_instance_valid(s) and not s.dead and s.global_position.distance_to(pos) < s.radius * 0.55 + r:
			return true
	return false


func _fizzle(msg: String) -> void:
	if fizzle_cd > 0.0:
		return
	fizzle_cd = 0.8
	Game.popup.emit(msg, Color(0.75, 0.75, 0.8))


func _hand_forward() -> Vector3:
	return -global_transform.basis.z


func _exclude() -> Array[RID]:
	var out: Array[RID] = []
	for s in held:
		if is_instance_valid(s):
			out.append(s.get_rid())
	return out


## 조준선 근처의 슬롭을 찾아준다 (작은 표적을 맞추기 쉽게)
func _aim_assist_target(origin: Vector3, fwd: Vector3):
	var best = null
	var best_along := INF
	for s in get_tree().get_nodes_in_group("slop"):
		if not is_instance_valid(s) or s.dead or held.has(s):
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


## 염력으로 잡을 수 있는 슬롭 (조준선에 가장 가까운 것)
func _find_grab_target():
	if player == null:
		return null
	var origin: Vector3 = player.aim_origin()
	var fwd: Vector3 = player.aim_forward()
	var best = null
	var best_score := INF
	for s in get_tree().get_nodes_in_group("slop_body"):
		if not is_instance_valid(s) or not s.is_grabbable():
			continue
		var to: Vector3 = s.global_position - origin
		var along := to.dot(fwd)
		if along < 1.5 or along > GRAB_RANGE:
			continue
		var perp := (to - fwd * along).length()
		if perp > s.radius + along * GRAB_ASSIST:
			continue
		var score := perp / along
		if score < best_score:
			best = s
			best_score = score
	return best


func _nearest_slop(pos: Vector3, max_dist: float, skip: Array):
	var best = null
	var best_d := max_dist
	for s in get_tree().get_nodes_in_group("slop"):
		if not is_instance_valid(s) or s.dead or skip.has(s) or held.has(s):
			continue
		var d: float = s.global_position.distance_to(pos)
		if d < best_d:
			best = s
			best_d = d
	return best


func _raycast(from: Vector3, to: Vector3, skip: Array[RID] = []) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var ex := skip.duplicate()
	ex.append_array(_exclude())
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD | Game.LAYER_SLOP | Game.LAYER_BOSS, ex)
	q.collide_with_areas = true
	return space.intersect_ray(q)


func _update_visuals(delta: float) -> void:
	var k := minf(1.0, delta * 14.0)
	# 손으로 조준 중이면 방어막과 오른손이 조준 방향을 따라간다
	var aim_local := Vector3(0, 0, -1)
	if player != null:
		aim_local = (global_transform.basis.inverse() * player.aim_forward()).normalized()
	# 충전 구슬
	var orb_target := 0.0
	if charging:
		orb_target = 0.025 + charge * 0.05 + sin(t * 30.0) * 0.003
	orb.scale = orb.scale.lerp(Vector3.ONE * orb_target, k)
	orb_mat.emission_energy_multiplier = 3.0 + charge * 6.0
	# 방어막
	var shield_target: float = 1.0 if shield_on else 0.0
	shield_scale = lerpf(shield_scale, shield_target, k)
	shield_root.visible = shield_scale > 0.02
	var sb := Basis.IDENTITY
	if absf(aim_local.y) < 0.99:
		sb = Basis.looking_at(aim_local, Vector3.UP)
	shield_root.transform = Transform3D(sb.scaled(Vector3.ONE * maxf(shield_scale, 0.001)), aim_local * 1.3 + Vector3(0, -0.1, 0))
	var perfect := shield_on and shield_time <= PERFECT_WINDOW
	shield_mat.albedo_color.a = 0.3 if perfect else 0.12
	# 손: 시전 반동 + 숨쉬기 + 조준 방향 쪽으로 살짝
	var bob := sin(t * 2.0) * 0.008
	var lean := Vector3(aim_local.x, aim_local.y, 0.0) * 0.12
	hand_r.position = hand_r.position.lerp(hand_r_base + lean + Vector3(0, bob, cast_anim * 0.08), k)
	hand_r.rotation.x = cast_anim * 0.5 + charge * 0.3
	var l_off: Vector3 = Vector3(0.12, 0.08, -0.1) if shield_on else Vector3.ZERO
	if not held.is_empty():
		l_off = Vector3(0.1, 0.12, -0.12)
	hand_l.position = hand_l.position.lerp(hand_l_base + l_off + lean + Vector3(0, -bob, 0), k)
	# 염력 줄
	tether.visible = not held.is_empty() and is_instance_valid(held[0])
	if tether.visible:
		var a := hand_l.global_position
		var b := Vector3.ZERO
		for h in held:
			if is_instance_valid(h):
				b += h.global_position
		b /= float(held.size())
		var d := a.distance_to(b)
		var dir := (b - a) / maxf(d, 0.001)
		var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
		var w := 1.0 + sin(t * 30.0) * 0.4
		tether.global_transform = Transform3D(Basis.looking_at(dir, up), (a + b) * 0.5).scaled_local(Vector3(w, w, d))
