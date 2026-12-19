class_name Boss
extends AnimatableBody2D
## 보스: 안 닫히는 광고창 ("축하합니다!! 999번째 방문자님!").
## 제목줄 X 버튼은 마우스가 다가가면 도망간다. 경직이 꽉 차서 (응답 없음)일 때는 X가 멈춘다 → 누르면 크게 들어간다.
## 체력 999. 2/3 아래로 2단계(광폭화 타이머, 소리 공격, 팝업), 1/3 아래로 3단계(999 당첨).
##
## 공격:
##   알림 연발   "!" 총알 몇 발. 체력바·일시정지 창으로 막으면 튕긴다
##   창 내려찍기 내 위로 올라가서 떨어진다. 체력바·일시정지 창을 머리 위에 대면 막히고, 막히면 경직이 크게 쌓인다
##   소리        음량을 멋대로 100%로 올리고 소리 고리를 퍼뜨린다. 음량에 비례해서 아프다 (0이면 안 아프다). 못 막는다
##   팝업        작은 광고 팝업을 띄운다. 시야를 가리고 던진 숫자를 막는다. X로 닫거나 집어 던진다
##   999 당첨    거대한 빨간 999가 천천히 떨어진다. 세 자리라 안 들린다 → 글자를 뜯어서 줄여야 한다

enum { IDLE, TELL, VOLLEY, SLAM_UP, SLAM_AIM, SLAM_FALL, SLAM_LAND, SLAM_BACK, SOUND, STUN, CLOSED, DEAD }

const SIZE := Vector2(168, 100)
const TITLE_H := 14.0
const X_SIZE := Vector2(15, 13)
const GIFT_BTN := Rect2(-34, 22, 68, 16)      # 본문의 "받기 ▶" (창 기준)
## X 버튼이 있을 수 있는 자리 (창 기준). 0번이 원래 자리
const X_SLOTS := [Vector2(75, -42), Vector2(-75, -42), Vector2(75, 41), Vector2(-75, 41), Vector2(20, -42)]
const HOME_Y := 118.0
const INTERVAL := [2.3, 2.0, 1.7]

var state := IDLE
var st := 0.0
var phase := 1
var enraged := 0.0
var stun := 0.0
var next_attack := 2.0
var attack_count := 0
var tell_kind := ""
var tell_time := 0.5
var x_slot := 0
var x_flee_cd := 0.0
var flees := 0
var flash := 0.0
var wander_t := 0.0
var fall_v := 0.0
var slam_dmg := 30
var slam_hit := false
var rings: Array = []
var rings_left := 0
var ring_cd := 0.0
var muted_said := false
var volley_left := 0
var volley_cd := 0.0
var boost_t := 0.0
var open_k := 1.0
var recoil := Vector2.ZERO      # 맞으면 창이 맞은 반대쪽으로 밀렸다가 돌아온다 (그림만)
var gift_cd := 0.0              # "받기 ▶"를 누른 뒤 다시 누를 수 있을 때까지
var gift_msg := ""
var priority := 9
var hitbox: Area2D
var x_area: Area2D


func _ready() -> void:
	collision_layer = Game.L_BOSS
	collision_mask = 0
	sync_to_physics = true
	z_index = 0
	var cs := CollisionShape2D.new()
	var s := RectangleShape2D.new()
	s.size = SIZE
	cs.shape = s
	add_child(cs)

	hitbox = Area2D.new()
	hitbox.collision_layer = 0
	hitbox.collision_mask = Game.L_SOLID | Game.L_SMALL | Game.L_BULLET
	var hs := CollisionShape2D.new()
	var hr := RectangleShape2D.new()
	hr.size = SIZE + Vector2(8, 8)
	hs.shape = hr
	hitbox.add_child(hs)
	add_child(hitbox)

	x_area = Area2D.new()
	x_area.collision_layer = Game.L_POINTER
	x_area.collision_mask = 0
	x_area.monitoring = false
	var xs := CollisionShape2D.new()
	var xr := RectangleShape2D.new()
	xr.size = X_SIZE + Vector2(8, 8)
	xs.shape = xr
	x_area.add_child(xs)
	x_area.set_meta("press_target", self)
	add_child(x_area)
	x_area.position = X_SLOTS[0]
	# "받기 ▶" 버튼도 누를 수 있다
	var gift_area := Area2D.new()
	gift_area.collision_layer = Game.L_POINTER
	gift_area.collision_mask = 0
	gift_area.monitoring = false
	var gs := CollisionShape2D.new()
	var gr := RectangleShape2D.new()
	gr.size = GIFT_BTN.size + Vector2(4, 4)
	gs.shape = gr
	gift_area.add_child(gs)
	gift_area.position = GIFT_BTN.get_center()
	var gb := GiftButton.new()
	gb.boss = self
	gift_area.add_child(gb)
	gift_area.set_meta("press_target", gb)
	add_child(gift_area)
	global_position = Vector2(Game.W * 0.5, HOME_Y)


