class_name VolumeSlider
extends UiBody
## 오른쪽 위 음량 막대. 손잡이를 끌면 진짜 게임 소리 크기(마스터 볼륨)가 바뀐다.
## 광고창의 소리 공격은 음량에 비례해서 아프다. 0으로 내리면 안 아프다 (대신 아무 소리도 안 들린다).
## 광고창은 소리 공격 전에 음량을 멋대로 100%로 올린다. 테두리를 잡으면 막대째 떼어 던질 수도 있다.
## 막대 끝 빨간 칸은 100%를 넘는 부스트: 손잡이를 거기 붙잡고 있으면 화면이 떨리고 광고창 스피커가 자해한다.
## 놓으면 100%로 스르륵 돌아온다.

const SZ := Vector2(96, 18)
const TRACK_X0 := -14.0
const TRACK_W := 44.0              # 0~100% 칸
const BOOST_W := 14.0              # 100~150% 칸

var mode := ""
var forced := 0.0


func _ready() -> void:
	setup(SZ, Game.L_SOLID, 1.0, 0.2)
	return_after = 2.0
	boss_damage = 8
	boss_stagger = 10.0
	priority = 2
	z_index = 4
	color_main = Game.LINE
	dock_to(Vector2(Game.W - 6.0 - SZ.x * 0.5, 16.0))


func _on_track(lp: Vector2) -> bool:
	return absf(lp.y) <= 8.0 and lp.x >= TRACK_X0 - 6.0 and lp.x <= TRACK_X0 + TRACK_W + BOOST_W + 4.0


func _x_of(v: float) -> float:
	if v <= 1.0:
		return TRACK_X0 + TRACK_W * v
	return TRACK_X0 + TRACK_W + BOOST_W * (v - 1.0) / (Game.VOLUME_BOOST - 1.0)


func _v_of(x: float) -> float:
	if x <= TRACK_X0 + TRACK_W:
		return clampf((x - TRACK_X0) / TRACK_W, 0.0, 1.0)
	return 1.0 + clampf((x - TRACK_X0 - TRACK_W) / BOOST_W, 0.0, 1.0) * (Game.VOLUME_BOOST - 1.0)


func is_button_at(point: Vector2) -> bool:
	return _on_track(to_local(point))


func press(point: Vector2, button: int) -> int:
	if button != MOUSE_BUTTON_LEFT:
		return 0
	var lp := to_local(point)
	if _on_track(lp):
		mode = "knob"
		held = true
		_set_from(lp)
		Sfx.play("click", -6.0)
		return 2
	mode = "body"
	grab(point)
	Sfx.play("grab")
	return 2


func _set_from(lp: Vector2) -> void:
	Game.set_volume(_v_of(lp.x))


func hold_to(mouse: Vector2, delta: float) -> void:
	if mode == "knob":
		_set_from(to_local(mouse))
		idle = 0.0
		return
	super(mouse, delta)


func release(vel: Vector2) -> void:
	if mode == "knob":
		held = false
		mode = ""
		idle = 0.0
		return
	mode = ""
	super(vel)


## 광고창이 음량을 멋대로 올린다
func force_full() -> void:
	if mode == "knob":
		return   # 손잡이를 꽉 잡고 있으면 못 올린다
	forced = 0.6
	Game.set_volume(1.0)
	Sfx.play("click", 0.0, 1.3)


func _process(delta: float) -> void:
	forced = maxf(0.0, forced - delta)
	# 부스트 칸은 스프링: 손잡이를 놓으면 100%로 돌아온다
	if mode != "knob" and Game.volume > 1.0:
		Game.set_volume(move_toward(Game.volume, 1.0, delta * 0.8))
	if Game.boosted() and Game.fx and Game.state == Game.State.PLAYING:
		Game.fx.shake(1.0 + (Game.volume - 1.0) * 4.0)
	super(delta)


func _draw() -> void:
	var r := rect()
	var line := Game.RED if forced > 0.0 and int(forced * 10.0) % 2 == 0 else Game.LINE
	Px.frame(self, r, line, Game.BG, 2.0, shadow_off())
	var muted := Game.volume <= 0.001
	Px.text(self, Vector2(r.position.x + 4.0, -6.0), "음량", 10, Game.RED if muted else Game.TEXT, Game.font_small)
	var y := 0.0
	draw_rect(Rect2(TRACK_X0, y - 1.0, TRACK_W, 2), Color(1, 1, 1, 0.2))
	# 부스트 칸 (빨간 빗금)
	var bx := TRACK_X0 + TRACK_W
	for i in int(BOOST_W / 2.0):
		draw_rect(Rect2(bx + i * 2.0, y - (2.0 if i % 2 == 0 else 1.0), 1, 3), Color(Game.RED, 0.55))
	var kx := _x_of(Game.volume)
	draw_rect(Rect2(TRACK_X0, y - 1.0, minf(kx, bx) - TRACK_X0, 2), Game.ACCENT)
	if kx > bx:
		draw_rect(Rect2(bx, y - 1.0, kx - bx, 2), Game.RED)
	var knob := Rect2(kx - 2.0, y - 5.0, 5, 10)
	Px.notched(self, knob.grow(1.0), 1.0, Color(0, 0, 0, 0.8))
	Px.notched(self, knob, 1.0, Game.RED if Game.boosted() else (Game.LINE if mode != "knob" else Game.ACCENT))
	if muted:
		Px.text(self, Vector2(TRACK_X0 - 9.0, -6.0), "×", 10, Game.RED, Game.font_small)
