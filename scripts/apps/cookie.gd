extends AppItem
## 추적 쿠키 (쿠키 + 알림 종). 놓는 순간 광고창을 쫓아간다 (창은 그냥 뚫고 간다). 맞으면 DMG.
## LIFE 안에 못 맞히면 부스러진다

const DMG := 35
const SPEED := 260.0
const LIFE := 5.0

var homing := false
var life_t := 0.0
var crumb_cd := 0.0


func app_size() -> Vector2:
	return Vector2(12, 12)


func app_color() -> Color:
	return Part.BROWN


func _on_released() -> void:
	if homing:
		return
	homing = true
	life_t = LIFE * power
	gravity_scale = 0.0
	collision_mask = Game.L_WORLD
	Sfx.play("jingle", -6.0, 1.8)
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -16), "추적 중", Part.BROWN)


func press(point: Vector2, button: int) -> int:
	return 0 if homing else super(point, button)


func _on_hit_boss(boss) -> void:
	used = true
	boss.take_hit(roundi(DMG * power), global_position, 18.0)
	Sfx.play("crunch", 0.0, 1.4)
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -20), "냠", Part.BROWN, true)
		Game.fx.debris(global_position, Part.BROWN, 14, 160.0)
	queue_free()


func _app_process(delta: float) -> void:
	if not homing or held:
		return
	life_t -= delta
	var b = Game.boss
	var to := Vector2(Game.W * 0.5, Boss.HOME_Y)
	if is_instance_valid(b):
		to = b.global_position
	var d := to - global_position
	var want := d.normalized() * SPEED
	if not (is_instance_valid(b) and b.is_open()):
		want = d.orthogonal().normalized() * SPEED * 0.6 + d.normalized() * 40.0   # 닫혀 있으면 둘레를 돈다
	linear_velocity = linear_velocity.lerp(want, 0.08)
	if linear_velocity.length() < 120.0:
		linear_velocity = linear_velocity.normalized() * 120.0 if linear_velocity.length() > 1.0 else d.normalized() * 120.0
	thrown_at = Game.now   # 계속 던진 상태 (광고창에 닿으면 들어간다)
	rotation = linear_velocity.angle()
	crumb_cd -= delta
	if crumb_cd <= 0.0 and Game.fx:
		crumb_cd = 0.07
		Game.fx.burst(global_position, Part.BROWN.darkened(0.2), 1, 30.0, 2.0)
	if life_t <= 0.0:
		used = true
		if Game.fx:
			Game.fx.debris(global_position, Part.BROWN, 8, 90.0)
		queue_free()


func _draw_app() -> void:
	if not homing:
		draw_set_transform(shadow_off(2.0), 0.0, Vector2.ONE)
		Part.draw_art(self, "cookie", Vector2.ZERO, false, 0.0, true)
		draw_set_transform(Vector2.ZERO)
	Part.draw_art(self, "cookie", Vector2.ZERO)
	# 추적 빨간 점
	if int(spin * 6.0) % 2 == 0:
		draw_rect(Rect2(Vector2(4, -6), Vector2(2, 2)), Game.RED)