func is_open() -> bool:
	return state != CLOSED and state != DEAD


func _physics_process(delta: float) -> void:
	st += delta
	flash = maxf(0.0, flash - delta)
	recoil = recoil.lerp(Vector2.ZERO, minf(1.0, delta * 14.0))
	gift_cd = maxf(0.0, gift_cd - delta)
	if enraged > 0.0:
		enraged -= delta
	if state != STUN:
		stun = maxf(0.0, stun - Game.STUN_DECAY * delta)
	# 음량 부스트: 스피커가 찢어지면서 광고창이 스스로 깎인다
	if Game.boosted() and is_open() and Game.state == Game.State.PLAYING:
		boost_t += delta
		if boost_t >= Game.BOOST_TICK:
			boost_t = 0.0
			take_hit(Game.BOOST_DMG, global_position + Vector2(randf_range(-60, 60), randf_range(-30, 30)), 1.0)
			if Game.fx:
				Game.fx.float_text(global_position + Vector2(randf_range(-50, 50), -40), "지직", Game.PINK)
	else:
		boost_t = 0.0
	var playing := Game.state == Game.State.PLAYING
	match state:
		IDLE:
			_wander(delta, 1.0)
			if playing:
				next_attack -= delta
				if next_attack <= 0.0:
					_choose_attack()
		TELL:
			_wander(delta, 0.4)
			if st >= tell_time:
				_execute()
		VOLLEY:
			_wander(delta, 0.3)
			volley_cd -= delta
			if volley_cd <= 0.0 and volley_left > 0:
				_fire()
				volley_left -= 1
				volley_cd = 0.13
			if volley_left <= 0:
				_to_idle()
		SLAM_UP:
			var target := Vector2(_player_x(), 72.0)
			global_position = global_position.move_toward(target, 320.0 * delta)
			if st > 0.45:
				_go(SLAM_AIM)
		SLAM_AIM:
			global_position.x = move_toward(global_position.x, _player_x(), 240.0 * delta)
			global_position.y = move_toward(global_position.y, 72.0, 200.0 * delta)
			if st > 0.95:
				_go(SLAM_FALL)
				fall_v = 150.0
				slam_hit = false
				Sfx.play("drop", -2.0, 0.8)
		SLAM_FALL:
			_slam_fall(delta)
		SLAM_LAND:
			if st > 0.65:
				_go(SLAM_BACK)
		SLAM_BACK:
			global_position.y = move_toward(global_position.y, HOME_Y, 220.0 * delta)
			if global_position.y <= HOME_Y + 1.0:
				_to_idle()
		SOUND:
			_wander(delta, 0.3)
			ring_cd -= delta
			if rings_left > 0 and ring_cd <= 0.0:
				rings.append({"r": 20.0, "hit": false})
				rings_left -= 1
				ring_cd = 0.45
				Sfx.play("jingle", -2.0, 1.0 + (3 - rings_left) * 0.12)
			if rings_left <= 0 and ring_cd <= 0.0:
				_to_idle()
		STUN:
			if st >= Game.STUN_TIME:
				stun = 0.0
				_to_idle(1.0)
		CLOSED:
			open_k = maxf(0.0, open_k - delta * 5.0)
			if st > 1.3 and Game.state == Game.State.PLAYING:
				_reopen()
		DEAD:
			open_k = maxf(0.0, open_k - delta * 2.0)
	if state != CLOSED and state != DEAD:
		open_k = minf(1.0, open_k + delta * 5.0)
	_update_x(delta)
	_update_rings(delta)
	_scan_hits()
	queue_redraw()


func _go(s: int) -> void:
	state = s
	st = 0.0


func _to_idle(wait := -1.0) -> void:
	_go(IDLE)
	var base: float = INTERVAL[phase - 1]
	if enraged > 0.0:
		base *= 0.55
	next_attack = wait if wait >= 0.0 else base * randf_range(0.85, 1.15)


func _wander(delta: float, speed_k: float) -> void:
	wander_t += delta
	var target := Vector2(Game.W * 0.5 + sin(wander_t * 0.45) * 150.0, HOME_Y + sin(wander_t * 0.9) * 16.0)
	global_position = global_position.move_toward(target, 75.0 * speed_k * delta)


