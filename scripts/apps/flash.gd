extends AppItem
## 플래시 (카메라 + 배터리). 더블클릭: 번쩍! 광고창이 바로 (응답 없음)이 되고 (X가 멈춘다), 날아오던 총알은 다 터진다

const DMG := 10


func use_type() -> int:
	return RUN


func app_color() -> Color:
	return Game.TEXT


func _on_run() -> void:
	Sfx.play("click", 2.0, 0.6)
	Sfx.play("error", -4.0, 1.6)
	if Game.fx:
		Game.fx.flash(Color(1, 1, 1), 0.45)
		Game.fx.float_text(global_position + Vector2(0, -20), "찰칵!", Game.TEXT, true)
	for b in get_tree().get_nodes_in_group("bullet"):
		if is_instance_valid(b) and not b.reflected:
			b.pop()
	var boss = Game.boss
	if is_instance_valid(boss) and boss.is_open():
		boss.take_hit(roundi(DMG * power), boss.global_position, 0.0)
		boss.force_stun()


func _draw_app() -> void:
	var r := Rect2(-8, -6, 17, 13)
	icon_base(r, Color(0.32, 0.29, 0.42))
	Part.draw_art(self, "camera", Vector2(0, 1))
	if int(spin * 4.0) % 2 == 0:
		draw_rect(Rect2(5, -9, 1, 3), Game.TEXT)
		draw_rect(Rect2(4, -8, 3, 1), Game.TEXT)
