extends Node
## 전역 상태와 밸런스 값. 오토로드 이름은 "Game".
## 규칙을 바꾸고 싶으면 아래 상수부터 건드리면 된다.
##
## 핵심 규칙 (슬롭 홍수):
##   찻지피티가 슬롭을 쏟아붓고, 슬롭은 경기장에 쌓인다.
##   쌓인 슬롭의 양 + 맞은 공격(스팸)이 "슬롭 수위". 100%에서 3초 버티지 못하면 파묻혀서 패배.
##   더미 속에 섞인 사람 작품(진짜 사진)을 찾아 보관함으로 보내면 큰 점수 + 주변 슬롭 정화.
##   AI가 만든 가짜 사진을 보관함에 보내거나 진짜를 부수면 수위가 확 오른다.

signal popup(text: String, color: Color)
signal boss_said(text: String)
signal state_changed(new_state: int)
signal player_hurt
signal upgrade_offered(choices: Array)
signal combo_changed(combo: int)
signal rescued_art(tex: String)

enum State { TITLE, PLAYING, PAUSED, UPGRADE, RESULT }

## 슬롭 분류
## OBVIOUS   = 누가 봐도 AI (새우 예수, 손가락 6개, 애니풍 프사, 충격 썸네일, 장황한 말풍선, 뭉개진 글씨 포스터)
## DISGUISED = 사람 사진처럼 생긴 AI 사진 (설명은 똑같고 그림 속 어딘가가 이상함)
## HUMAN     = 사람이 찍은/그린 진짜 (보관함으로 구출하면 큰 점수, 부수면 감점)
## BULLET    = 찻지피티가 쏘는 말풍선 탄막
enum Cat { OBVIOUS, DISGUISED, HUMAN, BULLET }

# --- 물리 레이어 (비트값) ---
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_SLOP := 4
const LAYER_BOSS := 8

# --- 기본값 ---
const MAX_MANA := 100.0
const MANA_REGEN := 16.0
const GAUGE_MAX := 100.0
const REGENERATE_DAMAGE := 30.0

# --- 슬롭 수위 ---
const CAPACITY := 200.0         # 수위 100% = 쌓인 슬롭 무게 합 (밈 1장 = 1, 가짜 사진 = 1.5)
const BURY_TIME := 3.0          # 100%에서 이만큼 버티면 패배
const SPAM_DECAY := 0.4         # 스팸(맞아서 오른 수위)은 초당 이만큼 + 쌓인 양의 3%씩 빠진다
const SPAM_MAX := 0.45          # 스팸은 수위 한도의 이 비율까지만 쌓인다
const SPAM_FALL := 3.0          # 떨어지는 슬롭에 깔림
const SPAM_BULLET := 4.0        # 말풍선 탄에 맞음
const SPAM_LASER := 6.0         # 환각 레이저에 맞음
const SPAM_HUMAN := 10.0        # 사람 작품을 부숨
const SPAM_FAKE_ARCHIVED := 8.0 # 가짜 사진을 보관함에 보냄
const RESCUE_PURGE := 14        # 사람 작품을 구하면 플레이어 주변 슬롭 이만큼 정화

## 보스는 버전업하며 4번 싸운다. 마지막 버전을 이기면 승리.
const VERSION_NAMES := ["찻지피티 1", "찻지피티 2 Turbo", "찻지피티 3 Pro", "찻지피티 4 Ultra Omni Max"]
const LAST_VERSION := 4

const SCORE_MEME := 10
const SCORE_FAKE := 150
const SCORE_RING_OUT := 15
const SCORE_RESCUE := 500
const SCORE_BULLET := 5
const GAUGE_MEME := 0.35
const GAUGE_FAKE := 6.0
const GAUGE_RESCUE := 15.0
const GAUGE_BULLET := 1.5
const COMBO_WINDOW := 0.6       # 이 시간 안에 연달아 부수면 연쇄
const COMBO_MILESTONES := [10, 25, 50, 100, 200]
const PURGE_PER_FRAME := 12     # 대청소는 가까운 것부터 한 프레임에 이만큼씩 찢어진다