func _player_x() -> float:
	var px: float = Game.player.global_position.x if is_instance_valid(Game.player) else Game.W * 0.5
	return clampf(px, SIZE.x * 0.5 + 4.0, Game.W - SIZE.x * 0.5 - 4.0)


# --- 공격 고르기 ---

func _choose_attack() -> void:
	attack_count += 1
	var kind := "volley"
	# 처음 세 번은 정해진 순서로 (알림 둘 → 알림 → 내려찍기). 하나씩 알아 가라고
	if attack_count <= 3 and Game.revives == 0:
		_tell(["volley", "volley", "slam"][attack_count - 1])
		return
	if phase == 3 and attack_count % 4 == 0 and get_tree().get_nodes_in_group("big").is_empty():
		kind = "999"
	else:
		var opts := [["volley", 6.0], ["slam", 4.0]]
		if phase >= 2:
			opts.append(["sound", 2.0])
			if get_tree().get_nodes_in_group("popup").size() < 2:
				opts.append(["popups", 2.0])
		var total := 0.0
		for o in opts:
			total += o[1]
		var roll := randf() * total
		for o in opts:
			roll -= o[1]
			if roll <= 0.0:
				kind = o[0]
				break
	_tell(kind)


func _tell(kind: String) -> void:
	tell_kind = kind
	_go(TELL)
	match kind:
		"volley":
			tell_time = 0.7
			volley_left = [3, 4, 5][phase - 1] + (1 if enraged > 0.0 else 0)
			if attack_count == 1:
				volley_left = 2
		"slam":
			tell_time = 0.0
			if is_instance_valid(Game.hp_bar) and Game.hp_bar.docked:
				Game.show_hint("shield", Game.hp_bar, "lmb", Vector2(0, 18), func(): return Game.stats.blocks > 0,
					func(): return state == SLAM_UP or state == SLAM_AIM or state == SLAM_FALL, 3)
		"sound":
			tell_time = 1.3
			muted_said = false
			Game.say("소리를 켜 주세요 ▶")
			if is_instance_valid(Game.volume_slider):
				Game.volume_slider.force_full()
		"popups":
			tell_time = 0.4
			Game.say("관련 광고 더 보기")
		"999":
			tell_time = 0.9
			Game.say("축하합니다!! 999 당첨!!")
			Sfx.play("fanfare")


func _execute() -> void:
	match tell_kind:
		"volley":
			_go(VOLLEY)
			volley_cd = 0.0
		"slam":
			_go(SLAM_UP)
			slam_dmg = randi_range(24, 32)
			if enraged > 0.0:
				slam_dmg = int(slam_dmg * 1.4)
		"sound":
			_go(SOUND)
			rings_left = 3
			ring_cd = 0.0
		"popups":
			var n := 2 if phase == 2 else 3
			for i in n:
				Game.main.spawn_popup()
			_to_idle()
		"999":
			Game.main.spawn_big(_player_x() + randf_range(-60.0, 60.0))
			_to_idle()


func _fire() -> void:
	var origin := global_position + Vector2(0, SIZE.y * 0.5 + 6.0)
	var target: Vector2 = Game.player.global_position if is_instance_valid(Game.player) else Vector2(320, 320)
	var dir := (target - origin).normalized().rotated(randf_range(-0.22, 0.22))
	var speed: float = [170.0, 195.0, 220.0][phase - 1] * (1.25 if enraged > 0.0 else 1.0)
	var b := Bullet.new()
	b.position = origin
	b.dmg = randi_range(6, 14) if enraged <= 0.0 else randi_range(9, 19)
	Game.main.spawn(b)
	b.linear_velocity = dir * speed
	Sfx.play("shot", -4.0)
	if Game.fx:
		Game.fx.burst(origin, Game.PINK, 4, 70.0)


# --- 내려찍기 ---

