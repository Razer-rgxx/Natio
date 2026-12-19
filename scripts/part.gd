class_name Part
extends UiBody
## 부서진 창에서 떨어진 부품 (X 버튼, 광고 띠, 체크박스, 로딩 링 ...).
## 집어서 작업 표시줄 오른쪽 "앱 만들기" 칸(builder.gd)에 넣고, 2~3개를 합쳐 빌드하면 앱이 된다 (recipes.gd).
## 칸 위에서 놓거나 칸 쪽으로 던지면 들어간다. 그냥 던져도 광고창에 조금 들어간다.
## 사라지지 않고 바닥에 남는다 (화면에 최대 MAX개, 넘치면 오래된 것부터 부스러짐).

const MAX := 12
const NAMES := {
	"strip": "광고 띠", "x": "닫기 X", "check": "체크박스", "ring": "로딩 링",
	"slider": "볼륨 슬라이더", "warn": "경고 아이콘", "scroll": "스크롤바", "folder": "폴더",
	"kill": "강제 종료",
}
const SIZES := {
	"strip": Vector2(28, 8), "x": Vector2(11, 11), "check": Vector2(11, 11), "ring": Vector2(13, 13),
	"slider": Vector2(28, 7), "warn": Vector2(15, 13), "scroll": Vector2(7, 26), "folder": Vector2(16, 12),
	"kill": Vector2(15, 15),
}
const RARE := ["kill"]
const TAKE_TIME := 1.2   # 손을 뗀 뒤 이 시간 안에 칸 위로 오면 들어간다

var kind := "x"
var serial := 0
static var _next_serial := 0
var fresh := 0.8          # 막 떨어졌을 때 반짝


static func make(k: String, pos: Vector2, vel := Vector2.ZERO) -> Part:
	var p := Part.new()
	p.kind = k
	p.position = pos
	p.linear_velocity = vel
	p.angular_velocity = randf_range(-7.0, 7.0)
	return p


static func name_of(k: String) -> String:
	return NAMES.get(k, k)


static func color_of(k: String) -> Color:
	match k:
		"strip": return Game.PINK
		"check", "slider": return Game.GREEN
		"ring": return Game.BLUE
		"warn", "folder": return Game.ACCENT
		"kill": return Game.RED
	return Game.LINE


func _ready() -> void:
	setup(SIZES.get(kind, Vector2(12, 12)), Game.L_SMALL, 0.35, 0.3)
	add_to_group("part")
	priority = 2
	z_index = 6
	color_main = color_of(kind)
	gravity_scale = 0.9
	hold_speed = 1300.0
	boss_damage = 3
	boss_stagger = 2.0
	_next_serial += 1
	serial = _next_serial
	var all := get_tree().get_nodes_in_group("part").filter(func(o): return o != self and not o.is_queued_for_deletion() and not o.held)
	all.sort_custom(func(a, b): return a.serial < b.serial)
	while all.size() >= MAX:
		all.pop_front().vanish()
	# 처음 보는 부품: 마우스 그림 (칸에 한 번 넣어 보면 다시 안 뜬다)
	Game.show_hint("part", self, "lmb", Vector2(0, -16), func(): return Game.stats.slotted > 0, Callable(), 4)


func press(point: Vector2, button: int) -> int:
	var r := super(point, button)
	if r == 2:
		Sfx.play("grab", -2.0, 1.35)
	return r


func _physics_process(delta: float) -> void:
	super(delta)
	fresh = maxf(0.0, fresh - delta)
	if held or is_queued_for_deletion():
		return
	var b = Game.builder
	if is_instance_valid(b) and Game.now - last_touch < TAKE_TIME and b.drop_rect().has_point(global_position):
		b.take(self)


func _draw() -> void:
	var b = Game.builder
	# 들고 있으면 빈 칸까지 점선 (여기 넣으라는 뜻)
	if held and is_instance_valid(b) and b.has_room():
		var to := to_local(b.next_slot_center())
		var d := to.length()
		if d > 16.0:
			var dir := to / d
			var k := 12.0
			while k < d - 10.0:
				draw_rect(Rect2((dir * k).round() - Vector2(1, 1), Vector2(2, 2)), Color(Game.ACCENT, 0.55))
				k += 7.0
	draw_set_transform(shadow_off(2.0), 0.0, Vector2.ONE)
	draw_art(self, kind, Vector2.ZERO, false, Game.now, true)
	draw_set_transform(Vector2.ZERO)
	draw_art(self, kind, Vector2.ZERO, false, Game.now)
	if fresh > 0.0 and int(fresh * 10.0) % 2 == 0:
		var sp := Vector2(size.x * 0.5, -size.y * 0.5)
		draw_rect(Rect2(sp + Vector2(-1, 0), Vector2(3, 1)), Game.TEXT)
		draw_rect(Rect2(sp + Vector2(0, -1), Vector2(1, 3)), Game.TEXT)
	# 이름: 손이 올라가 있거나 들고 있을 때만
	var hovered: bool = is_instance_valid(Game.hand) and Game.hand.hover == self
	if held or hovered:
		draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
		var top := maxf(size.x, size.y) * 0.5 + 8.0
		Px.text_outline(self, Vector2(-Px.text_size(name_of(kind), 10, Game.font_small).x * 0.5, -top - 6.0), name_of(kind), 10, color_of(kind), Game.font_small, Vector2(1, 1))
		draw_set_transform(Vector2.ZERO)


