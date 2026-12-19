extends AppItem
## 방화벽 (백신 방패 + 광고 띠). 놓아두면 그 자리 바닥에서 불길이 솟아 TIME 동안 벽이 된다.
## 날아오는 총알은 광고창 쪽으로 튕겨 내고, 떨어지는 빨간 숫자는 태워 없애고, 닿는 창은 불탄다

const TIME := 7.0
const WALL := Vector2(16, 74)

var on_t := 0.0


func use_type() -> int:
	return PLACE


func app_size() -> Vector2:
	return Vector2(16, 14)


func app_color() -> Color:
	return Part.TEAL


func _on_deploy() -> void:
	plant()
	on_t = TIME * power
	global_position = Vector2(clampf(global_position.x, 10.0, Game.W - 10.0), Game.floor_y - WALL.y * 0.5)
	z_index = 8
	Sfx.play("slam", -4.0, 1.6)
	if Game.fx:
		Game.fx.burst(Vector2(global_position.x, Game.floor_y), Game.RED, 14, 200.0, 3.0)
		Game.fx.float_text(global_position + Vector2(0, -WALL.y * 0.5 - 8.0), "방화벽", Game.RED)


func wall_rect() -> Rect2:
	return Rect2(Vector2(global_position.x - WALL.x * 0.5, Game.floor_y - WALL.y), WALL)


func _app_process(delta: float) -> void:
	if on_t <= 0.0:
		return
	on_t -= delta
	global_position.y = Game.floor_y - WALL.y * 0.5
	var wr := wall_rect()
	for b in get_tree().get_nodes_in_group("bullet"):
		if is_instance_valid(b) and not b.reflected and wr.grow(4.0).has_point(b.global_position):
			b.bounce_to_boss()
			if Game.fx:
				Game.fx.float_text(b.global_position + Vector2(0, -10), "차단", Game.ACCENT)
	for n in get_tree().get_nodes_in_group("pending"):
		if is_instance_valid(n) and not n.held and wr.grow(2.0).has_point(n.global_position):
			if Game.fx:
				Game.fx.float_text(n.global_position, "불탐", Game.RED)
				Game.fx.burst(n.global_position, Game.RED, 8, 90.0)
			Sfx.play("pop", -6.0, 0.8)
			n.queue_free()
	for p in get_tree().get_nodes_in_group("popup"):
		if not is_instance_valid(p) or p.crushed or p.held:
			continue
		var pr := Rect2(p.global_position - p.size * 0.5, p.size)
		if pr.intersects(wr):
			p.crush("불탐", true, true)
	if on_t <= 0.0:
		used = true
		if Game.fx:
			Game.fx.burst(global_position, Game.LINE, 10, 80.0)
		queue_free()


func _draw_app() -> void:
	if not deployed:
		draw_rect(Rect2(rect().position + shadow_off(2.0), size), Px.SHADOW)
		Part.draw_art(self, "strip", Vector2(0, 4), true)
		Part.draw_art(self, "shield", Vector2(0, -3))
		return
	# 불길: 2칸 너비 기둥마다 높이가 출렁인다. 바깥 빨강, 안 노랑, 가운데 흰색
	var h := WALL.y
	var k := minf(1.0, (TIME * power - on_t) * 6.0) * minf(1.0, on_t * 2.0)
	for i in 8:
		var x := -WALL.x * 0.5 + i * 2.0
		var wob := sin(spin * 11.0 + i * 1.7) * 6.0 + sin(spin * 23.0 + i * 3.1) * 3.0
		var ch := (h * (0.75 + 0.25 * sin(i * 0.9 + 0.5)) + wob) * k
		var bottom := h * 0.5
		draw_rect(Rect2(x, bottom - ch, 2, ch), Color(Game.RED, 0.85))
		draw_rect(Rect2(x, bottom - ch * 0.7, 2, ch * 0.7), Game.ACCENT)
		if i >= 2 and i <= 5:
			draw_rect(Rect2(x, bottom - ch * 0.35, 2, ch * 0.35), Game.TEXT)
	# 바닥에 박힌 방패
	Part.draw_art(self, "shield", Vector2(0, h * 0.5 - 8.0))
