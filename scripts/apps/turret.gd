extends AppItem
## 알림 포탑 (알림 종 + 경고 아이콘). 놓아두면 그 자리에 서서 TIME 동안 EVERY마다 광고창에 "!"를 쏜다.
## 포탑 총알은 처음부터 튕긴 총알(노랑)이라 창은 뚫고 광고창에만 맞는다 (한 발 SHOT_DMG)

const TIME := 6.0
const EVERY := 0.45
const SHOT_DMG := 6

var on_t := 0.0
var cd := 0.0
var recoil := 0.0


func use_type() -> int:
	return PLACE


func app_size() -> Vector2:
	return Vector2(14, 18)


func app_color() -> Color:
	return Game.ACCENT


func _on_deploy() -> void:
	plant()
	on_t = TIME * power
	cd = 0.2


func _app_process(delta: float) -> void:
	recoil = maxf(0.0, recoil - delta * 6.0)
	if on_t <= 0.0:
		return
	on_t -= delta
	cd -= delta
	if cd <= 0.0:
		cd = EVERY
		_fire()
	if on_t <= 0.0:
		used = true
		vanish()


func _fire() -> void:
	var b = Game.boss
	if not (is_instance_valid(b) and b.is_open()):
		return
	var from := global_position + Vector2(0, -10)
	var s := Bullet.new()
	s.position = from
	s.reflected = true
	s.reflect_dmg = SHOT_DMG
	s.life = 2.5
	Game.main.spawn(s)
	s.collision_mask = Game.L_WORLD
	s.linear_velocity = (b.global_position - from).normalized() * 300.0
	recoil = 1.0
	Sfx.play("jingle", -10.0, 2.0)
	if Game.fx:
		Game.fx.burst(from, Game.ACCENT, 3, 60.0)


func _draw_app() -> void:
	var ink := Color(0.05, 0.04, 0.09)
	if not deployed:
		draw_rect(Rect2(rect().position + shadow_off(2.0), size), Px.SHADOW)
	# 받침 + 경고 딱지
	var stand := Rect2(-6, 2, 12, 7)
	Px.notched(self, stand.grow(1.0), 1.0, ink)
	Px.notched(self, stand, 1.0, Color(0.3, 0.27, 0.38))
	draw_rect(Rect2(-2, 3, 4, 4), Game.ACCENT)
	draw_rect(Rect2(0, 4, 1, 2), ink)
	# 위에 종 (쏠 때 덜컥)
	var off := Vector2(0, -6 - roundf(recoil * 2.0))
	Part.draw_art(self, "bell", off, false, Game.now)
	if deployed and on_t > 0.0:
		var k := on_t / (TIME * power)
		draw_rect(Rect2(-7, 11, 14, 2), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-7, 11, roundf(14.0 * k), 2), Game.ACCENT)