func _slam_fall(delta: float) -> void:
	fall_v = minf(fall_v + 2400.0 * delta, 900.0)
	var ny := global_position.y + fall_v * delta
	var bottom_limit := Game.floor_y - SIZE.y * 0.5
	var landed := false
	if ny >= bottom_limit:
		ny = bottom_limit
		landed = true
	var blocker = _find_blocker(ny)
	if blocker != null:
		var at := Vector2(clampf(blocker.global_position.x, global_position.x - SIZE.x * 0.5, global_position.x + SIZE.x * 0.5), global_position.y + SIZE.y * 0.5)
		blocker.block_hit(slam_dmg, at, "slam")
		stun += Game.BLOCK_STUN
		Game.say("?!")
		Sfx.play("clang")
		Sfx.play("thud", -2.0, 0.8)
		Game.hitstop(0.08, 0.05)
		recoil = Vector2(0, -8)
		if Game.fx:
			Game.fx.shake(6.0, Vector2.DOWN)
			Game.fx.burst(at, Game.LINE, 12, 160.0)
		_go(SLAM_BACK)
		if stun >= Game.STUN_MAX:
			_stun()
		return
	global_position.y = ny
	_crush_popups_under()
	if not slam_hit and is_instance_valid(Game.player):
		var r := Rect2(global_position - SIZE * 0.5, SIZE)
		if r.intersects(Game.player.hurt_rect()):
			slam_hit = Game.player.hurt(slam_dmg, global_position)
	if landed:
		_go(SLAM_LAND)
		Sfx.play("slam")
		Game.hitstop(0.05, 0.1)
		if Game.fx:
			Game.fx.impact(Vector2(global_position.x, Game.floor_y), SIZE.x * 1.6, 14.0)
			Game.fx.shake(8.0, Vector2.DOWN)
			Game.fx.burst(Vector2(global_position.x - SIZE.x * 0.5, Game.floor_y), Game.LINE, 8, 120.0)
			Game.fx.burst(Vector2(global_position.x + SIZE.x * 0.5, Game.floor_y), Game.LINE, 8, 120.0)
		Game.floor_bump = 4.0
		# 바닥에 있던 것들이 들썩인다
		for b in get_tree().get_nodes_in_group("ui_body"):
			if b is RigidBody2D and not b.freeze and absf(b.global_position.x - global_position.x) < 160.0 and b.global_position.y > Game.floor_y - 60.0:
				b.linear_velocity += Vector2(signf(b.global_position.x - global_position.x) * 60.0, -200.0)


## 내려찍다가 자기가 띄운 팝업을 깔아뭉갠다 (광고 수익이 날아간다)
func _crush_popups_under() -> void:
	var r := Rect2(global_position - SIZE * 0.5, SIZE)
	for p in get_tree().get_nodes_in_group("popup"):
		if is_instance_valid(p) and not p.crushed and not p.held and r.grow(-4.0).has_point(p.global_position + Vector2(0, -PopupAd.SZ.y * 0.3)):
			p.crush("자기 광고 깔아뭉갬")


## 떨어지는 창 바로 아래에 막을 수 있는 UI(체력바, 일시정지 창)가 있나
func _find_blocker(ny: float):
	var q := PhysicsShapeQueryParameters2D.new()
	var s := RectangleShape2D.new()
	s.size = SIZE - Vector2(4, 0)
	q.shape = s
	q.transform = Transform2D(0.0, Vector2(global_position.x, ny))
	q.collision_mask = Game.L_SOLID
	for r in get_world_2d().direct_space_state.intersect_shape(q, 16):
		var o = r.collider
		if o != null and o.has_method("block_hit") and not o.get("docked"):
			return o
	return null


# --- 소리 고리 ---

func _update_rings(delta: float) -> void:
	for ring in rings:
		ring.r += 150.0 * delta
		# 하울링: 음량을 부스트해 놓으면 막 울린 고리가 스피커(광고창)로 되돌아간다
		if not ring.get("howl_done", false) and ring.r > 40.0:
			ring.howl_done = true
			if Game.boosted() and is_open():
				ring.hit = true
				ring.howl = true
				take_hit(Game.HOWL_DMG, global_position + Vector2(randf_range(-40, 40), 0), 12.0)
				if Game.fx:
					Game.fx.float_text(global_position + Vector2(0, -60), "삐이이이", Game.RED)
				if not muted_said:
					muted_said = true
					Game.say("하울링!! 하울링!!")
		if ring.hit or not is_instance_valid(Game.player) or Game.state != Game.State.PLAYING:
			continue
		var d: float = (Game.player.global_position - global_position).length()
		if absf(d - ring.r) < 8.0:
			ring.hit = true
			var dmg := roundi(9.0 * minf(Game.volume, 1.0))
			if dmg > 0:
				Game.player.hurt(dmg, global_position)
			else:
				if Game.fx:
					Game.fx.float_text(Game.player.global_position + Vector2(0, -16), "음소거", Game.DIM)
				if not muted_said:
					muted_said = true
					Game.say("...소리 꺼 놓으셨네요")
	rings = rings.filter(func(r): return r.r < 760.0)


# --- 맞기 ---

