extends AppItem
## 전체 선택 (마우스 커서 + 체크박스). 더블클릭: 화면의 창이 전부 파랗게 선택됐다가 차례로 광고창에 날아가 꽂힌다

const GAP := 0.07


func use_type() -> int:
	return RUN


func app_color() -> Color:
	return Game.BLUE


func _on_run() -> void:
	var list := get_tree().get_nodes_in_group("popup").filter(func(p): return is_instance_valid(p) and not p.crushed and not p.held)
	Sfx.play("snap", -2.0, 0.9)
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -20), "Ctrl+A", Game.BLUE, true)
	if list.is_empty():
		if Game.fx:
			Game.fx.float_text(global_position + Vector2(0, -36), "선택할 창 없음", Game.DIM)
		return
	list.sort_custom(func(a, b): return a.global_position.x < b.global_position.x)
	for i in list.size():
		list[i].select_and_fling(0.35 + i * GAP / power)


func _draw_app() -> void:
	var r := Rect2(-7, -7, 15, 15)
	icon_base(r, Color(0.16, 0.2, 0.36))
	Px.dashed(self, Rect2(-5, -5, 10, 9), Game.BLUE, 2.0)
	Part.draw_art(self, "cursor", Vector2(3, 3))
