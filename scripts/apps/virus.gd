extends AppItem
## 무한 대기 바이러스 (체크박스 + 로딩 링). 던져서 맞힌 자리에 붙어 빙글빙글 돈다.
## 광고창: TIME 동안 TICK마다 DMG씩 깎는다.
## 창: CRUSH 뒤 응답 없음으로 박살 나고, 가까운 창으로 옮아간다 (최대 HOPS번)

const TICK := 0.4
const DMG := 4
const TIME := 6.0
const CRUSH := 1.5
const HOPS := 3
const HOP_RANGE := 180.0

var tick := 0.0
var stuck_t := 0.0
var hops := 0


func app_size() -> Vector2:
	return Vector2(16, 16)


func app_color() -> Color:
	return Game.BLUE


func _on_hit_boss(boss) -> void:
	_stick(boss)


func _on_hit_window(w: PopupAd) -> void:
	_stick(w)


func _stick(target: Node2D) -> void:
	stick(target)
	stuck_t = TIME * power
	tick = 0.0
	Sfx.play("snap", -2.0, 1.4)
	if Game.fx:
		Game.fx.burst(global_position, Game.BLUE, 6, 80.0)


func _app_process(delta: float) -> void:
	if stuck_to == null:
		return
	if stuck_gone():
		_done()
		return
	var tgt = stuck_to
	global_position = tgt.global_position + stuck_off
	stuck_t -= delta
	tick += delta
	if tgt is PopupAd:
		if tick >= CRUSH:
			var from: Vector2 = tgt.global_position
			tgt.crush("응답 없음")
			var nxt = _next_window(from, tgt)
			if nxt != null and hops < HOPS:
				_hop(nxt)
			else:
				_done()
		return
	if tick >= TICK:
		tick -= TICK
		if tgt.has_method("is_open") and tgt.is_open():
			tgt.take_hit(roundi(DMG * power), global_position, 1.0)
	if stuck_t <= 0.0:
		_done()


## 가장 가까운 다른 창
func _next_window(from: Vector2, not_this):
	var best = null
	var bd := HOP_RANGE
	for p in get_tree().get_nodes_in_group("popup"):
		if p == not_this or not is_instance_valid(p) or p.crushed or p.is_queued_for_deletion():
			continue
		var d: float = p.global_position.distance_to(from)
		if d < bd:
			bd = d
			best = p
	return best


## 옮아감: 번개 한 줄 긋고 다음 창 제목줄에 붙는다
func _hop(nxt: PopupAd) -> void:
	hops += 1
	var to := nxt.global_position + Vector2(randf_range(-nxt.size.x * 0.3, nxt.size.x * 0.3), -nxt.size.y * 0.5 + 6.0)
	if Game.fx:
		Game.fx.zap(global_position, to, Game.BLUE, 0.2)
		Game.fx.float_text(to + Vector2(0, -14), "전염", Game.BLUE)
	Sfx.play("snap", -2.0, 1.6)
	stuck_to = nxt
	stuck_off = to - nxt.global_position
	global_position = to
	tick = 0.0


func _done() -> void:
	stuck_to = null
	used = true
	vanish()


func _draw_app() -> void:
	var ink := Color(0.05, 0.04, 0.09)
	if stuck_to == null:
		draw_rect(Rect2(rect().position + shadow_off(2.0), size), Px.SHADOW)
	# 체크박스 둘레를 로딩 링이 돈다. 붙으면 링이 커지고 빨리 돈다
	var big := stuck_to != null
	var rad := 11.0 if big else 7.0
	var spd := 14.0 if big else 8.0
	var head := int(spin * spd) % 10
	for i in 10:
		var p := (Vector2.from_angle(i * TAU / 10.0) * rad).round() - Vector2(1, 1)
		var age := (head - i + 10) % 10
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(4, 4)), Color(ink, 0.8))
		draw_rect(Rect2(p, Vector2(2, 2)), Game.TEXT if age == 0 else Game.BLUE.lerp(Color(Game.BLUE, 0.2), age / 9.0))
	var box := Rect2(-4, -4, 9, 9)
	draw_rect(box.grow(1.0), ink)
	draw_rect(box, Game.LINE)
	draw_rect(box.grow(-1.0), Color(0.12, 0.09, 0.18))
	for p in [Vector2(-2, 0), Vector2(-1, 1), Vector2(0, 2), Vector2(1, 1), Vector2(2, 0), Vector2(3, -1)]:
		draw_rect(Rect2(p, Vector2(1, 2)), Game.GREEN)
	if big:
		draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
		var dots := ".".repeat(1 + int(spin * 3.0) % 3)
		Px.text_outline(self, Vector2(-22, -26), "응답 대기 중" + dots, 10, Game.BLUE, Game.font_small, Vector2(1, 1))
		draw_set_transform(Vector2.ZERO)