## 판정 상자 안에 들어온 것들 (던진 숫자, 튕긴 총알, 찢긴 조각)
func _scan_hits() -> void:
	if not is_open() or Game.state != Game.State.PLAYING:
		return
	for b in hitbox.get_overlapping_bodies():
		if not is_instance_valid(b):
			continue
		if b is Bullet:
			if b.reflected:
				take_hit(b.reflect_dmg, b.global_position, 4.0)
				b.pop()
			continue
		if b is BossPiece:
			b.reattach(self)
			continue
		if b is UiBody and b.is_armed():
			# X에 정확히 맞히면 닫힌다
			if _x_rect_global().grow(5.0).has_point(b.global_position):
				b.disarm()
				_close()
				return
			b.hit_boss(self)
			if not is_open():
				return


func take_hit(v: int, at: Vector2, stagger: float) -> void:
	if not is_open() or Game.state != Game.State.PLAYING:
		return
	Game.boss_hp = maxi(0, Game.boss_hp - v)
	Game.stats.dealt += v
	flash = 0.12
	var push := (global_position - at)
	push = push.normalized() if push.length() > 1.0 else Vector2.UP
	recoil += push * minf(1.5 + v * 0.12, 9.0)
	if Game.fx:
		Game.fx.float_text(at + Vector2(0, -10), str(v), Game.ACCENT, v >= 30)
		Game.fx.debris(at, Game.PINK if v < 25 else Game.LINE, clampi(v / 6, 2, 10), 130.0)
	Sfx.play("boss_hit" if v >= 20 else "hit")
	if v >= 25:
		Game.hitstop(0.07, 0.05)
		if Game.fx:
			Game.fx.shake(minf(2.0 + v * 0.06, 7.0), -push)
	if Game.boss_hp <= 0:
		_die()
		return
	if state != STUN:
		stun += stagger
		if stun >= Game.STUN_MAX:
			_stun()
	_check_phase()


## 체력이 도로 찬다 (레지스트리 편집기가 값을 고침)
func heal(n: int) -> void:
	if not is_open():
		return
	Game.boss_hp = mini(Game.BOSS_HP, Game.boss_hp + n)
	Sfx.play("ready", -4.0, 0.7)
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -SIZE.y * 0.5 - 10.0), "+%d" % n, Game.GREEN, true)


## 플래시·블루스크린: 바로 (응답 없음)
func force_stun() -> void:
	if not is_open() or state == STUN:
		return
	_stun()


func _check_phase() -> void:
	var p := 1 if Game.boss_hp > Game.BOSS_HP * 2 / 3 else (2 if Game.boss_hp > Game.BOSS_HP / 3 else 3)
	if p <= phase:
		return
	phase = p
	if Game.fx:
		Game.fx.shake(5.0)
	Sfx.play("alarm")
	if p == 2:
		Game.say("이벤트 연장!! 지금 안 받으면 손해")
		Game.main.spawn_enrage_timer()
		Game.main.spawn_clipped(1.0, 210.0)
	else:
		Game.say("마지막 기회!! 999 당첨 이벤트")
		attack_count = 3


func _stun() -> void:
	_go(STUN)
	Game.show_hint("close", self, "lmb", _x_rect_local().get_center() + Vector2(0, -16), func(): return Game.stats.closes > 0,
		func(): return state == STUN)
	stun = 0.0
	volley_left = 0
	rings_left = 0
	Game.say("(응답 없음)")
	Sfx.play("error")


func enrage() -> void:
	enraged = Game.ENRAGE_TIME
	Game.say("광폭화!!")
	Sfx.play("alarm", 2.0)
	if Game.fx:
		Game.fx.shake(4.0)


func _close() -> void:
	if not is_open():
		return
	Game.stats.closes += 1
	var at := _x_rect_global().get_center()
	Sfx.play("close")
	take_hit(Game.CLOSE_DMG, at, 0.0)
	if state == DEAD:
		return
	_go(CLOSED)
	rings.clear()
	set_deferred("collision_layer", 0)
	if Game.fx:
		Game.fx.burst(global_position, Game.PINK, 20, 180.0)


func _reopen() -> void:
	global_position = Vector2(randf_range(SIZE.x * 0.5 + 10.0, Game.W - SIZE.x * 0.5 - 10.0), HOME_Y + randf_range(-10.0, 15.0))
	collision_layer = Game.L_BOSS
	x_slot = 0
	stun = 0.0
	Sfx.play("popup")
	Game.say("광고가 다시 열렸습니다")
	_to_idle(1.2)


