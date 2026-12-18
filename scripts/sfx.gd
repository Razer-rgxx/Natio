extends Node
## 효과음. 오토로드 이름은 "Sfx".
## 소리 파일은 assets/sfx/*.wav (tools/audio/make_sfx.py 로 다시 만들 수 있다).
## 전체 크기는 화면 오른쪽 위 음량 막대(= 마스터 버스)가 정한다.

const NAMES := [
	"grab", "catch", "throw", "hit", "boss_hit", "block", "chop", "snap", "rip", "split",
	"shot", "slam", "clang", "jingle", "error", "close", "pop", "drop", "glass", "crack",
	"hurt", "ouch", "jump", "land", "dash", "ready", "game_over", "crunch", "revive", "win",
	"alarm", "click", "blip", "tear", "fanfare", "popup", "lose", "thud", "swish", "slash",
]
## 같은 소리를 다시 낼 수 있는 최소 간격(ms)
const MIN_GAP := {
	"hit": 30, "pop": 30, "block": 40, "shot": 45, "blip": 60, "rip": 30, "split": 40,
	"land": 80, "crack": 40, "catch": 30, "snap": 40, "thud": 70, "swish": 60, "slash": 40,
}
const VOICES := 24

var streams := {}
var players: Array[AudioStreamPlayer] = []
var next_voice := 0
var last_play := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		var s = load("res://assets/sfx/%s.wav" % n)
		if s != null:
			streams[n] = s
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)


func play(n: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not streams.has(n):
		return
	var t := Time.get_ticks_msec()
	var gap: int = MIN_GAP.get(n, 0)
	if gap > 0 and t - int(last_play.get(n, -100000)) < gap:
		return
	last_play[n] = t
	var p := players[next_voice]
	next_voice = (next_voice + 1) % VOICES
	p.stream = streams[n]
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()
