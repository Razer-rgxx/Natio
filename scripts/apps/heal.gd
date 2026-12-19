extends AppItem
## 백신 치료 (백신 방패 + 체크박스). 더블클릭: 체력 HEAL, 날아오던 총알 다 터뜨림, 떨어지던 빨간 숫자는 전부 내 것(노랑)이 된다

const HEAL := 25


func use_type() -> int:
	return RUN


func app_color() -> Color:
	return Part.TEAL


func _on_run() -> void:
	var n := roundi(HEAL * power)
	Game.heal(n)
	Sfx.play("revive", -4.0, 1.3)
	var p = Game.player
	if Game.fx:
		Game.fx.flash(Game.GREEN, 0.18)
		if is_instance_valid(p):
			Game.fx.float_text(p.global_position + Vector2(0, -34), "+%d" % n, Game.GREEN, true)
			Game.fx.ring(p.global_position, 60.0, Game.GREEN)
	for b in get_tree().get_nodes_in_group("bullet"):
		if is_instance_valid(b) and not b.reflected:
			b.pop()
	for d in get_tree().get_nodes_in_group("pending"):
		if is_instance_valid(d):
			d.claim()
			if Game.fx:
				Game.fx.float_text(d.global_position + Vector2(0, -10), "치료", Part.TEAL)


func _draw_app() -> void:
	var r := Rect2(-7, -7, 15, 15)
	icon_base(r, Part.TEAL)
	draw_rect(Rect2(-1, -4, 3, 9), Game.TEXT)
	draw_rect(Rect2(-4, -1, 9, 3), Game.TEXT)
