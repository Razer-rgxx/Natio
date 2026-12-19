class_name StartWindow
extends UiBody
## 시작 화면의 작은 창. 버튼을 누르면 시작하고, 버튼 말고 다른 데를 잡으면 창이 통째로 잡힌다.
## (시작 화면에서 이미 "화면에 있는 건 다 잡힌다"를 손으로 알게 된다)

const SZ := Vector2(132, 64)
const BTN := Rect2(-38, -8, 76, 20)

var bob := 0.0
var floating := true


func _ready() -> void:
	setup(SZ, Game.L_SOLID, 2.0, 0.2)
	gravity_scale = 0.0
	linear_damp = 3.0
	angular_damp = 4.0
	priority = 1
	z_index = 6
	bob = randf() * TAU


func _physics_process(delta: float) -> void:
	super(delta)
	if floating:
		if held or linear_velocity.length() > 60.0:
			floating = false
			gravity_scale = 0.8
			linear_damp = 0.1
			angular_damp = 1.0
		else:
			bob += delta
			linear_velocity.y += sin(bob * 2.0) * 3.0 * delta * 10.0
			angular_velocity = -rotation * 3.0


func is_button_at(point: Vector2) -> bool:
	return BTN.grow(2.0).has_point(to_local(point))


func press(point: Vector2, button: int) -> int:
	if button == MOUSE_BUTTON_LEFT and BTN.grow(2.0).has_point(to_local(point)):
		Sfx.play("click")
		Game.start_run.call_deferred()
		return 1
	var r := super(point, button)
	if r == 2:
		Sfx.play("grab")
	return r


func _draw() -> void:
	var r := rect()
	Px.frame(self, r, Game.LINE, Color(0.11, 0.08, 0.17, 0.97), 2.0, shadow_off(4.0))
	var tb := Rect2(r.position + Vector2(2, 2), Vector2(SZ.x - 4.0, 12))
	draw_rect(tb, Game.LINE)
	Px.text(self, tb.position + Vector2(4, 1), "새 창", 10, Game.BG, Game.font_small)
	var hot := BTN.has_point(to_local(get_global_mouse_position() if Game.hand == null or Game.hand.test_mouse == null else Game.hand.test_mouse))
	Px.notched(self, BTN, 1.0, Game.ACCENT if not hot else Game.TEXT)
	Px.text_center(self, BTN.get_center(), "시작 ▶", 12, Game.BG, Game.font_bold)
	var info := PackedStringArray()
	if Game.best_time > 0.0:
		info.append("최고 " + Game.time_text(Game.best_time))
	if not Game.dex.is_empty():
		info.append("앱 도감 %d/%d" % [Game.dex.size(), Recipes.LIST.size()])
	if not info.is_empty():
		Px.text_center(self, Vector2(0, 20), " · ".join(info), 10, Game.DIM, Game.font_small)
