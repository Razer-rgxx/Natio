extends AppItem
## 작업 끝내기 (강제 종료 + X). 광고창에 맞히면 아주 크게. 창에 맞히면 화면에 뜬 창을 가까운 것부터 하나씩 전부 끝낸다

const DMG := 150
const CHAIN_GAP := 0.08


func app_size() -> Vector2:
	return Vector2(58, 13)


func app_color() -> Color:
	return Game.RED


func _on_hit_boss(boss) -> void:
	used = true
	disarm()
	boss.take_hit(roundi(DMG * power), global_position, 60.0)
	Sfx.play("slam", -2.0, 1.4)
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -30), "광고.exe 작업 끝냄", Game.RED, true)
		Game.fx.burst(global_position, Game.RED, 14, 200.0)
		Game.fx.shake(6.0)
		Game.fx.flash(Game.RED, 0.15)
	Game.hitstop(0.08, 0.05)
	queue_free()


func _on_hit_window(_w: PopupAd) -> void:
	used = true
	disarm()
	Sfx.play("close", 0.0, 0.8)
	var c := global_position
	if Game.fx:
		Game.fx.float_text(c + Vector2(0, -20), "작업 끝내기", Game.RED, true)
		Game.fx.shake(4.0)
	var list := get_tree().get_nodes_in_group("popup").filter(func(p): return is_instance_valid(p) and not p.crushed)
	list.sort_custom(func(a, b): return a.global_position.distance_to(c) < b.global_position.distance_to(c))
	for i in list.size():
		var p = list[i]
		if Game.fx:
			Game.fx.zap(c, p.global_position, Game.RED, 0.1 + i * CHAIN_GAP)
		get_tree().create_timer(i * CHAIN_GAP, false).timeout.connect(p.crush.bind("작업 끝냄", true, true))
	queue_free()


func _draw_app() -> void:
	var s := size
	var r := rect()
	icon_base(r, Game.RED)
	draw_rect(Rect2(r.position + Vector2(1, s.y - 2), Vector2(s.x - 2, 1)), Color(0, 0, 0, 0.3))
	Px.text_center(self, Vector2(0, -1), "작업 끝내기", 10, Game.TEXT, Game.font_small)
