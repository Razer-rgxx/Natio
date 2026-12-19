class_name AppItem
extends UiBody
## 부품을 합쳐 만든 앱 (팝업 대검만 ad_strip.gd). 집어서 던져 쓴다. 한 번 쓰면 없어진다.
##   virus     무한 대기 바이러스: 광고창이나 창에 붙어서 빙글빙글 돌며 계속 깎는다. 창은 잠깐 뒤 응답 없음으로 박살
##   bomb      스피커 폭탄: 손에서 놓으면 심지가 타고, 세게 부딪히면 바로 쾅. 둘레 창은 박살, 광고창은 크게
##   zip       압축기: 놓고 나서 멈추면 열려서 둘레 부품과 창을 빨아들인다. 빨려 온 창은 압축돼 부품이 된다
##   taskkill  작업 끝내기: 광고창에 맞히면 아주 크게, 창에 맞히면 화면에 뜬 창을 전부 끝낸다
## power = 부품을 하나 더 넣어 강화했으면 1.5

const SIZES := {"virus": Vector2(16, 16), "bomb": Vector2(16, 18), "zip": Vector2(20, 15), "taskkill": Vector2(58, 13)}
const VIRUS_TICK := 0.4
const VIRUS_DMG := 4
const VIRUS_TIME := 6.0
const VIRUS_CRUSH := 1.5     # 창에 붙으면 이만큼 뒤 박살
const BOMB_FUSE := 1.2
const BOMB_RADIUS := 80.0
const BOMB_DMG := 40
const ZIP_RADIUS := 160.0
const ZIP_TIME := 2.5
const KILL_DMG := 150

var kind := "virus"
var power := 1.0
var stuck_to = null          # 붙어 있는 대상 (광고창이나 창)
var stuck_off := Vector2.ZERO
var stuck_t := 0.0
var tick := 0.0
var fuse := -1.0
var open_t := -1.0
var released_t := -1.0
var used := false
var spin := 0.0


func _ready() -> void:
	setup(SIZES.get(kind, Vector2(16, 16)), Game.L_SMALL, 0.6, 0.25)
	add_to_group("app")
	priority = 2
	z_index = 7
	hold_speed = 1200.0
	color_main = _color()
	boss_damage = 1   # hit_boss를 부르게만 (실제 효과는 종류마다)


func _color() -> Color:
	match kind:
		"virus": return Game.BLUE
		"bomb": return Game.ACCENT
		"zip": return Game.ACCENT
		"taskkill": return Game.RED
	return Game.LINE


func app_name() -> String:
	var r := Recipes.by_id(kind)
	return str(r.get("name", kind)) + (" +" if power > 1.0 else "")


func press(point: Vector2, button: int) -> int:
	if stuck_to != null or open_t >= 0.0 or used:
		return 0
	var r := super(point, button)
	if r == 2:
		Sfx.play("grab", 0.0, 1.1)
		fuse = -1.0
	return r


func _on_release() -> void:
	released_t = 0.0
	if kind == "bomb":
		fuse = BOMB_FUSE
		Sfx.play("blip", -4.0, 1.6)


## 작업 관리자가 끝내 버림
func force_quit() -> void:
	if used:
		return
	used = true
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -14), "작업 끝냄", Game.RED)
	vanish()


# --- 맞힘 ---

func hit_boss(boss) -> void:
	if used or not is_armed():
		return
	match kind:
		"virus":
			_stick(boss)
		"bomb":
			_explode()
		"taskkill":
			used = true
			disarm()
			boss.take_hit(roundi(KILL_DMG * power), global_position, 60.0)
			Sfx.play("slam", -2.0, 1.4)
			if Game.fx:
				Game.fx.float_text(global_position + Vector2(0, -30), "광고.exe 작업 끝냄", Game.RED, true)
				Game.fx.burst(global_position, Game.RED, 14, 200.0)
				Game.fx.shake(6.0)
			Game.hitstop(0.08, 0.05)
			queue_free()
		_:
			super(boss)