func _die() -> void:
	_go(DEAD)
	rings.clear()
	set_deferred("collision_layer", 0)
	Game.say("광고 차단됨")
	Sfx.play("win")
	if Game.fx:
		Game.fx.shake(9.0)
		for i in 5:
			Game.fx.burst(global_position + Vector2(randf_range(-70, 70), randf_range(-40, 40)), [Game.PINK, Game.ACCENT, Game.LINE][i % 3], 16, 220.0, 3.0)
	Game.boss_defeated()


# --- X 버튼 ---

func _x_rect_local() -> Rect2:
	return Rect2(X_SLOTS[x_slot] - X_SIZE * 0.5, X_SIZE)


func _x_rect_global() -> Rect2:
	var r := _x_rect_local()
	return Rect2(global_position + r.position, r.size)


func _update_x(delta: float) -> void:
	x_flee_cd -= delta
	x_area.position = X_SLOTS[x_slot]
	if state == STUN or not is_open() or not Game.hand or Game.state != Game.State.PLAYING:
		return
	if Game.admin_t > 0.0:
		return   # 관리자 권한: X가 못 도망간다
	var m: Vector2 = Game.hand.mouse
	if m.distance_to(_x_rect_global().get_center()) < 30.0 and x_flee_cd <= 0.0:
		# 마우스에서 가장 먼 자리로
		var best := x_slot
		var far := -1.0
		for i in X_SLOTS.size():
			var d := m.distance_to(global_position + X_SLOTS[i])
			if i != x_slot and d > far:
				far = d
				best = i
		x_slot = best
		x_flee_cd = 0.15
		flees += 1
		Sfx.play("blip", -6.0, 1.4)
		if flees == 3 or flees == 12:
			Game.say("닫기 버튼은 여기 없어요 ^^")


func press(point: Vector2, button: int) -> int:
	if button != MOUSE_BUTTON_LEFT or not is_open():
		return 0
	if _x_rect_global().grow(4.0).has_point(point):
		_close()
		return 1
	return 0


func is_button_at(point: Vector2) -> bool:
	return is_open() and _x_rect_global().grow(4.0).has_point(point)


## "받기 ▶" 버튼만 따로 누르는 곳. X와 달리 우선순위가 낮아서 위에 겹친 팝업·체력바가 먼저 잡힌다
class GiftButton extends Node2D:
	var boss
	var priority := 0

	func press(point: Vector2, button: int) -> int:
		if button == MOUSE_BUTTON_LEFT and boss._gift_at(point):
			boss._gift()
			return 1
		return 0

	func is_button_at(point: Vector2) -> bool:
		return boss._gift_at(point)


# --- "받기 ▶" ---

## 본문에 받기 버튼이 보이는 때 (평소 모습일 때만)
func _gift_visible() -> bool:
	return state == IDLE or state == SLAM_LAND or state == SLAM_BACK


func _gift_at(point: Vector2) -> bool:
	if not _gift_visible() or gift_cd > 0.0 or Game.state != Game.State.PLAYING:
		return false
	return Rect2(global_position + GIFT_BTN.position, GIFT_BTN.size).grow(2.0).has_point(point)


## 받기를 누르면: 대개는 광고가 더 쏟아지고, 가끔은 진짜 선물(체력)이 나온다
func _gift() -> void:
	gift_cd = 5.0
	var at := global_position + GIFT_BTN.get_center()
	Game.stats.gifts += 1
	if randf() < 0.25:
		gift_msg = "진짜 선물?!"
		Game.heal(Game.GIFT_HEAL)
		Sfx.play("revive", -2.0)
		if Game.fx:
			Game.fx.float_text(at + Vector2(0, -12), "체력 +%d" % Game.GIFT_HEAL, Game.GREEN, true)
		Game.say("어... 이건 진짜였네요")
	else:
		gift_msg = "선물: 광고 2개"
		Sfx.play("fanfare", -4.0, 1.2)
		for i in 2:
			Game.main.spawn_popup(at + Vector2(-30.0 + i * 60.0, 30.0), Vector2(-90.0 + i * 180.0, 120.0))
		Game.say("선물 받으셨습니다!! (광고)")


# --- 그리기 ---

## 공격 예고 세기 (0 = 예고 없음). 예고가 길수록 점점 세게 떤다
func _tell_k() -> float:
	match state:
		TELL:
			return clampf(st / maxf(tell_time, 0.01), 0.2, 1.0)
		SLAM_UP:
			return 0.5
		SLAM_AIM:
			return 0.5 + 0.5 * clampf(st / 0.95, 0.0, 1.0)
	return 0.0