## 버전 사이에 고르는 프롬프트 카드 (업그레이드). max = 최대 중첩
const UPGRADES := [
	{"id": "zap_cd", "prompt": "번개 좀 더 자주 쏘게 해줘", "effect": "번개 재사용 대기 -30%", "max": 2},
	{"id": "chain", "prompt": "번개가 옆 슬롭까지 튀게 해줘", "effect": "번개 연쇄 +2", "max": 2},
	{"id": "blast", "prompt": "불덩이 더 크게. 아주 크게", "effect": "폭발 범위 +40%", "max": 2},
	{"id": "clump", "prompt": "한 번에 더 많이 집게 해줘", "effect": "염력으로 집는 슬롭 +4장", "max": 2},
	{"id": "throw", "prompt": "던지는 힘 좀 키워줘", "effect": "던지기 위력 +50%", "max": 2},
	{"id": "pop_boom", "prompt": "슬롭이 부서질 때 터지게 해줘", "effect": "밈 슬롭이 부서지면 15% 확률로 작은 폭발", "max": 2},
	{"id": "shield", "prompt": "방어막 좀 아껴 쓰게 해줘", "effect": "방어막 마나 -40%, 퍼펙트 반사 피해 2배", "max": 1},
	{"id": "mana", "prompt": "마나가 빨리 차게 해줘", "effect": "마나 회복 +50%", "max": 2},
	{"id": "capacity", "prompt": "더미가 좀 쌓여도 버티게 해줘", "effect": "슬롭 수위 한도 +20%", "max": 2},
	{"id": "auto_reveal", "prompt": "가짜 사진은 알아서 찾아줘", "effect": "8초마다 공짜 AI 판별", "max": 1},
	{"id": "gauge", "prompt": "Regenerate 좀 빨리 쓰게 해줘", "effect": "Regenerate 게이지 +50%", "max": 2},
]

var state: int = State.TITLE
var state_time := 0.0  # 현재 상태가 된 뒤 흐른 게임 시간(초)

var mana := MAX_MANA
var gauge := 0.0
var score := 0
var slop_weight := 0.0          # 경기장에 있는 슬롭 무게 합 (slop.gd가 더하고 뺀다)
var spam := 0.0                 # 맞아서 오른 수위 (천천히 빠진다)
var bury_time := 0.0
var slop_destroyed := 0
var disguised_caught := 0
var human_destroyed := 0
var rescued := 0
var fakes_archived := 0
var reflects := 0
var ring_outs := 0
var best_combo := 0
var biggest_blast := 0
var victory := false
var play_time := 0.0
var version := 1
var upgrades := {}
var offer: Array = []
var combo := 0
var combo_time := -10.0

## 글꼴: 사람(플레이어) 쪽은 손으로 쓴 느낌, 찻지피티(AI) 쪽은 매끈한 기본 글꼴.
var font: Font        # 화면 글자 (도현체: 손으로 칠한 간판 느낌)
var font_hand: Font   # 제목·큰 알림·도장 (동해독도체: 붓펜으로 휘갈긴 느낌)
var font_ai: Font     # 찻지피티 창, 찻지피티 대사, 슬롭 속 글자 (Pretendard)
## 씬이 새로 열릴 때마다 main.gd가 채워 넣는다.
var player = null
var boss = null
var world: Node3D = null
var shreds = null

var _purge_queue: Array = []
var _hitstop_left := 0.0        # 남은 히트스톱 (느려지지 않은 시간 기준, 초)
var _throw_stop_cd := 0.0
var _alarm_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	font_ai = load("res://assets/fonts/Pretendard-Bold.otf") as Font
	font = load("res://assets/fonts/DoHyeon-Regular.ttf") as Font
	font_hand = load("res://assets/fonts/EastSeaDokdo-Regular.ttf") as Font
	# 도현체·동해독도체에 없는 기호(가운뎃점, 체크 등)는 Pretendard에서 빌려 온다
	for f in [font, font_hand]:
		if f is FontFile:
			(f as FontFile).fallbacks = [font_ai]
	_setup_input()


func reset() -> void:
	mana = MAX_MANA
	gauge = 0.0
	score = 0
	slop_weight = 0.0
	spam = 0.0
	bury_time = 0.0
	slop_destroyed = 0
	disguised_caught = 0
	human_destroyed = 0
	rescued = 0
	fakes_archived = 0
	reflects = 0
	ring_outs = 0
	best_combo = 0
	biggest_blast = 0
	victory = false
	play_time = 0.0
	version = 1
	upgrades = {}
	offer = []
	combo = 0
	combo_time = -10.0
	player = null
	boss = null
	world = null
	shreds = null
	_purge_queue.clear()
	set_state(State.TITLE)


