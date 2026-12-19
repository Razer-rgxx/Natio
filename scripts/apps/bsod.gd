extends AppItem
## 블루스크린 (모래시계 + 경고 아이콘). 더블클릭: 화면이 파랗게 멈췄다가 (events.gd) 다시 켜지면서
## 광고창에 크게 들어가고 (응답 없음), 광고 팝업은 전부 뻗고, 총알은 다 사라진다

const DMG := 60
const BLUE := Color(0.12, 0.33, 0.82)


func use_type() -> int:
	return RUN


func app_color() -> Color:
	return BLUE


func _on_run() -> void:
	if Game.events:
		Game.events.bsod(power)


func _draw_app() -> void:
	var r := Rect2(-8, -7, 17, 15)
	icon_base(r, BLUE)
	Px.text_center(self, Vector2(0, -1), ":(", 10, Game.TEXT, Game.font_small)