func _draw() -> void:
	# 소리 고리 (창이 어디 있든 창 가운데서 퍼진다)
	for ring in rings:
		var c := Color(Game.PINK, 0.25 + 0.6 * minf(Game.volume, 1.0)) if Game.volume > 0.001 else Color(Game.DIM, 0.3)
		if ring.get("howl", false):
			c = Color(Game.RED, 0.8)
		draw_arc(Vector2.ZERO, ring.r, 0.0, TAU, 72, c, 2.0)
	# 내려찍기 예고: 떨어질 자리에 창 잔상 + 바닥에 빨간 줄
	if state == SLAM_AIM or state == SLAM_UP:
		var fy := Game.floor_y - global_position.y
		var ghost := Rect2(Vector2(-SIZE.x * 0.5, fy - SIZE.y), SIZE)
		var ga := 0.12 + 0.18 * (clampf(st / 0.95, 0.0, 1.0) if state == SLAM_AIM else 0.0)
		draw_rect(ghost, Color(Game.RED, ga * 0.5))
		Px.dashed(self, ghost, Color(Game.RED, ga + 0.25), 4.0)
		if int(st * 10.0) % 2 == 0:
			for i in 8:
				draw_rect(Rect2(-SIZE.x * 0.5 + i * SIZE.x / 8.0, fy - 3.0, SIZE.x / 16.0, 3.0), Game.RED)
	if open_k <= 0.01:
		return
	# 공격 직전: 창이 덜덜 떨리고 테두리·X가 빨갛게 깜빡인다
	var tk := _tell_k()
	var warn := tk > 0.0 and int(Game.now * 12.0) % 2 == 0
	if Game.boosted():
		tk = maxf(tk, 0.7)   # 음량 부스트: 스피커가 떨린다
	var jit := Vector2.ZERO
	if tk > 0.0:
		var amp := roundf(1.0 + tk * 2.0)
		jit = Vector2(randi_range(-1, 1), randi_range(-1, 1)) * amp
	var open_s := open_k if state == CLOSED or state == DEAD else Px.pop_scale(open_k)
	draw_set_transform(jit + recoil.round(), 0.0, Vector2(open_s, open_s))
	var r := Rect2(-SIZE * 0.5, SIZE)
	var stunned := state == STUN
	# 몸통 윤곽: 평소엔 분홍 후광, 응답 없을 때는 노랗게 (지금 때려!)
	var halo := Color(Game.PINK, 0.16)
	if stunned:
		halo = Color(Game.ACCENT, 0.25 + 0.2 * sin(Game.now * 10.0))
	elif warn:
		halo = Color(Game.RED, 0.35)
	Px.notched(self, r.grow(4.0), 3.0, Color(halo, halo.a * 0.5))
	Px.notched(self, r.grow(2.0), 2.0, halo)
	# 아래쪽 알림 구멍 (총알이 여기서 나온다)
	var grille := Rect2(-14, r.end.y - 3.0, 28, 7)
	var lit := (state == TELL and tell_kind == "volley") or state == VOLLEY
	Px.notched(self, grille.grow(1.0), 1.0, Color(0, 0, 0, 0.8))
	Px.notched(self, grille, 1.0, (Game.PINK if int(Game.now * 14.0) % 2 == 0 else Game.RED) if lit else Color(0.3, 0.25, 0.4))
	for i in 3:
		draw_rect(Rect2(grille.position.x + 5.0 + i * 7.0, grille.position.y + 2.0, 4, 2), Color(0, 0, 0, 0.55))
	Px.frame(self, r, Game.RED if warn else Game.LINE, Color(0.11, 0.08, 0.17), 2.0, Vector2(5, 5))
	# 제목줄
	var tb := Rect2(r.position + Vector2(2, 2), Vector2(SIZE.x - 4.0, TITLE_H))
	var tcol := Game.PINK
	var title := "축하합니다!! 이벤트 당첨"
	if enraged > 0.0:
		tcol = Game.RED if int(Game.now * 6.0) % 2 == 0 else Color(0.7, 0.15, 0.15)
		title = "광폭화!!"
	if stunned:
		tcol = Color(0.55, 0.55, 0.6)
		title = "광고.exe (응답 없음)"
	draw_rect(tb, tcol)
	Px.text(self, tb.position + Vector2(4, 2), title, 10, Game.BG, Game.font_small)
	# 본문
	var cx := 0.0
	var by := r.position.y + TITLE_H + 4.0
	match state:
		TELL, VOLLEY, SOUND:
			_draw_tell(by)
		SLAM_UP, SLAM_AIM, SLAM_FALL:
			Px.text_center(self, Vector2(cx, by + 30), "창 떨어짐 주의", 12, Game.RED, Game.font_bold)
			Px.text_center(self, Vector2(cx, by + 50), "▼ ▼ ▼", 12, Game.RED, Game.font_bold)
		STUN:
			# 응답 없는 창: 본문이 허옇게 날아간다
			var body := Rect2(r.position.x + 2.0, tb.end.y, SIZE.x - 4.0, r.end.y - 2.0 - tb.end.y)
			draw_rect(body, Color(0.78, 0.78, 0.82))
			var dots := ".".repeat(int(Game.now * 3.0) % 4)
			Px.text(self, Vector2(-30, by + 24), "응답 없음" + dots, 12, Color(0.25, 0.24, 0.3), Game.font_bold)
			var k := 1.0 - st / Game.STUN_TIME
			draw_rect(Rect2(-40, by + 46, 80, 5), Color(0.25, 0.24, 0.3))
			draw_rect(Rect2(-39, by + 47, 78 * k, 3), Game.ACCENT)
		_:
			var blink := int(Game.now * 3.0) % 2 == 0
			Px.text_center(self, Vector2(cx, by + 12), "★ 축하합니다 ★", 12, Game.ACCENT if blink else Game.PINK, Game.font_bold)
			Px.text_center(self, Vector2(cx, by + 29), "999번째 방문자님!", 12, Game.TEXT, Game.font)
			Px.text_center(self, Vector2(cx, by + 44), "선물 받아 가세요", 10, Game.DIM, Game.font_small)
			var btn := GIFT_BTN
			if gift_cd > 0.0:
				Px.notched(self, btn, 1.0, Color(0.3, 0.25, 0.4))
				Px.text_center(self, btn.get_center(), gift_msg if gift_cd > 3.0 else "받는 중...", 10, Game.DIM, Game.font_small)
			else:
				var hov := is_instance_valid(Game.hand) and _gift_at(Game.hand.mouse)
				Px.notched(self, btn.grow(1.0) if hov else btn, 1.0, Game.TEXT if hov else Game.ACCENT)
				Px.text_center(self, btn.get_center(), "받기 ▶", 10, Game.BG, Game.font_small)
	# X 버튼
	var xr := _x_rect_local()
	if Game.admin_t > 0.0:
		# 관리자 권한: X에 자물쇠 테두리
		Px.notched(self, xr.grow(2.0), 1.0, Game.ACCENT if int(Game.now * 6.0) % 2 == 0 else Game.TEXT)
		Px.text_outline(self, xr.position + Vector2(-8, -13), "관리자", 10, Game.ACCENT, Game.font_small, Vector2(1, 1))
	Px.notched(self, xr, 1.0, Game.ACCENT if stunned else (Game.RED if warn else Game.LINE))
	Px.text_center(self, xr.get_center() + Vector2(0, -1), "×", 10, Game.BG, Game.font_small)
	if not stunned and stun > 0.0:
		# 경직 게이지 (창 아래쪽 가는 줄)
		draw_rect(Rect2(r.position.x + 2, r.end.y - 4, (SIZE.x - 4.0) * stun / Game.STUN_MAX, 2), Color(1, 1, 1, 0.5))
	if flash > 0.0:
		Px.notched(self, r, 2.0, Color(1, 1, 1, flash / 0.12 * 0.6))
	draw_set_transform(Vector2.ZERO)


func _draw_tell(by: float) -> void:
	match tell_kind:
		"volley":
			Px.text_center(self, Vector2(0, by + 26), "새 알림 %d개" % maxi(volley_left, 1), 12, Game.PINK, Game.font_bold)
			Px.text_center(self, Vector2(0, by + 46), "! ! !", 12, Game.PINK, Game.font_bold)
		"sound":
			Px.text_center(self, Vector2(0, by + 26), "소리를 켜 주세요", 12, Game.TEXT, Game.font_bold)
			Px.text_center(self, Vector2(0, by + 46), "♪ ♪ ♪", 12, Game.PINK if int(Game.now * 6.0) % 2 == 0 else Game.ACCENT, Game.font_bold)
		"popups":
			Px.text_center(self, Vector2(0, by + 34), "관련 광고 더 보기", 12, Game.TEXT, Game.font_bold)
		"999":
			Px.text_center(self, Vector2(0, by + 34), "999 당첨!!", 24, Game.ACCENT, Game.font_bold)
		_:
			Px.text_center(self, Vector2(0, by + 34), "...", 12, Game.TEXT, Game.font_bold)