## 부품 그림. c = 가운데. small = 작업 표시줄 칸에 들어갈 만큼 줄인 것 (긴 부품만 짧아진다)
## shadow = 그림자 색 한 가지로만
static func draw_art(ci: CanvasItem, k: String, c: Vector2, small := false, t := 0.0, shadow := false) -> void:
	var o := c.round()
	var ink := Color(0.05, 0.04, 0.09)
	var sh := Px.SHADOW
	match k:
		"strip":
			var l := 14.0 if small else 28.0
			var r := Rect2(o + Vector2(-l * 0.5, -4), Vector2(l, 8))
			if shadow:
				ci.draw_rect(r, sh)
				return
			ci.draw_rect(r.grow(1.0), ink)
			ci.draw_rect(r, Game.PINK)
			ci.draw_rect(Rect2(r.position, Vector2(l, 1)), Color(1, 1, 1, 0.35))
			if not small:
				for i in 3:
					ci.draw_rect(Rect2(r.position + Vector2(3 + i * 4, 3), Vector2(3, 2)), Color(ink, 0.7))
			var xb := Rect2(Vector2(r.end.x - 7, r.position.y + 1), Vector2(6, 6))
			ci.draw_rect(xb, Game.LINE)
			_cross(ci, xb.position + Vector2(1, 1), 4, ink)
		"x":
			var r := Rect2(o + Vector2(-5, -5), Vector2(11, 11))
			if shadow:
				ci.draw_rect(r, sh)
				return
			Px.notched(ci, r.grow(1.0), 1.0, ink)
			Px.notched(ci, r, 1.0, Game.LINE)
			ci.draw_rect(Rect2(r.position + Vector2(1, r.size.y - 2), Vector2(r.size.x - 2, 1)), Color(0, 0, 0, 0.25))
			_cross(ci, r.position + Vector2(3, 3), 5, ink)
		"check":
			var r := Rect2(o + Vector2(-5, -5), Vector2(11, 11))
			if shadow:
				ci.draw_rect(r, sh)
				return
			ci.draw_rect(r.grow(1.0), ink)
			ci.draw_rect(r, Game.LINE)
			ci.draw_rect(r.grow(-1.0), Color(0.12, 0.09, 0.18))
			for p in [Vector2(-3, 0), Vector2(-2, 1), Vector2(-1, 2), Vector2(0, 1), Vector2(1, 0), Vector2(2, -1), Vector2(3, -2)]:
				ci.draw_rect(Rect2(o + p, Vector2(1, 2)), Game.GREEN)
		"ring":
			var rad := 4.0 if small else 5.0
			var head := int(t * 10.0) % 8
			for i in 8:
				var p := (o + Vector2.from_angle(i * TAU / 8.0 - PI * 0.5) * rad).round() - Vector2(1, 1)
				if shadow:
					ci.draw_rect(Rect2(p, Vector2(2, 2)), sh)
					continue
				var age := (head - i + 8) % 8
				var col := Game.BLUE.lerp(Color(Game.BLUE, 0.25), age / 7.0)
				ci.draw_rect(Rect2(p - Vector2(1, 1), Vector2(4, 4)), Color(ink, 0.8))
				ci.draw_rect(Rect2(p, Vector2(2, 2)), col if age > 0 else Game.TEXT)
		"slider":
			var l := 14.0 if small else 28.0
			var tr := Rect2(o + Vector2(-l * 0.5, -1), Vector2(l, 3))
			var knob := Rect2(o + Vector2(roundf(l * 0.15) - 2.0, -3), Vector2(4, 7))
			if shadow:
				ci.draw_rect(tr, sh)
				ci.draw_rect(knob, sh)
				return
			ci.draw_rect(tr.grow(1.0), ink)
			ci.draw_rect(tr, Color(0.25, 0.22, 0.32))
			ci.draw_rect(Rect2(tr.position, Vector2(knob.position.x - tr.position.x, 3)), Game.GREEN)
			ci.draw_rect(knob.grow(1.0), ink)
			ci.draw_rect(knob, Game.LINE)
			ci.draw_rect(Rect2(knob.position + Vector2(1, 1), Vector2(2, 1)), Color(1, 1, 1, 0.6))
		"warn":
			# 노란 세모 + 느낌표
			for row in 12:
				var hw := floorf(row * 0.6) + 1.0
				var r := Rect2(o + Vector2(-hw, -6 + row), Vector2(hw * 2.0, 1))
				if shadow:
					ci.draw_rect(r, sh)
					continue
				ci.draw_rect(r.grow_individual(1, 0, 1, 0), ink)
				ci.draw_rect(r, Game.ACCENT)
			if not shadow:
				ci.draw_rect(Rect2(o + Vector2(-8, 6), Vector2(16, 1)), ink)
				ci.draw_rect(Rect2(o + Vector2(0, -2), Vector2(1, 4)), ink)
				ci.draw_rect(Rect2(o + Vector2(0, 3), Vector2(1, 1)), ink)
		"scroll":
			var l := 14.0 if small else 26.0
			var r := Rect2(o + Vector2(-3, -l * 0.5), Vector2(7, l))
			if shadow:
				ci.draw_rect(r, sh)
				return
			ci.draw_rect(r.grow(1.0), ink)
			ci.draw_rect(r, Color(0.3, 0.27, 0.38))
			ci.draw_rect(Rect2(r.position, Vector2(7, 5)), Game.LINE)
			ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - 5), Vector2(7, 5)), Game.LINE)
			ci.draw_rect(Rect2(r.position + Vector2(3, 1), Vector2(1, 1)), ink)
			ci.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(3, 1)), ink)
			ci.draw_rect(Rect2(Vector2(r.position.x + 2, r.end.y - 3), Vector2(3, 1)), ink)
			ci.draw_rect(Rect2(Vector2(r.position.x + 3, r.end.y - 2), Vector2(1, 1)), ink)
			var th := 4.0 if small else 8.0
			ci.draw_rect(Rect2(Vector2(r.position.x + 1, o.y - th * 0.5), Vector2(5, th)), Game.DIM)
		"folder":
			var r := Rect2(o + Vector2(-8, -4), Vector2(16, 10))
			var tab := Rect2(o + Vector2(-8, -6), Vector2(7, 2))
			if shadow:
				ci.draw_rect(r, sh)
				ci.draw_rect(tab, sh)
				return
			ci.draw_rect(r.grow(1.0), ink)
			ci.draw_rect(tab.grow(1.0), ink)
			ci.draw_rect(tab, Game.ACCENT.darkened(0.2))
			ci.draw_rect(r, Game.ACCENT)
			ci.draw_rect(Rect2(r.position, Vector2(16, 1)), Color(1, 1, 1, 0.35))
			ci.draw_rect(Rect2(r.position + Vector2(0, 9), Vector2(16, 1)), Color(0, 0, 0, 0.25))
		"kill":
			# 빨간 전원 버튼 (희귀)
			var r := Rect2(o + Vector2(-7, -7), Vector2(15, 15))
			if shadow:
				ci.draw_rect(r, sh)
				return
			var blink := int(t * 3.0) % 2 == 0
			Px.notched(ci, r.grow(1.0), 2.0, Game.ACCENT if blink else ink)
			Px.notched(ci, r, 2.0, Game.RED)
			ci.draw_rect(Rect2(r.position + Vector2(2, 1), Vector2(11, 1)), Color(1, 1, 1, 0.3))
			# 전원 기호: 위가 트인 고리 + 세로줄
			for p in [Vector2(-3, -2), Vector2(-4, -1), Vector2(-4, 0), Vector2(-4, 1), Vector2(-3, 2), Vector2(-2, 3), Vector2(-1, 3), Vector2(0, 3), Vector2(1, 3), Vector2(2, 2), Vector2(3, 1), Vector2(3, 0), Vector2(3, -1), Vector2(2, -2)]:
				ci.draw_rect(Rect2(o + p, Vector2(1, 1)), Game.TEXT)
			ci.draw_rect(Rect2(o + Vector2(0, -5), Vector2(1, 5)), Game.TEXT)
		_:
			ci.draw_rect(Rect2(o - Vector2(5, 5), Vector2(10, 10)), sh if shadow else Game.LINE)


## 점 몇 개로 그린 ×
static func _cross(ci: CanvasItem, p: Vector2, n: int, col: Color) -> void:
	for i in n:
		ci.draw_rect(Rect2(p + Vector2(i, i), Vector2(1, 1)), col)
		ci.draw_rect(Rect2(p + Vector2(n - 1 - i, i), Vector2(1, 1)), col)
