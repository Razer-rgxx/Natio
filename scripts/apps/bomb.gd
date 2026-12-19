extends AppItem
## 스피커 폭탄 (볼륨 슬라이더 + 경고 아이콘). 손에서 놓으면 심지가 타고, 세게 부딪히면 바로 쾅.
## 가운데 가까운 창은 박살, 조금 먼 창은 사방으로 날아가 다른 창·광고창에 꽂힌다. 광고창은 크게

const FUSE := 1.2
const RADIUS := 80.0
const DMG := 40

var fuse := -1.0


func app_size() -> Vector2:
	return Vector2(16, 18)


func app_color() -> Color:
	return Game.ACCENT


func press(point: Vector2, button: int) -> int:
	var r := super(point, button)
	if r == 2:
		fuse = -1.0
	return r


func _on_released() -> void:
	fuse = FUSE
	Sfx.play("blip", -4.0, 1.6)


func _on_hit_boss(_boss) -> void:
	explode()


func _on_hit_window(_w: PopupAd) -> void:
	explode()


func _on_touch(_b: Node, thrown: bool) -> void:
	if fuse > 0.0 and thrown:
		explode()


func _app_process(delta: float) -> void:
	if held or used:
		return
	if fuse > 0.0:
		fuse -= delta
		if fuse <= 0.0:
			explode()


func explode() -> void:
	if used:
		return
	used = true
	var c := global_position
	var r := RADIUS * (1.0 + (power - 1.0) * 0.5)
	Sfx.play("slam", 0.0, 1.25)
	Sfx.play("error", -6.0, 0.7)
	Game.hitstop(0.07, 0.05)
	if Game.fx:
		Game.fx.ring(c, r, Game.ACCENT)
		Game.fx.ring(c, r * 0.6, Game.RED)
		Game.fx.burst(c, Game.ACCENT, 20, 260.0, 3.0)
		Game.fx.shake(7.0)
		Game.fx.flash(Game.ACCENT, 0.12)
		Game.fx.float_text(c + Vector2(0, -20), "쾅", Game.ACCENT, true)
	var b = Game.boss
	if is_instance_valid(b) and b.is_open():
		var br := Rect2(b.global_position - Boss.SIZE * 0.5, Boss.SIZE)
		var near := Vector2(clampf(c.x, br.position.x, br.end.x), clampf(c.y, br.position.y, br.end.y))
		if near.distance_to(c) < r:
			b.take_hit(roundi(DMG * power), near, 30.0)
	for p in get_tree().get_nodes_in_group("popup"):
		if not is_instance_valid(p) or p.crushed or p.held:
			continue
		var d: Vector2 = p.global_position - c
		if d.length() < r * 0.5 + 24.0:
			p.crush("쾅", true, true)
		elif d.length() < r + 60.0:
			# 날려 보낸다: 날아간 창은 던진 것처럼 다른 창이나 광고창에 꽂힌다
			if p.floating:
				p._fall()
			p.sleeping = false
			p.linear_velocity = d.normalized() * 460.0 + Vector2(0, -140)
			p.thrown_at = Game.now
	for o in get_tree().get_nodes_in_group("ui_body"):
		if o == self or o is PopupAd or not is_instance_valid(o) or o.freeze or o.held or o.is_queued_for_deletion():
			continue
		var d: Vector2 = o.global_position - c
		if d.length() < r:
			o.sleeping = false
			o.linear_velocity += d.normalized() * 380.0 * (1.0 - d.length() / r) + Vector2(0, -80)
	queue_free()


func _draw_app() -> void:
	var ink := Color(0.05, 0.04, 0.09)
	draw_rect(Rect2(rect().position + shadow_off(2.0), size), Px.SHADOW)
	# 스피커 + 경고 딱지. 심지가 타면 빨갛게 깜빡 (끝날수록 빨리)
	var hot := fuse > 0.0 and int(fuse * (6.0 if fuse > 0.5 else 14.0)) % 2 == 0
	var body := Rect2(-7, -8, 14, 17)
	Px.notched(self, body.grow(1.0), 1.0, ink)
	Px.notched(self, body, 1.0, Game.RED if hot else Color(0.3, 0.27, 0.38))
	draw_rect(Rect2(-5, -6, 10, 1), Color(1, 1, 1, 0.2))
	for i in 3:
		var w := 8.0 - i * 2.0
		draw_rect(Rect2(-w * 0.5, 1 - w * 0.5, w, w), ink if i % 2 == 0 else Game.DIM)
	draw_rect(Rect2(-1, 0, 2, 2), Game.LINE)
	draw_rect(Rect2(-3, -7, 6, 4), Game.ACCENT)
	draw_rect(Rect2(0, -6, 1, 2), ink)
	if fuse > 0.0:
		draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
		Px.text_outline(self, Vector2(-3, -22), str(ceili(fuse)), 10, Game.RED, Game.font_small, Vector2(1, 1))
		draw_set_transform(Vector2.ZERO)