func _on_body_entered(b: Node) -> void:
	if used or not is_instance_valid(b) or b.is_queued_for_deletion() or held:
		return
	# 부딪힘은 한 박자 뒤에 불려서 그땐 이미 튕겨 느려져 있다: 속도 말고 던진 시각으로 본다
	var thrown := Game.now - thrown_at < 1.5
	if b is PopupAd and not b.crushed and thrown:
		match kind:
			"virus":
				_stick(b)
				return
			"bomb":
				_explode()
				return
			"taskkill":
				_kill_windows()
				return
	if kind == "bomb" and fuse > 0.0 and thrown:
		_explode()


func _stick(target: Node2D) -> void:
	disarm()
	stuck_to = target
	# 맞은 자리 그대로 (광고창 테두리에 매달린다). 광고창·창보다 앞에 그린다
	stuck_off = global_position - target.global_position
	z_index = 30
	stuck_t = VIRUS_TIME * power
	tick = 0.0
	freeze = true
	collision_layer = 0
	collision_mask = 0
	Sfx.play("snap", -2.0, 1.4)
	if Game.fx:
		Game.fx.burst(global_position, Game.BLUE, 6, 80.0)
	if is_instance_valid(Game.hand):
		Game.hand.let_go(self)


func _unstick() -> void:
	stuck_to = null
	used = true
	vanish()


func _explode() -> void:
	if used:
		return
	used = true
	var c := global_position
	var r := BOMB_RADIUS * (1.0 + (power - 1.0) * 0.5)
	Sfx.play("slam", 0.0, 1.25)
	Sfx.play("error", -6.0, 0.7)
	Game.hitstop(0.07, 0.05)
	if Game.fx:
		Game.fx.ring(c, r, Game.ACCENT)
		Game.fx.burst(c, Game.ACCENT, 16, 240.0, 3.0)
		Game.fx.shake(7.0)
		Game.fx.float_text(c + Vector2(0, -20), "쾅", Game.ACCENT, true)
	var b = Game.boss
	if is_instance_valid(b) and b.is_open():
		var br := Rect2(b.global_position - Boss.SIZE * 0.5, Boss.SIZE)
		var near := Vector2(clampf(c.x, br.position.x, br.end.x), clampf(c.y, br.position.y, br.end.y))
		if near.distance_to(c) < r:
			b.take_hit(roundi(BOMB_DMG * power), near, 30.0)
	for p in get_tree().get_nodes_in_group("popup"):
		if is_instance_valid(p) and not p.crushed and p.global_position.distance_to(c) < r + 24.0:
			p.crush("쾅", true, true)
	for o in get_tree().get_nodes_in_group("ui_body"):
		if o == self or not is_instance_valid(o) or o.freeze or o.held or o.is_queued_for_deletion():
			continue
		var d: Vector2 = o.global_position - c
		if d.length() < r:
			o.sleeping = false
			o.linear_velocity += d.normalized() * 380.0 * (1.0 - d.length() / r) + Vector2(0, -80)
	queue_free()


func _kill_windows() -> void:
	used = true
	disarm()
	Sfx.play("close", 0.0, 0.8)
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -20), "작업 끝내기", Game.RED, true)
		Game.fx.shake(4.0)
	for p in get_tree().get_nodes_in_group("popup"):
		if is_instance_valid(p) and not p.crushed:
			p.crush("작업 끝냄", true, true)
	queue_free()


# --- 매 프레임 ---

func _physics_process(delta: float) -> void:
	super(delta)
	if is_queued_for_deletion():
		return
	spin += delta
	if released_t >= 0.0 and not held:
		released_t += delta
	if stuck_to != null:
		_update_stuck(delta)
		return
	if held or used:
		return
	if kind == "bomb" and fuse > 0.0:
		fuse -= delta
		if fuse <= 0.0:
			_explode()
			return
	if kind == "zip":
		_update_zip(delta)


