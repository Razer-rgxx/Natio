extends AppItem
## 실행 취소 (모래시계 + 마우스 커서). 더블클릭: 체력이 5초 전으로 돌아가고 (적어도 MIN만큼은 찬다),
## 떨어지던 빨간 숫자는 없던 일이 된다

const MIN := 5


func use_type() -> int:
	return RUN


func app_color() -> Color:
	return Game.LINE


func _on_run() -> void:
	var back := Game.hp_back()
	var gain := maxi(back - Game.hp, MIN)
	gain = roundi(gain * power)
	Game.heal(gain)
	Sfx.play("ready", -2.0, 0.6)
	var p = Game.player
	for d in get_tree().get_nodes_in_group("pending"):
		if is_instance_valid(d):
			if Game.fx:
				Game.fx.burst(d.global_position, Game.LINE, 5, 60.0)
			d.queue_free()
	if Game.events:
		Game.events.rewind()
	if Game.fx and is_instance_valid(p):
		Game.fx.float_text(p.global_position + Vector2(0, -34), "되돌림 +%d" % gain, Game.TEXT, true)


func _draw_app() -> void:
	var r := Rect2(-7, -7, 15, 15)
	icon_base(r, Game.LINE)
	var ink := Color(0.05, 0.04, 0.09)
	# 왼쪽으로 도는 화살표
	for i in 9:
		var a := lerpf(-PI * 0.9, PI * 0.6, float(i) / 8.0)
		var p := (Vector2(0.5, 1) + Vector2.from_angle(a) * 4.0).round()
		draw_rect(Rect2(p, Vector2(1, 1)), ink)
	draw_rect(Rect2(-4, -4, 1, 3), ink)
	draw_rect(Rect2(-4, -2, 3, 1), ink)
