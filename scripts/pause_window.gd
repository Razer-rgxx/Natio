class_name PauseWindow
extends UiBody
## Esc를 누르면 화면 가운데에 뜨는 일시정지 창. 그런데 게임이 안 멈춘다. 대신 무거운 물리 벽이라
## 떨어져서 바닥에 서고, 알림 총알을 튕겨 내고, 머리 위로 들면 내려찍기도 한 번 막는다.
## "계속" = 창 닫기, "진짜 멈춤" = 진짜로 멈춘다. 총알 여섯 발(내려찍기는 한 방)이면 깨진다.
## 사라진 뒤 몇 초 동안은 다시 못 부른다.

const SZ := Vector2(116, 64)
const BTN_CONT := Rect2(-52, 8, 48, 18)
const BTN_REAL := Rect2(4, 8, 48, 18)

var hits_left := 6
var cracks: Array = []
var hover_btn := -1


func _ready() -> void:
	setup(SZ, Game.L_SOLID, 4.0, 0.05)
	hold_speed = 420.0
	priority = 1
	boss_damage = 20
	boss_stagger = 30.0
	color_main = Game.LINE
	z_index = 4


func is_button_at(point: Vector2) -> bool:
	var lp := to_local(point)
	return BTN_CONT.has_point(lp) or BTN_REAL.has_point(lp)


func press(point: Vector2, button: int) -> int:
	if button != MOUSE_BUTTON_LEFT:
		return 0
	var lp := to_local(point)
	if BTN_CONT.has_point(lp):
		Sfx.play("click")
		close()
		return 1
	if BTN_REAL.has_point(lp):
		Sfx.play("click")
		Game.real_pause(true)
		return 1
	grab(point)
	Sfx.play("grab", 0.0, 0.7)
	return 2


func block_hit(_dmg: int, at: Vector2, kind: String) -> void:
	hits_left -= 99 if kind == "slam" else 1
	Game.stats.blocks += 1
	var lp := to_local(at)
	var c := lp.clamp(-SZ * 0.5, SZ * 0.5)
	var a := randf() * TAU
	for k in 3:
		cracks.append([c, c + Vector2.from_angle(a + k * 2.1) * randf_range(8.0, 16.0)])
	if hits_left <= 0:
		_break()
	else:
		Sfx.play("crack")
		if Game.fx:
			Game.fx.burst(at, Game.LINE, 5, 80.0)


func close() -> void:
	if Game.fx:
		Game.fx.burst(global_position, Game.DIM, 10, 80.0)
	Sfx.play("close", -2.0)
	queue_free()


func _break() -> void:
	Sfx.play("glass")
	if Game.fx:
		Game.fx.burst(global_position, Game.LINE, 12, 200.0, 2.0)
		Game.fx.debris(global_position, Game.LINE, 16, 180.0)
		Game.fx.burst(global_position, Game.DIM, 12, 140.0, 3.0)
	queue_free()


func _after_boss_hit(_boss) -> void:
	_break()


func _exit_tree() -> void:
	if Game.main and Game.main.has_method("on_pause_gone"):
		Game.main.on_pause_gone(self)


func _draw() -> void:
	var r := rect()
	Px.frame(self, r, Game.LINE, Color(0.16, 0.15, 0.2, 0.97), 2.0, shadow_off(4.0))
	var tb := Rect2(r.position + Vector2(2, 2), Vector2(SZ.x - 4.0, 13))
	draw_rect(tb, Game.LINE)
	Px.text(self, tb.position + Vector2(4, 1), "일시정지", 10, Game.BG, Game.font_small)
	# 일시정지 아이콘
	draw_rect(Rect2(-7, -12, 4, 14), Game.DIM)
	draw_rect(Rect2(3, -12, 4, 14), Game.DIM)
	var hp := -1
	if Game.hand and is_instance_valid(Game.hand) and Game.hand.hover == self:
		var lp := to_local(Game.hand.mouse)
		hp = 0 if BTN_CONT.has_point(lp) else (1 if BTN_REAL.has_point(lp) else -1)
	for i in 2:
		var br: Rect2 = BTN_CONT if i == 0 else BTN_REAL
		var line := Game.ACCENT if hp == i else Game.LINE
		Px.frame(self, br, line, Game.BG, 1.0, Vector2.ZERO)
		Px.text_center(self, br.get_center(), "계속" if i == 0 else "진짜 멈춤", 10, line, Game.font_small)
	# 금
	for c in cracks:
		draw_line(c[0], c[1], Color(1, 1, 1, 0.75), 1.0)
