extends AppItem
## 압축기 (폴더 + 스크롤바). 놓아두면 멈춘 자리에서 열려 둘레 부품과 창을 빨아들인다.
## 빨려 온 창은 압축돼 박살 나고 부품이 된다

const RADIUS := 160.0
const TIME := 2.5

var open_t := -1.0


func use_type() -> int:
	return PLACE


func app_size() -> Vector2:
	return Vector2(20, 15)


func app_color() -> Color:
	return Game.ACCENT


func _on_deploy() -> void:
	open_t = TIME * power
	plant(false)
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -18), "압축 중...", Game.ACCENT)


func _app_process(delta: float) -> void:
	if open_t < 0.0:
		return
	open_t -= delta
	var c := global_position
	var rad := RADIUS * power
	for o in get_tree().get_nodes_in_group("part"):
		if not is_instance_valid(o) or o.held or o.is_queued_for_deletion():
			continue
		var d: Vector2 = c - o.global_position
		if d.length() < rad and d.length() > 12.0:
			o.sleeping = false
			o.linear_velocity = o.linear_velocity.lerp(d.normalized() * 300.0, 0.25)
	for p in get_tree().get_nodes_in_group("popup"):
		if not is_instance_valid(p) or p.held or p.crushed:
			continue
		var d: Vector2 = c - p.global_position
		if d.length() < 36.0:
			p.crush("압축됨", true, true)
		elif d.length() < rad:
			if p.floating:
				p._fall()
			p.sleeping = false
			p.linear_velocity = p.linear_velocity.lerp(d.normalized() * 260.0, 0.2)
	if open_t <= 0.0:
		used = true
		if Game.fx:
			Game.fx.burst(c, Game.ACCENT, 10, 120.0)
		Sfx.play("pop", -2.0, 0.8)
		queue_free()


func _draw_app() -> void:
	var ink := Color(0.05, 0.04, 0.09)
	if open_t < 0.0:
		draw_rect(Rect2(rect().position + shadow_off(2.0), size), Px.SHADOW)
	var body := Rect2(-10, -5, 20, 12)
	draw_rect(Rect2(-10, -7, 8, 2).grow(1.0), ink)
	draw_rect(body.grow(1.0), ink)
	draw_rect(Rect2(-10, -7, 8, 2), Game.ACCENT.darkened(0.2))
	draw_rect(body, Game.ACCENT)
	for i in 5:
		draw_rect(Rect2(-1 + (i % 2), -5 + i * 2, 2, 1), ink)
	draw_rect(Rect2(-2, 5, 4, 2), Game.LINE)
	if open_t >= 0.0:
		var rad := RADIUS * power
		for i in 3:
			var k := fmod(spin * 1.6 + i / 3.0, 1.0)
			draw_arc(Vector2.ZERO, rad * (1.0 - k), 0.0, TAU, 40, Color(Game.ACCENT, 0.35 * k), 1.0)
