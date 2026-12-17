extends Node
## 전역 상태와 밸런스 값. 오토로드 이름은 "Game".
## 규칙을 바꾸고 싶으면 아래 상수부터 건드리면 된다.

signal popup(text: String, color: Color)
signal boss_said(text: String)
signal state_changed(new_state: int)
signal player_hurt

enum State { TITLE, PLAYING, PAUSED, RESULT }

## 슬롭 분류
## OBVIOUS   = 누가 봐도 AI (손가락 6개 손, 뭉개진 포스터, 장황한 말풍선, 낚시 썸네일)
## DISGUISED = AI 티 안 나는 위장 슬롭 (사람 글/사진처럼 생긴 카드인데 AI 문체)
## HUMAN     = 사람이 만든 진짜 (부수면 감점)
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
const BOSS_MAX_HP := 100.0
const REGENERATE_DAMAGE := 30.0

const SCORE_OBVIOUS := 100
const SCORE_DISGUISED := 300
const SCORE_BULLET := 10
const GAUGE_OBVIOUS := 8.0
const GAUGE_DISGUISED := 15.0
const GAUGE_BULLET := 1.5

var state: int = State.TITLE
var state_time := 0.0  # 현재 상태가 된 뒤 흐른 게임 시간(초)

var hearts := MAX_HEARTS
var mana := MAX_MANA
var gauge := 0.0
var score := 0
var slop_destroyed := 0
var disguised_caught := 0
var human_destroyed := 0
var reflects := 0
var victory := false
var play_time := 0.0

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
	mana = MAX_MANA
	gauge = 0.0
	score = 0
	slop_destroyed = 0
	disguised_caught = 0
	human_destroyed = 0
	reflects = 0
	victory = false
	play_time = 0.0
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
	elif s == State.PAUSED:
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


func _process(delta: float) -> void:
	state_time += delta
	if state != State.PLAYING:
		return
	play_time += delta
	# 브라우저에서는 Esc를 누르면 마우스 잠금이 풀린다. 그러면 일시정지로 바꾼다.
	# (화면 없는 헤드리스 실행에는 마우스가 없으니 건너뜀)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and state_time > 0.5 \
			and DisplayServer.get_name() != "headless":
		set_state(State.PAUSED)


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		if state == State.TITLE or state == State.PAUSED:
			set_state(State.PLAYING)
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		if state == State.PLAYING:
			set_state(State.PAUSED)
		elif state == State.PAUSED:
			set_state(State.PLAYING)


# --- 점수/피해 ---

func add_gauge(amount: float) -> void:
	gauge = minf(GAUGE_MAX, gauge + amount)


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
	if cat == Cat.OBVIOUS:
		slop_destroyed += 1
		score += SCORE_OBVIOUS
		add_gauge(GAUGE_OBVIOUS)
		return SCORE_OBVIOUS
	if cat == Cat.DISGUISED:
		slop_destroyed += 1
		disguised_caught += 1
		score += SCORE_DISGUISED
		add_gauge(GAUGE_DISGUISED)
		popup.emit("위장 슬롭 적발!", Color(1.0, 0.8, 0.2))
		return SCORE_DISGUISED
	if cat == Cat.BULLET:
		slop_destroyed += 1
		score += SCORE_BULLET
		add_gauge(GAUGE_BULLET)
		return SCORE_BULLET
	if cat == Cat.HUMAN:
		human_destroyed += 1
		if HUMAN_PENALTY:
			damage_player("사람이 만든 진짜였어요! 하트 -1")
	return 0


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
	t += "위장 슬롭 적발 %d개 · 반사 %d회\n" % [disguised_caught, reflects]
	if human_destroyed > 0:
		t += "실수로 부순 사람 작품 %d개\n" % human_destroyed
	if victory:
		t += "결과: 찻지피티 격파 (%s)\n" % play_time_text()
	else:
		t += "결과: 슬롭에 파묻힘 (%s 버팀)\n" % play_time_text()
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
	_bind_key("reveal", KEY_Q)
	_bind_key("ultimate", KEY_R)
	_bind_key("pause", KEY_ESCAPE)
	_bind_key("pause", KEY_P)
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
