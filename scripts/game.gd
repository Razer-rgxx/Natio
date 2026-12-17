extends Node
## 전역 상태와 밸런스 값. 오토로드 이름은 "Game".
## 규칙을 바꾸고 싶으면 아래 상수부터 건드리면 된다.

signal popup(text: String, color: Color)
signal boss_said(text: String)
signal state_changed(new_state: int)
signal player_hurt
signal upgrade_offered(choices: Array)

enum State { TITLE, PLAYING, PAUSED, UPGRADE, RESULT }

## 슬롭 분류
## OBVIOUS   = 누가 봐도 AI (새우 예수, 손가락 6개, 애니풍 프사, 충격 썸네일, 장황한 말풍선, 뭉개진 글씨 포스터)
## DISGUISED = 사람 사진처럼 생긴 AI 사진 (설명은 똑같고 그림 속 어딘가가 이상함)
## HUMAN     = 사람이 찍은/그린 진짜 (부수면 감점)
## BULLET    = 찻지피티가 쏘는 말풍선 탄막
enum Cat { OBVIOUS, DISGUISED, HUMAN, BULLET }

# --- 물리 레이어 (비트값) ---
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_SLOP := 4
const LAYER_BOSS := 8

# --- 기획 결정값 ---
## 사람이 만든 진짜를 부수면 하트 감점 (인계서 6번 질문. 기본값: 유지)
const HUMAN_PENALTY := true
const MAX_HEARTS := 6
const MAX_MANA := 100.0
const MANA_REGEN := 16.0
const GAUGE_MAX := 100.0
const REGENERATE_DAMAGE := 30.0

## 보스는 버전업하며 4번 싸운다. 마지막 버전을 이기면 승리.
const VERSION_NAMES := ["찻지피티 1", "찻지피티 2 Turbo", "찻지피티 3 Pro", "찻지피티 4 Ultra Omni Max"]
const LAST_VERSION := 4

const SCORE_OBVIOUS := 100
const SCORE_DISGUISED := 300
const SCORE_BULLET := 10
const SCORE_RING_OUT := 50
const GAUGE_OBVIOUS := 8.0
const GAUGE_DISGUISED := 15.0
const GAUGE_BULLET := 1.5
const COMBO_WINDOW := 0.7  # 이 시간 안에 연달아 부수면 연쇄 보너스

## 버전 사이에 고르는 프롬프트 카드 (업그레이드). max = 최대 중첩
const UPGRADES := [
	{"id": "zap_cd", "prompt": "번개 좀 더 자주 쏘게 해줘", "effect": "번개 재사용 대기 -30%", "max": 2},
	{"id": "chain", "prompt": "번개가 옆 슬롭까지 튀게 해줘", "effect": "번개가 주변 슬롭 2개로 연쇄", "max": 2},
	{"id": "blast", "prompt": "불덩이 더 크게. 아주 크게", "effect": "폭발 범위 +40%", "max": 2},
	{"id": "throw", "prompt": "던지는 힘 좀 키워줘", "effect": "염력 던지기 위력 +50%", "max": 2},
	{"id": "pop_boom", "prompt": "슬롭이 부서질 때 터지게 해줘", "effect": "노골적 슬롭이 부서지면 작은 폭발 (연쇄!)", "max": 1},
	{"id": "shield", "prompt": "방어막 좀 아껴 쓰게 해줘", "effect": "방어막 마나 -40%, 퍼펙트 반사 피해 2배", "max": 1},
	{"id": "mana", "prompt": "마나가 빨리 차게 해줘", "effect": "마나 회복 +50%", "max": 2},
	{"id": "heart", "prompt": "목숨 하나만 더 줘", "effect": "최대 하트 +1, 하트 1개 회복", "max": 3},
	{"id": "auto_reveal", "prompt": "위장 슬롭은 알아서 찾아줘", "effect": "8초마다 공짜 AI 판별", "max": 1},
	{"id": "gauge", "prompt": "Regenerate 좀 빨리 쓰게 해줘", "effect": "Regenerate 게이지 +50%", "max": 2},
]

var state: int = State.TITLE
var state_time := 0.0  # 현재 상태가 된 뒤 흐른 게임 시간(초)

var hearts := MAX_HEARTS
var max_hearts := MAX_HEARTS
var mana := MAX_MANA
var gauge := 0.0
var score := 0
var slop_destroyed := 0
var disguised_caught := 0
var human_destroyed := 0
var reflects := 0
var ring_outs := 0
var best_combo := 0
var victory := false
var play_time := 0.0
var version := 1
var upgrades := {}
var offer: Array = []
var combo := 0
var combo_time := -10.0

var font: Font
## 씬이 새로 열릴 때마다 main.gd가 채워 넣는다.
var player = null
var boss = null
var world: Node3D = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = load("res://assets/fonts/Pretendard-Bold.otf") as Font
	_setup_input()


func reset() -> void:
	hearts = MAX_HEARTS
	max_hearts = MAX_HEARTS
	mana = MAX_MANA
	gauge = 0.0
	score = 0
	slop_destroyed = 0
	disguised_caught = 0
	human_destroyed = 0
	reflects = 0
	ring_outs = 0
	best_combo = 0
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
	set_state(State.TITLE)


func set_state(s: int) -> void:
	state = s
	state_time = 0.0
	if s == State.PLAYING:
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif s == State.PAUSED or s == State.UPGRADE:
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	state_changed.emit(s)