func set_state(s: int) -> void:
	state = s
	state_time = 0.0
	Engine.time_scale = 1.0
	_hitstop_left = 0.0
	if s == State.PLAYING:
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif s == State.PAUSED or s == State.UPGRADE:
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if s != State.PLAYING:
		Sfx.set_pour(false)
	state_changed.emit(s)


func is_playing() -> bool:
	return state == State.PLAYING


func time_in_state() -> float:
	return state_time


## 한글은 기본으로 글자 사이 어디서든 줄이 바뀐다("보관함\n으로"). 띄어쓰기에서만 바뀌도록
## 붙어 있는 글자 사이에 보이지 않는 WORD JOINER(U+2060)를 넣는다. 화면에 보여 줄 때만 쓴다.
static func keep_words(s: String) -> String:
	var out := PackedStringArray()
	var n := s.length()
	for i in n:
		var c := s[i]
		out.append(c)
		if i + 1 < n and c != " " and c != "\n" and s[i + 1] != " " and s[i + 1] != "\n":
			out.append(String.chr(0x2060))
	return "".join(out)


func version_name(v := -1) -> String:
	if v < 0:
		v = version
	return VERSION_NAMES[clampi(v, 1, LAST_VERSION) - 1]


func _process(delta: float) -> void:
	state_time += delta
	if Engine.time_scale < 1.0:
		_hitstop_left -= delta / maxf(Engine.time_scale, 0.01)
		if _hitstop_left <= 0.0:
			Engine.time_scale = 1.0
	_throw_stop_cd = maxf(0.0, _throw_stop_cd - delta)
	_run_purge()
	if state != State.PLAYING:
		return
	play_time += delta
	spam = clampf(spam - (SPAM_DECAY + spam * 0.03) * delta, 0.0, capacity() * SPAM_MAX)
	_tick_bury(delta)
	if combo > 0 and play_time - combo_time > COMBO_WINDOW:
		combo = 0
		combo_changed.emit(0)
	# 브라우저에서는 Esc를 누르면 마우스 잠금이 풀린다. 그러면 일시정지로 바꾼다.
	# (화면 없는 헤드리스 실행이나 손동작으로만 할 때는 건너뜀)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and state_time > 0.5 \
			and DisplayServer.get_name() != "headless" and not _hand_active():
		set_state(State.PAUSED)


func _tick_bury(delta: float) -> void:
	var lv := level()
	if boss != null and is_instance_valid(boss) and boss.dead:
		bury_time = 0.0  # 보스가 쓰러지는 중엔 안 진다
		return
	if lv >= 1.0:
		if bury_time == 0.0:
			popup.emit("슬롭에 파묻히는 중! 빨리 치우세요!", Color(1.0, 0.3, 0.25))
		bury_time += delta
		if bury_time >= BURY_TIME:
			end_game(false)
	else:
		bury_time = maxf(0.0, bury_time - delta * 2.0)
	_alarm_t -= delta
	if lv >= 0.85 and _alarm_t <= 0.0:
		_alarm_t = 1.0 if lv >= 1.0 else 1.6
		Sfx.play("alarm", -8.0 if lv < 1.0 else -3.0)


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		if state == State.TITLE or state == State.PAUSED:
			set_state(State.PLAYING)
			Sfx.play("click")
			get_viewport().set_input_as_handled()
		return
	if state == State.UPGRADE:
		for i in 3:
			if event.is_action_pressed("pick_%d" % (i + 1)):
				choose_upgrade(i)
				get_viewport().set_input_as_handled()
				return
	if event.is_action_pressed("pause"):
		if state == State.PLAYING:
			set_state(State.PAUSED)
		elif state == State.PAUSED:
			set_state(State.PLAYING)


## 손동작 "엄지 위" = 시작 / 계속 / 카드 고르기 / 다시 하기
func on_thumb_up() -> void:
	if state == State.TITLE or state == State.PAUSED:
		set_state(State.PLAYING)
		Sfx.play("click")
	elif state == State.UPGRADE and state_time > 0.6:
		choose_upgrade(hand_pick_index())
	elif state == State.RESULT and state_time > 1.5:
		get_tree().reload_current_scene()


