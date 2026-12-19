extends AppItem
## 복사 붙여넣기 (마우스 커서 + 폴더). 더블클릭: TIME 안에 다음에 던지는 것이 COPIES개 더 복사돼 같이 날아간다 (hand.gd)

const TIME := 10.0
const COPIES := 2


func use_type() -> int:
	return RUN


func app_color() -> Color:
	return Game.ACCENT


func _on_run() -> void:
	Game.copy_t = TIME
	Game.copy_n = COPIES + (1 if power > 1.0 else 0)
	Sfx.play("snap", -2.0, 1.2)
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -20), "Ctrl+C", Game.ACCENT, true)


func _draw_app() -> void:
	var r := Rect2(-7, -7, 15, 15)
	icon_base(r, Color(0.3, 0.27, 0.38))
	var ink := Color(0.05, 0.04, 0.09)
	for o in [Vector2(-4, -5), Vector2(-1, -2)]:
		var d := Rect2(o, Vector2(7, 8))
		draw_rect(d.grow(1.0), ink)
		draw_rect(d, Game.TEXT if o.x > -2 else Game.DIM)
		draw_rect(Rect2(d.position + Vector2(1, 2), Vector2(4, 1)), Color(ink, 0.5))
		draw_rect(Rect2(d.position + Vector2(1, 4), Vector2(5, 1)), Color(ink, 0.5))
