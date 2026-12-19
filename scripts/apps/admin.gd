extends AppItem
## 관리자 권한 (레지스트리 키 + X). 더블클릭: TIME 동안 광고창 X가 못 도망가고, 창마다 X가 다 진짜가 된다

const TIME := 8.0


func use_type() -> int:
	return RUN


func app_color() -> Color:
	return Game.ACCENT


func _on_run() -> void:
	Game.admin_t = TIME * power
	for p in get_tree().get_nodes_in_group("popup"):
		if is_instance_valid(p):
			p.fake_x = false
	Sfx.play("fanfare", -4.0, 1.5)
	if Game.fx:
		Game.fx.flash(Game.ACCENT, 0.15)
		Game.fx.float_text(global_position + Vector2(0, -20), "관리자 권한", Game.ACCENT, true)
	var b = Game.boss
	if is_instance_valid(b) and Game.fx:
		Game.fx.ring(b.global_position, 110.0, Game.ACCENT)


func _draw_app() -> void:
	var r := Rect2(-9, -7, 19, 15)
	icon_base(r, Color(0.3, 0.25, 0.12))
	Part.draw_art(self, "key", Vector2(1, 0), false, spin)