func _update_stuck(delta: float) -> void:
	var tgt = stuck_to
	if not is_instance_valid(tgt) or tgt.is_queued_for_deletion() or (tgt is PopupAd and tgt.crushed):
		_unstick()
		return
	global_position = tgt.global_position + stuck_off
	stuck_t -= delta
	tick += delta
	if tgt is PopupAd:
		if tick >= VIRUS_CRUSH:
			tgt.crush("응답 없음")
			_unstick()
		return
	if tick >= VIRUS_TICK:
		tick -= VIRUS_TICK
		if tgt.has_method("is_open") and tgt.is_open():
			tgt.take_hit(roundi(VIRUS_DMG * power), global_position, 1.0)
	if stuck_t <= 0.0:
		_unstick()


func _update_zip(delta: float) -> void:
	if open_t < 0.0:
		# 놓은 뒤 거의 멈추면(또는 1초 지나면) 열린다
		if released_t >= 0.0 and (released_t > 1.0 or (released_t > 0.2 and linear_velocity.length() < 40.0)):
			open_t = ZIP_TIME * power
			freeze = true
			collision_layer = 0
			collision_mask = 0
			Sfx.play("drop", -2.0, 0.6)
			if Game.fx:
				Game.fx.float_text(global_position + Vector2(0, -18), "압축 중...", Game.ACCENT)
		return
	open_t -= delta
	var c := global_position
	var rad := ZIP_RADIUS * power
	for o in get_tree().get_nodes_in_group("part"):
		if not is_instance_valid(o) or o.held or o.is_queued_for_deletion():
			continue
		var d: Vector2 = c - o.global_position
		if d.length() < rad and d.length() > 12.0:
			o.sleeping = false
			o.linear_velocity = o.linear_velocity.lerp(d.normalized() * 300.0, 0.25)
	for p in get_tree().get_nodes_in_group("popup"):
		if not is_instance_valid(p) or p.held or p.crushed:
			continue
		var d: Vector2 = c - p.global_position
		if d.length() < 36.0:
			p.crush("압축됨", true, true)
		elif d.length() < rad:
			if p.floating:
				p._fall()
			p.sleeping = false
			p.linear_velocity = p.linear_velocity.lerp(d.normalized() * 260.0, 0.2)
	if open_t <= 0.0:
		used = true
		if Game.fx:
			Game.fx.burst(c, Game.ACCENT, 10, 120.0)
		Sfx.play("pop", -2.0, 0.8)
		queue_free()


# --- 그리기 ---

