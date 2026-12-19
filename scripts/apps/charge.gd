extends AppItem
## 과충전 (배터리 + 충전기). 더블클릭: TIME 동안 빨라지고 높이 뛰고, 대시 쿨타임이 없다 (player.gd)

const TIME := 8.0


func use_type() -> int:
	return RUN


func app_color() -> Color:
	return Game.GREEN


func _on_run() -> void:
	Game.charge_t = TIME * power
	var p = Game.player
	if is_instance_valid(p):
		p.dash_ready = true
	Sfx.play("ready", 0.0, 1.6)
	if Game.fx:
		Game.fx.flash(Game.ACCENT, 0.12)
		if is_instance_valid(p):
			Game.fx.float_text(p.global_position + Vector2(0, -34), "과충전", Game.ACCENT, true)
			for i in 4:
				Game.fx.zap(p.global_position, p.global_position + Vector2.from_angle(randf() * TAU) * 30.0, Game.ACCENT)


func _draw_app() -> void:
	var r := Rect2(-7, -7, 15, 15)
	icon_base(r, Color(0.2, 0.3, 0.22))
	# 번개
	for p in [Vector2(1, -5), Vector2(0, -4), Vector2(-1, -3), Vector2(-2, -2), Vector2(-2, -1), Vector2(-1, -1), Vector2(0, -1),
			Vector2(1, -1), Vector2(0, 0), Vector2(-1, 1), Vector2(-2, 2), Vector2(-3, 3)]:
		draw_rect(Rect2(p + Vector2(1, 0), Vector2(2, 1)), Game.ACCENT)