## 업그레이드 화면에서 손이 가리키는 카드 (화면을 셋으로 나눔)
func hand_pick_index() -> int:
	var hand = _hand()
	if hand == null:
		return 1
	return clampi(int(hand.screen_uv().x * 3.0), 0, 2)


func _hand():
	return get_node_or_null("/root/Hand")


func _hand_active() -> bool:
	var hand = _hand()
	return hand != null and hand.is_active()


# --- 업그레이드 ---

func up(id: String) -> int:
	return int(upgrades.get(id, 0))


func roll_upgrades() -> Array:
	var pool: Array = []
	for u in UPGRADES:
		if up(u["id"]) < int(u["max"]):
			pool.append(u)
	pool.shuffle()
	return pool.slice(0, 3)


## 보스 한 버전을 이기면 boss.gd가 부른다
func start_upgrade() -> void:
	offer = roll_upgrades()
	if offer.is_empty():
		_next_version()
		return
	set_state(State.UPGRADE)
	upgrade_offered.emit(offer)


func choose_upgrade(i: int) -> void:
	if state != State.UPGRADE or i < 0 or i >= offer.size():
		return
	var u: Dictionary = offer[i]
	var id: String = u["id"]
	upgrades[id] = up(id) + 1
	Sfx.play("click")
	popup.emit("프롬프트 적용: " + str(u["effect"]), Color(0.6, 1.0, 0.8))
	_next_version()


func _next_version() -> void:
	version = mini(version + 1, LAST_VERSION)
	set_state(State.PLAYING)
	if boss != null and is_instance_valid(boss):
		boss.start_version(version)


func mana_regen() -> float:
	return MANA_REGEN * (1.0 + 0.5 * up("mana"))


# --- 슬롭 수위 ---

func capacity() -> float:
	return CAPACITY * (1.0 + 0.2 * up("capacity"))


## 0 = 깨끗, 1 = 파묻히기 직전
func level() -> float:
	return (slop_weight + spam) / capacity()


func add_slop_weight(w: float) -> void:
	slop_weight = maxf(0.0, slop_weight + w)


# --- 점수/피해 ---

func add_gauge(amount: float) -> void:
	gauge = minf(GAUGE_MAX, gauge + amount * (1.0 + 0.5 * up("gauge")))


## 플레이어가 맞았다. 하트 대신 슬롭 수위가 오른다. 무적 시간 판정은 player.gd의 take_hit에서 한다.
func damage_player(reason: String, amount: float) -> void:
	if state != State.PLAYING:
		return
	spam += amount
	player_hurt.emit()
	popup.emit("%s  수위 +%d" % [reason, roundi(amount)], Color(1.0, 0.35, 0.35))
	Sfx.play("hurt")


## 슬롭 한 장이 사라질 때 slop.gd가 부른다. how = break / ringout / boss / archive / purge
func slop_removed(s, how: String, at: Vector3) -> void:
	var cat: int = s.category
	if cat == Cat.HUMAN:
		if how == "archive":
			_on_rescued(s, at)
		else:
			_on_human_lost(how)
		return
	if how == "archive":
		# 가짜 사진을 진짜라고 보관함에 보냈다
		fakes_archived += 1
		spam += SPAM_FAKE_ARCHIVED
		popup.emit("가짜였어요! AI가 만든 사진  수위 +%d" % roundi(SPAM_FAKE_ARCHIVED), Color(1.0, 0.35, 0.3))
		Sfx.play("wrong")
		if shreds != null:
			shreds.burst(s.tex, s.visual.global_transform, s.size, Vector3(0, 2, -3))
		if boss != null and is_instance_valid(boss):
			boss.on_fake_archived()
		return
	slop_destroyed += 1
	var base := SCORE_MEME
	# 대청소로 찢긴 건 게이지를 안 채운다 (Regenerate가 스스로 다시 차지 않게)
	var fill: bool = how != "purge"
	if cat == Cat.DISGUISED:
		base = SCORE_FAKE
		disguised_caught += 1
		if fill:
			add_gauge(GAUGE_FAKE)
			popup.emit("가짜 사진 적발! +%d" % SCORE_FAKE, Color(1.0, 0.8, 0.2))
	elif fill:
		add_gauge(GAUGE_MEME)
	if how == "ringout":
		ring_outs += 1
		base += SCORE_RING_OUT
	if play_time - combo_time < COMBO_WINDOW:
		combo += 1
	else:
		combo = 1
	combo_time = play_time
	best_combo = maxi(best_combo, combo)
	combo_changed.emit(combo)
	score += roundi(base * combo_mult())
	if how != "ringout":
		Sfx.play("shred", -3.0, 1.0 + minf(combo, 30) * 0.02, at)
	if combo in COMBO_MILESTONES:
		popup.emit("연쇄 x%d!" % combo, Color(1.0, 0.65, 0.2))


