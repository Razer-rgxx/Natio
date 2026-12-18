extends Node
## 효과음. 오토로드 이름은 "Sfx".
## 소리 파일은 assets/sfx/*.wav (tools/audio/make_sfx.py 로 다시 만들 수 있다).
##
## 슬롭이 한 번에 수십 개 터져도 귀가 아프지 않게, 같은 소리는 너무 촘촘히 겹치지 않게 막는다.

const NAMES := [
	"shred_1", "shred_2", "shred_3", "boom", "zap", "whoosh", "grab", "thud", "boss_hit",
	"rescue", "wrong", "pour_loop", "ping", "blip", "power_down", "alarm", "regen", "pop", "hurt", "click",
]
## 같은 소리를 다시 낼 수 있는 최소 간격(ms)
const MIN_GAP := {"shred": 28, "thud": 60, "pop": 40, "zap": 30, "blip": 25, "boss_hit": 50}
const VOICES := 28

var streams := {}
var players: Array[AudioStreamPlayer] = []
var next_voice := 0
var last_play := {}
var pour: AudioStreamPlayer
var pour_target := -60.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for name in NAMES:
		var s = load("res://assets/sfx/%s.wav" % name)
		if s != null:
			streams[name] = s
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	pour = AudioStreamPlayer.new()
	add_child(pour)
	var loop: AudioStreamWAV = streams.get("pour_loop")
	if loop != null:
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = 0
		loop.loop_end = int(loop.get_length() * loop.mix_rate)
		pour.stream = loop
		pour.volume_db = -60.0


func _process(delta: float) -> void:
	if pour.stream == null:
		return
	pour.volume_db = move_toward(pour.volume_db, pour_target, delta * 40.0)
	if pour_target > -50.0 and not pour.playing:
		pour.play()
	elif pour_target <= -50.0 and pour.volume_db <= -50.0 and pour.playing:
		pour.stop()


## name: 소리 이름 ("shred"는 세 가지 중 하나를 고른다)
## pos: 소리 난 곳 (주면 멀수록 작게)
func play(name: String, volume_db := 0.0, pitch := 1.0, pos = null) -> void:
	var key := name
	if name == "shred":
		key = "shred_%d" % (randi() % 3 + 1)
	if not streams.has(key):
		return
	var now := Time.get_ticks_msec()
	var gap: int = MIN_GAP.get(name, 0)
	if gap > 0 and now - int(last_play.get(name, -100000)) < gap:
		return
	last_play[name] = now
	var vol := volume_db
	if pos is Vector3 and Game.player != null and is_instance_valid(Game.player):
		var d: float = (pos as Vector3).distance_to(Game.player.global_position)
		vol -= clampf((d - 4.0) * 0.45, 0.0, 16.0)
	var p := players[next_voice]
	next_voice = (next_voice + 1) % VOICES
	p.stream = streams[key]
	p.volume_db = vol
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()


## 슬롭이 쏟아지는 소리 (찻지피티가 붓는 동안 켠다)
func set_pour(on: bool) -> void:
	pour_target = -14.0 if on else -60.0
