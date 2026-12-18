extends Node
## 웹캠 손동작 입력. 오토로드 이름은 "Hand".
##
## tools/hand_tracker/hand_tracker.py 가 MediaPipe로 손을 읽어서 UDP(127.0.0.1:4242)로 보내 준다.
## 패킷(JSON 한 줄): {"hand": 1, "g": "Closed_Fist", "s": 0.93, "x": 0.52, "y": 0.40}
##   hand = 손이 보이면 1, g = 손동작 이름(MediaPipe 그대로), s = 확신도, x/y = 손바닥 위치(0~1, 거울처럼 이미 반전됨)
##
## 게임 안에서 H 키를 누르면 트래커를 켜 준다 (에디터에서 실행할 때. 처음엔 설치 때문에 1~2분 걸림).

signal gesture_changed(prev: String, now: String)

const PORT := 4242
const LOST_TIMEOUT := 0.6     # 이 시간 동안 패킷이 없으면 끊긴 것으로 본다
const STABLE_PACKETS := 3     # 같은 손동작이 연달아 이만큼 와야 바뀐 걸로 인정 (깜빡임 방지)
const MARGIN := 0.15          # 카메라 화면 가장자리는 손이 잘 안 닿아서 안쪽만 화면 전체로 늘려 쓴다

## 화면에 보여 줄 한글 이름
const NAMES := {
	"None": "손",
	"Closed_Fist": "주먹",
	"Open_Palm": "손바닥",
	"Pointing_Up": "검지",
	"Victory": "브이",
	"Thumb_Up": "엄지 위",
	"Thumb_Down": "엄지 아래",
	"ILoveYou": "락앤롤",
}

var udp := PacketPeerUDP.new()
var listening := false
## 웹판(브라우저)에는 UDP도 트래커 실행도 없어서 손 인식을 끈다. 마우스로만 한다.
var web := OS.has_feature("web")
var packets := 0
var hand_seen := false
var gesture := "None"
var confidence := 0.0
var raw_pos := Vector2(0.5, 0.5)
var pos := Vector2(0.5, 0.5)  # 부드럽게 따라가는 위치 (카메라 기준 0~1)
var tracker_pid := -1

var _clock := 0.0
var _last_packet := -100.0
var _launch_time := -100.0
var _cand := ""
var _cand_count := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if web:
		return
	var err := udp.bind(PORT, "127.0.0.1")
	listening = err == OK
	if not listening:
		push_warning("손 인식: UDP 포트 %d 를 열지 못했습니다 (오류 %d)" % [PORT, err])


func _exit_tree() -> void:
	udp.close()


func _process(delta: float) -> void:
	_clock += delta
	while listening and udp.get_available_packet_count() > 0:
		var text := udp.get_packet().get_string_from_utf8()
		var data = JSON.parse_string(text)
		if data is Dictionary:
			feed(data)
	if hand_seen and not online():
		hand_seen = false
		_set_gesture("None")
	pos = pos.lerp(raw_pos, minf(1.0, delta * 18.0))
	if Input.is_action_just_pressed("hand_tracker"):
		launch_tracker()


## 패킷 하나 처리 (테스트에서 직접 불러도 된다)
func feed(data: Dictionary) -> void:
	_last_packet = _clock
	packets += 1
	if int(data.get("hand", 0)) != 1:
		hand_seen = false
		_candidate("None")
		return
	if not hand_seen:
		pos = Vector2(float(data.get("x", 0.5)), float(data.get("y", 0.5)))
	hand_seen = true
	raw_pos = Vector2(clampf(float(data.get("x", 0.5)), 0.0, 1.0), clampf(float(data.get("y", 0.5)), 0.0, 1.0))
	confidence = float(data.get("s", 0.0))
	var g := str(data.get("g", "None"))
	if not NAMES.has(g):
		g = "None"
	_candidate(g)


## 트래커가 켜져 있어서 패킷이 오고 있는지
func online() -> bool:
	return _clock - _last_packet < LOST_TIMEOUT


## 손이 카메라에 보이는 중인지 (조준을 손으로 할지 정할 때 쓴다)
func is_active() -> bool:
	return online() and hand_seen


func gesture_name(g := "") -> String:
	if g == "":
		g = gesture
	return NAMES.get(g, g)


## 화면 기준 위치 0~1 (가장자리 여백을 잘라 내고 늘린 값)
func screen_uv() -> Vector2:
	var span := 1.0 - MARGIN * 2.0
	return Vector2(clampf((pos.x - MARGIN) / span, 0.0, 1.0), clampf((pos.y - MARGIN) / span, 0.0, 1.0))


func screen_pos(size: Vector2) -> Vector2:
	return screen_uv() * size


func _candidate(g: String) -> void:
	if g == _cand:
		_cand_count += 1
	else:
		_cand = g
		_cand_count = 1
	if _cand_count >= STABLE_PACKETS and g != gesture:
		_set_gesture(g)


func _set_gesture(g: String) -> void:
	if g == gesture:
		return
	var prev := gesture
	gesture = g
	gesture_changed.emit(prev, g)
	if g == "Thumb_Up":
		Game.on_thumb_up()


# --- 트래커 실행 (H 키) ---

func launch_tracker() -> void:
	if web:
		Game.popup.emit("웹판은 마우스로 해요. 손동작은 PC판(Godot)에서 돼요", Color(0.8, 0.85, 1.0))
		return
	if online():
		Game.popup.emit("손 인식은 이미 켜져 있어요", Color(0.6, 1.0, 0.8))
		return
	if _clock - _launch_time < 20.0:
		Game.popup.emit("손 인식 켜는 중... 처음엔 설치 때문에 1~2분 걸려요", Color(0.8, 0.85, 1.0))
		return
	var dir := ProjectSettings.globalize_path("res://tools/hand_tracker")
	var windows := OS.has_feature("windows")
	var script_path := dir.path_join("start_hand_tracker.bat" if windows else "start_hand_tracker.sh")
	if dir == "" or not FileAccess.file_exists(script_path):
		Game.popup.emit("tools/hand_tracker 폴더의 start_hand_tracker 를 직접 실행해 주세요", Color(1.0, 0.8, 0.5))
		return
	if windows:
		tracker_pid = OS.create_process("cmd.exe", ["/c", script_path.replace("/", "\\")], true)
	else:
		tracker_pid = OS.create_process("bash", [script_path])
	_launch_time = _clock
	if tracker_pid > 0:
		Game.popup.emit("손 인식 켜는 중... 카메라 창이 뜨면 손을 보여주세요", Color(0.8, 0.85, 1.0))
	else:
		Game.popup.emit("손 인식 프로그램을 못 켰어요. start_hand_tracker 를 직접 실행해 주세요", Color(1.0, 0.6, 0.5))