func _draw() -> void:
	var ink := Color(0.05, 0.04, 0.09)
	var s := size
	var r := rect()
	if stuck_to == null:
		draw_rect(Rect2(r.position + shadow_off(2.0), s), Px.SHADOW)
	match kind:
		"virus":
			# 체크박스 둘레를 로딩 링이 돈다. 붙으면 링이 커지고 빨리 돈다
			var big := stuck_to != null
			var rad := 11.0 if big else 7.0
			var spd := 14.0 if big else 8.0
			var head := int(spin * spd) % 10
			for i in 10:
				var p := (Vector2.from_angle(i * TAU / 10.0) * rad).round() - Vector2(1, 1)
				var age := (head - i + 10) % 10
				draw_rect(Rect2(p - Vector2(1, 1), Vector2(4, 4)), Color(ink, 0.8))
				draw_rect(Rect2(p, Vector2(2, 2)), Game.TEXT if age == 0 else Game.BLUE.lerp(Color(Game.BLUE, 0.2), age / 9.0))
			var box := Rect2(-4, -4, 9, 9)
			draw_rect(box.grow(1.0), ink)
			draw_rect(box, Game.LINE)
			draw_rect(box.grow(-1.0), Color(0.12, 0.09, 0.18))
			for p in [Vector2(-2, 0), Vector2(-1, 1), Vector2(0, 2), Vector2(1, 1), Vector2(2, 0), Vector2(3, -1)]:
				draw_rect(Rect2(p, Vector2(1, 2)), Game.GREEN)
			if big:
				draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
				var dots := ".".repeat(1 + int(spin * 3.0) % 3)
				Px.text_outline(self, Vector2(-22, -26), "응답 대기 중" + dots, 10, Game.BLUE, Game.font_small, Vector2(1, 1))
				draw_set_transform(Vector2.ZERO)
		"bomb":
			# 스피커 + 경고 딱지. 심지가 타면 빨갛게 깜빡 (끝날수록 빨리)
			var hot := fuse > 0.0 and int(fuse * (6.0 if fuse > 0.5 else 14.0)) % 2 == 0
			var body := Rect2(-7, -8, 14, 17)
			Px.notched(self, body.grow(1.0), 1.0, ink)
			Px.notched(self, body, 1.0, Game.RED if hot else Color(0.3, 0.27, 0.38))
			draw_rect(Rect2(-5, -6, 10, 1), Color(1, 1, 1, 0.2))
			# 콘
			for i in 3:
				var w := 8.0 - i * 2.0
				draw_rect(Rect2(-w * 0.5, 1 - w * 0.5 + i * 0.0, w, w), ink if i % 2 == 0 else Game.DIM)
			draw_rect(Rect2(-1, 0, 2, 2), Game.LINE)
			# 경고 딱지
			draw_rect(Rect2(-3, -7, 6, 4), Game.ACCENT)
			draw_rect(Rect2(0, -6, 1, 2), ink)
			if fuse > 0.0:
				draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
				Px.text_outline(self, Vector2(-3, -22), str(ceili(fuse)), 10, Game.RED, Game.font_small, Vector2(1, 1))
				draw_set_transform(Vector2.ZERO)
		"zip":
			var body := Rect2(-10, -5, 20, 12)
			draw_rect(Rect2(-10, -7, 8, 2).grow(1.0), ink)
			draw_rect(body.grow(1.0), ink)
			draw_rect(Rect2(-10, -7, 8, 2), Game.ACCENT.darkened(0.2))
			draw_rect(body, Game.ACCENT)
			# 지퍼 (스크롤바 줄무늬)
			for i in 5:
				draw_rect(Rect2(-1 + (i % 2), -5 + i * 2, 2, 1), ink)
			draw_rect(Rect2(-2, 5, 4, 2), Game.LINE)
			if open_t >= 0.0:
				# 빨아들이는 고리
				var rad := ZIP_RADIUS * power
				for i in 3:
					var k := fmod(spin * 1.6 + i / 3.0, 1.0)
					var rr := rad * (1.0 - k)
					draw_arc(Vector2.ZERO, rr, 0.0, TAU, 40, Color(Game.ACCENT, 0.35 * k), 1.0)
		"taskkill":
			Px.notched(self, r.grow(1.0), 1.0, ink)
			Px.notched(self, r, 1.0, Game.RED)
			draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(s.x - 2, 1)), Color(1, 1, 1, 0.3))
			draw_rect(Rect2(r.position + Vector2(1, s.y - 2), Vector2(s.x - 2, 1)), Color(0, 0, 0, 0.3))
			Px.text_center(self, Vector2(0, -1), "작업 끝내기", 10, Game.TEXT, Game.font_small)
	# 이름: 손이 올라가 있거나 들고 있을 때
	var hovered: bool = is_instance_valid(Game.hand) and Game.hand.hover == self
	if (held or hovered) and stuck_to == null:
		draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
		var n := app_name()
		Px.text_outline(self, Vector2(-Px.text_size(n, 10, Game.font_small).x * 0.5, -s.y * 0.5 - 18.0), n, 10, Game.ACCENT, Game.font_small, Vector2(1, 1))
		draw_set_transform(Vector2.ZERO)