func combo_mult() -> float:
	return 1.0 + minf(combo, 50) * 0.1


func _on_rescued(s, at: Vector3) -> void:
	rescued += 1
	score += SCORE_RESCUE
	add_gauge(GAUGE_RESCUE)
	popup.emit("사람 작품 구출! +%d  주변 슬롭 정화" % SCORE_RESCUE, Color(1.0, 0.85, 0.3))
	Sfx.play("rescue")
	hitstop(0.08, 0.2)
	rescued_art.emit(s.tex)
	if world != null and world.has_method("hang_in_gallery"):
		world.hang_in_gallery(s.tex, at)
	if player != null and is_instance_valid(player):
		purge(player.global_position, RESCUE_PURGE)


func _on_human_lost(how: String) -> void:
	human_destroyed += 1
	spam += SPAM_HUMAN
	player_hurt.emit()
	if how == "boss":
		popup.emit("찻지피티가 사람 작품을 학습했다!  수위 +%d" % roundi(SPAM_HUMAN), Color(1.0, 0.35, 0.35))
	else:
		popup.emit("사람이 만든 진짜였어요!  수위 +%d" % roundi(SPAM_HUMAN), Color(1.0, 0.35, 0.35))
	Sfx.play("wrong")
	if boss != null and is_instance_valid(boss):
		boss.on_human_destroyed()


## 말풍선 탄을 터뜨렸을 때 bullet.gd가 부른다
func on_bullet_popped() -> int:
	score += SCORE_BULLET
	add_gauge(GAUGE_BULLET)
	return SCORE_BULLET


## 던진 슬롭이 보스에 맞았을 때 (짧은 멈칫)
func on_throw_hit() -> void:
	Sfx.play("boss_hit", -2.0)
	if _throw_stop_cd <= 0.0:
		_throw_stop_cd = 0.15
		hitstop(0.045, 0.05)


## 히트스톱/슬로모션. sec = 멈칫하는 시간(느려지기 전 시간 기준, 초)
func hitstop(sec: float, scale := 0.05) -> void:
	if state != State.PLAYING:
		return
	Engine.time_scale = minf(Engine.time_scale, scale)
	_hitstop_left = maxf(_hitstop_left, sec)


## 폭발: 반경 안의 슬롭에 피해(가운데일수록 큼) + 밀쳐내기. 보스 피해는 부른 쪽에서 따로 준다.
## 부순 개수를 돌려준다.
func blast(pos: Vector3, radius: float, damage: float, knock: float, source: String) -> int:
	var kills := 0
	for s in get_tree().get_nodes_in_group("slop"):
		if not is_instance_valid(s) or s.dead:
			continue
		var to: Vector3 = s.global_position - pos
		var reach: float = radius + s.radius
		var d := to.length()
		if d > reach:
			continue
		var k := 1.0 - d / reach
		var dir: Vector3 = to / d if d > 0.01 else Vector3.UP
		dir = (dir + Vector3.UP * 0.8).normalized()
		s.push(dir * knock * (0.4 + 0.6 * k))
		s.take_damage(damage * (0.3 + 0.7 * minf(1.0, k / 0.6)), source)
		if s.dead:
			kills += 1
	if source == "fire":
		biggest_blast = maxi(biggest_blast, kills)
		if kills >= 20:
			hitstop(0.35, 0.3)
			popup.emit("한 방에 %d장!" % kills, Color(1.0, 0.75, 0.3))
		elif kills >= 8:
			hitstop(0.06, 0.05)
	return kills


