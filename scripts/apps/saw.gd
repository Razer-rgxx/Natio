extends AppItem
## 스크롤 톱니 (스크롤바 + 로딩 링). 놓는 순간 돌기 시작해서 TIME 동안 통통 튀어 다닌다.
## 닿는 창은 갈려서 박살. 광고창에 닿으면 GRIND 동안 박혀서 TICK마다 DMG씩 간다

const TIME := 5.0
const GRIND := 1.4
const TICK := 0.1
const DMG := 4

var active_t := 0.0
var grind_t := 0.0
var tick := 0.0


func app_size() -> Vector2:
	return Vector2(16, 16)


func app_color() -> Color:
	return Game.LINE


func _on_released() -> void:
	if active_t <= 0.0:
		active_t = TIME * power
		physics_material_override.bounce = 0.85
		gravity_scale = 0.55
		Sfx.play("dash", -4.0, 1.6)


func hit_boss(_boss) -> void:
	pass   # 광고창은 _app_process에서 직접 본다 (던진 게 아니어도 갈린다)


func _on_touch(b: Node, _thrown: bool) -> void:
	if active_t > 0.0 and b is PopupAd and not b.crushed and not b.held:
		b.crush("갈림", true, true)
		Sfx.play("crunch", -2.0, 1.5)
		if Game.fx:
			Game.fx.burst(global_position, Game.ACCENT, 10, 160.0)


func _app_process(delta: float) -> void:
	if active_t <= 0.0:
		return
	if grind_t > 0.0:
		_grind(delta)
		return
	active_t -= delta
	angular_velocity = 30.0
	var b = Game.boss
	if is_instance_valid(b) and b.is_open() and not held:
		var br := Rect2(b.global_position - Boss.SIZE * 0.5, Boss.SIZE).grow(2.0)
		if br.has_point(global_position):
			stick(b)
			grind_t = GRIND * power
			tick = 0.0
			Sfx.play("snap", 0.0, 0.8)
	if active_t <= 0.0 and grind_t <= 0.0:
		used = true
		vanish()


func _grind(delta: float) -> void:
	if stuck_gone() or not stuck_to.is_open():
		_unstick()
		return
	global_position = stuck_to.global_position + stuck_off + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	rotation += delta * 40.0
	grind_t -= delta
	tick += delta
	if tick >= TICK:
		tick -= TICK
		stuck_to.take_hit(DMG, global_position, 2.0)
		if Game.fx:
			Game.fx.burst(global_position, Game.ACCENT, 3, 180.0)
	if grind_t <= 0.0:
		_unstick()


func _unstick() -> void:
	stuck_to = null
	grind_t = 0.0
	z_index = 7
	freeze = false
	collision_layer = Game.L_SMALL
	collision_mask = Game.UI_MASK
	linear_velocity = Vector2(randf_range(-160.0, 160.0), 120.0)
	thrown_at = -10.0


func _draw_app() -> void:
	var ink := Color(0.05, 0.04, 0.09)
	var on := active_t > 0.0 or grind_t > 0.0
	if stuck_to == null:
		draw_circle(shadow_off(2.0), 7.0, Px.SHADOW)
	# 톱니
	for i in 8:
		var a := i * TAU / 8.0
		var p := (Vector2.from_angle(a) * 7.0).round()
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), ink)
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), Game.LINE if not on else Game.ACCENT)
	draw_circle(Vector2.ZERO, 6.0, ink)
	draw_circle(Vector2.ZERO, 5.0, Color(0.55, 0.52, 0.62))
	# 가운데 스크롤바
	draw_rect(Rect2(-2, -4, 4, 8), Color(0.3, 0.27, 0.38))
	draw_rect(Rect2(-2, -2, 4, 3), Game.LINE)
	draw_rect(Rect2(-1, -1, 2, 1), ink)
