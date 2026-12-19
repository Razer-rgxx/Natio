extends AppItem
## 와이파이 레이저 (와이파이 + 충전기). 놓아두면 그 자리에 서서 TIME 동안 광고창에 빔을 쏜다 (TICK마다 DMG).
## 빔을 가로지르는 창은 끊겨서 박살, 총알은 터진다

const TIME := 3.0
const TICK := 0.25
const DMG := 6

var on_t := 0.0
var tick := 0.0


func use_type() -> int:
	return PLACE


func app_size() -> Vector2:
	return Vector2(15, 16)


func app_color() -> Color:
	return Game.BLUE


func _on_deploy() -> void:
	plant()
	on_t = TIME * power
	Sfx.play("ready", -2.0, 1.5)


func _muzzle() -> Vector2:
	return global_position + Vector2(0, -6)


func _target():
	var b = Game.boss
	if is_instance_valid(b) and b.is_open():
		return b
	return null


func _app_process(delta: float) -> void:
	if on_t <= 0.0:
		return
	on_t -= delta
	var b = _target()
	if b != null:
		var a := _muzzle()
		var z: Vector2 = b.global_position
		tick += delta
		if tick >= TICK:
			tick -= TICK
			b.take_hit(roundi(DMG * power), z + Vector2(randf_range(-20.0, 20.0), randf_range(-10.0, 10.0)), 3.0)
		for p in get_tree().get_nodes_in_group("popup"):
			if is_instance_valid(p) and not p.crushed and not p.held:
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(p.global_position, a, z)
				if q.distance_to(p.global_position) < minf(p.size.x, p.size.y) * 0.5:
					p.crush("끊김", true, true)
		for s in get_tree().get_nodes_in_group("bullet"):
			if is_instance_valid(s) and not s.reflected:
				var q2: Vector2 = Geometry2D.get_closest_point_to_segment(s.global_position, a, z)
				if q2.distance_to(s.global_position) < 7.0:
					s.pop()
	if on_t <= 0.0:
		used = true
		vanish()


func _draw_app() -> void:
	if not deployed:
		draw_rect(Rect2(rect().position + shadow_off(2.0), size), Px.SHADOW)
	Part.draw_art(self, "plug", Vector2(0, 3))
	Part.draw_art(self, "wifi", Vector2(0, -6), false, Game.now * 2.0)
	var b = _target() if on_t > 0.0 else null
	if b != null:
		begin_screen()
		var a := _muzzle()
		var z: Vector2 = b.global_position
		var w := 5.0 + sin(spin * 40.0) * 1.5
		draw_line(a, z, Color(Game.BLUE, 0.35), w + 4.0)
		draw_line(a, z, Game.BLUE, w)
		draw_line(a, z, Game.TEXT, 1.0)
		# 빔을 따라 올라가는 와이파이 물결
		var n := 4
		for i in n:
			var k := fmod(spin * 2.0 + float(i) / n, 1.0)
			var p := a.lerp(z, k)
			var side := (z - a).orthogonal().normalized() * 5.0
			draw_line(p - side, p + side, Game.TEXT, 2.0)
		end_screen()