## "부서질 때 폭발" 업그레이드용 작은 폭발 (call_deferred로 불러 연쇄가 한 프레임에 몰리지 않게)
func chain_blast(pos: Vector3) -> void:
	if world == null or not is_instance_valid(world):
		return
	var fx: GDScript = load("res://scripts/fx.gd")
	fx.explosion(world, pos, 2.6, Color(1.0, 0.6, 0.2))
	Sfx.play("pop", -4.0, 1.0, pos)
	blast(pos, 2.6, 1.6, 9.0, "chain")  # 1.6 = 밈 슬롭 대부분을 한 번에 부수는 피해
	if boss != null and is_instance_valid(boss) and boss.is_point_near(pos, 2.6):
		boss.take_damage(2.0, "chain")


## 던진 슬롭이 더미에 꽂혔을 때 주변을 튕겨 낸다 (call_deferred로 부른다)
func splash(pos: Vector3) -> void:
	if world == null or not is_instance_valid(world):
		return
	blast(pos, 1.8, 0.5, 7.0, "splash")


## 대청소: origin에서 가까운 슬롭부터 차례로 찢어 버린다 (사람 작품은 남긴다).
## limit > 0 이면 가까운 것 그만큼만.
func purge(origin: Vector3, limit := -1) -> void:
	var list: Array = []
	for s in get_tree().get_nodes_in_group("slop_body"):
		if is_instance_valid(s) and not s.dead and s.category != Cat.HUMAN and not s.is_held():
			list.append([s.global_position.distance_squared_to(origin), s])
	list.sort_custom(func(a, b): return a[0] < b[0])
	if limit > 0 and list.size() > limit:
		list.resize(limit)
	for e in list:
		_purge_queue.append(e[1])


func purge_pending() -> int:
	return _purge_queue.size()


func _run_purge() -> void:
	var n := 0
	while not _purge_queue.is_empty() and n < PURGE_PER_FRAME:
		var s = _purge_queue.pop_front()
		if is_instance_valid(s) and not s.dead:
			s.purge()
			n += 1


func end_game(won: bool) -> void:
	if state == State.RESULT:
		return
	victory = won
	Sfx.play("rescue" if won else "power_down")
	set_state(State.RESULT)


func play_time_text() -> String:
	var total := int(play_time)
	return "%d분 %02d초" % [total / 60, total % 60]


## 결과 카드 텍스트 (복사 버튼용)
func result_text() -> String:
	var t := "[찻지피티 슬롭 파괴]\n"
	t += "슬롭 %d장 박살, 사람 작품 %d점 구출\n" % [slop_destroyed, rescued]
	t += "가짜 사진 적발 %d장, 한 방에 최대 %d장, 최대 %d 연쇄\n" % [disguised_caught, biggest_blast, best_combo]
	if human_destroyed > 0 or fakes_archived > 0:
		t += "실수: 진짜를 %d번 부수고, 가짜를 %d번 보관함\n" % [human_destroyed, fakes_archived]
	if victory:
		t += "결과: %s까지 전부 격파 (%s)\n" % [version_name(LAST_VERSION), play_time_text()]
	else:
		t += "결과: %s에서 슬롭에 파묻힘 (%s 버팀)\n" % [version_name(), play_time_text()]
	t += "점수 %d" % score
	return t


# --- 입력 (한글 자판에서도 되도록 물리 키 기준) ---

func _setup_input() -> void:
	_bind_key("move_forward", KEY_W)
	_bind_key("move_forward", KEY_UP)
	_bind_key("move_back", KEY_S)
	_bind_key("move_back", KEY_DOWN)
	_bind_key("move_left", KEY_A)
	_bind_key("move_left", KEY_LEFT)
	_bind_key("move_right", KEY_D)
	_bind_key("move_right", KEY_RIGHT)
	_bind_key("jump", KEY_SPACE)
	_bind_key("dash", KEY_SHIFT)
	_bind_key("grab", KEY_E)
	_bind_key("reveal", KEY_Q)
	_bind_key("ultimate", KEY_R)
	_bind_key("hand_tracker", KEY_H)
	_bind_key("pause", KEY_ESCAPE)
	_bind_key("pause", KEY_P)
	_bind_key("pick_1", KEY_1)
	_bind_key("pick_2", KEY_2)
	_bind_key("pick_3", KEY_3)
	_bind_mouse("cast", MOUSE_BUTTON_LEFT)
	_bind_mouse("shield", MOUSE_BUTTON_RIGHT)
	# 트랙패드용 보조 키
	_bind_key("shield", KEY_F)


func _bind_key(action: StringName, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)


func _bind_mouse(action: StringName, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