func is_playing() -> bool:
	return state == State.PLAYING


func time_in_state() -> float:
	return state_time


func version_name(v := -1) -> String:
	if v < 0:
		v = version
	return VERSION_NAMES[clampi(v, 1, LAST_VERSION) - 1]


func _process(delta: float) -> void:
	state_time += delta
	if state != State.PLAYING:
		return
	play_time += delta
	# 브라우저에서는 Esc를 누르면 마우스 잠금이 풀린다. 그러면 일시정지로 바꾼다.
	# (화면 없는 헤드리스 실행이나 손동작으로만 할 때는 건너뜀)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and state_time > 0.5 \
			and DisplayServer.get_name() != "headless" and not _hand_active():
		set_state(State.PAUSED)


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		if state == State.TITLE or state == State.PAUSED:
			set_state(State.PLAYING)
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
	if id == "heart":
		max_hearts += 1
		hearts = mini(max_hearts, hearts + 1)
	popup.emit("프롬프트 적용: " + str(u["effect"]), Color(0.6, 1.0, 0.8))
	_next_version()


func _next_version() -> void:
	version = mini(version + 1, LAST_VERSION)
	set_state(State.PLAYING)
	if boss != null and is_instance_valid(boss):
		boss.start_version(version)


func mana_regen() -> float:
	return MANA_REGEN * (1.0 + 0.5 * up("mana"))


# --- 점수/피해 ---

func add_gauge(amount: float) -> void:
	gauge = minf(GAUGE_MAX, gauge + amount * (1.0 + 0.5 * up("gauge")))


## 플레이어 하트 감소. 무적 시간 판정은 player.gd의 take_hit에서 한다.
func damage_player(reason: String) -> void:
	if state != State.PLAYING:
		return
	hearts -= 1
	player_hurt.emit()
	popup.emit(reason, Color(1.0, 0.35, 0.35))
	if hearts <= 0:
		end_game(false)


## 무언가를 부쉈을 때 호출. 얻은 점수를 돌려준다.
func register_kill(cat: int) -> int:
	if cat == Cat.HUMAN:
		human_destroyed += 1
		if HUMAN_PENALTY:
			damage_player("사람이 만든 진짜였어요! 하트 -1")
		return 0
	var gained := 0
	if cat == Cat.OBVIOUS:
		gained = SCORE_OBVIOUS
		add_gauge(GAUGE_OBVIOUS)
	elif cat == Cat.DISGUISED:
		gained = SCORE_DISGUISED
		disguised_caught += 1
		add_gauge(GAUGE_DISGUISED)
		popup.emit("위장 슬롭 적발!", Color(1.0, 0.8, 0.2))
	elif cat == Cat.BULLET:
		gained = SCORE_BULLET
		add_gauge(GAUGE_BULLET)
	slop_destroyed += 1
	# 연쇄: 짧은 시간에 여러 개를 부수면 보너스
	if cat != Cat.BULLET:
		if play_time - combo_time < COMBO_WINDOW:
			combo += 1
		else:
			combo = 1
		combo_time = play_time
		best_combo = maxi(best_combo, combo)
		if combo >= 3:
			gained += 25 * combo
			popup.emit("연쇄 x%d!" % combo, Color(1.0, 0.65, 0.2))
	score += gained
	return gained


## 폭발: 반경 안의 슬롭에 피해(가운데일수록 큼) + 밀쳐내기. 보스 피해는 부른 쪽에서 따로 준다.
func blast(pos: Vector3, radius: float, damage: float, knock: float, source: String) -> void:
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
		dir = (dir + Vector3.UP * 0.6).normalized()
		s.push(dir * knock * (0.4 + 0.6 * k))
		s.take_damage(damage * (0.3 + 0.7 * minf(1.0, k / 0.6)), source)


## "부서질 때 폭발" 업그레이드용 작은 폭발 (call_deferred로 불러 연쇄가 한 프레임에 몰리지 않게)
func chain_blast(pos: Vector3) -> void:
	if world == null or not is_instance_valid(world):
		return
	var fx: GDScript = load("res://scripts/fx.gd")
	fx.explosion(world, pos, 2.6, Color(1.0, 0.6, 0.2))
	blast(pos, 2.6, 1.6, 9.0, "chain")  # 1.6 = 노골적 슬롭 대부분을 한 번에 부수는 피해
	if boss != null and is_instance_valid(boss) and boss.is_point_near(pos, 2.6):
		boss.take_damage(2.0, "chain")


func end_game(won: bool) -> void:
	if state == State.RESULT:
		return
	victory = won
	set_state(State.RESULT)


func play_time_text() -> String:
	var total := int(play_time)
	return "%d분 %02d초" % [total / 60, total % 60]


## 결과 카드 텍스트 (복사 버튼용)
func result_text() -> String:
	var t := "[찻지피티 슬롭 파괴]\n"
	t += "오늘 슬롭 %d개 박살냄\n" % slop_destroyed
	t += "위장 슬롭 적발 %d개 · 반사 %d회 · 장외 %d개 · 최대 연쇄 x%d\n" % [disguised_caught, reflects, ring_outs, best_combo]
	if human_destroyed > 0:
		t += "실수로 부순 사람 작품 %d개\n" % human_destroyed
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
