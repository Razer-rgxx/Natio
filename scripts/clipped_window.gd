class_name ClippedWindow
extends UiBody
## 화면 가장자리에 반쯤 잘려서 끼어 있는 창 ("광고 차단기.exe"). 화면 밖으로 삐져나간 버그 같은 모양.
## 잡고 안쪽으로 쭉 잡아당기면 뽁 하고 튀어나온다. 그다음엔 단단한 판때기라서
## 총알을 튕기고 내려찍기도 한 번 막는다 (정작 광고는 못 막는다). 광고창에 던지면 크게 들어간다.

const SZ := Vector2(104, 54)
const PULL_OUT := 30.0

var side := -1.0          # -1 = 왼쪽 가장자리, 1 = 오른쪽
var stuck := true
var pull_from := Vector2.ZERO
var pull := Vector2.ZERO
var hits_left := 5
var cracks: Array = []
var home := Vector2.ZERO


static func make(on_side: float, y: float) -> ClippedWindow:
	var c := ClippedWindow.new()
	c.side = on_side
	c.home = Vector2((Game.W + SZ.x * 0.5 - 38.0) if on_side > 0.0 else (38.0 - SZ.x * 0.5), y)
	c.position = c.home
	return c


func _ready() -> void:
	setup(SZ, Game.L_SOLID, 2.5, 0.1)
	collision_mask = 0          # 끼어 있는 동안은 아무것도 안 부딪힌다
	freeze = true
	priority = 2
	z_index = 3
	boss_damage = 30
	boss_stagger = 25.0
	color_main = Game.BLUE


func press(point: Vector2, button: int) -> int:
	if button != MOUSE_BUTTON_LEFT:
		return 0
	if stuck:
		held = true
		pull_from = point
		pull = Vector2.ZERO
		Sfx.play("grab", -2.0, 0.7)
		return 2
	grab(point)
	Sfx.play("grab", 0.0, 0.8)
	return 2


func hold_to(mouse: Vector2, delta: float) -> void:
	if not stuck:
		super(mouse, delta)
		return
	pull = mouse - pull_from
	# 안쪽으로 당길 때만 늘어난다
	var inward := pull.x * -side
	position = home + Vector2(-side * clampf(inward, 0.0, PULL_OUT) * 0.35, 0).round()
	if inward > PULL_OUT:
		_pop_out(mouse)


func release(vel: Vector2) -> void:
	if stuck:
		held = false
		position = home
		return
	super(vel)


func _pop_out(mouse: Vector2) -> void:
	stuck = false
	freeze = false
	collision_mask = Game.UI_MASK
	var x := (Game.W - SZ.x * 0.5 - 4.0) if side > 0.0 else (SZ.x * 0.5 + 4.0)
	global_position = Vector2(x, home.y)
	Sfx.play("snap", 0.0, 0.7)
	Game.hitstop(0.04, 0.1)
	if Game.fx:
		Game.fx.burst(Vector2(0.0 if side < 0.0 else Game.W, home.y), Game.BLUE, 14, 160.0)
		Game.fx.float_text(global_position + Vector2(0, -34), "뽁", Game.TEXT)
	grab(mouse)
	linear_velocity = Vector2(-side * 260.0, -60.0)


func block_hit(_dmg: int, at: Vector2, kind: String) -> void:
	hits_left -= 99 if kind == "slam" else 1
	Game.stats.blocks += 1
	var c := to_local(at).clamp(-SZ * 0.5, SZ * 0.5)
	var a := randf() * TAU
	for k in 3:
		cracks.append([c, c + Vector2.from_angle(a + k * 2.1) * randf_range(8.0, 16.0)])
	if hits_left <= 0:
		Sfx.play("glass")
		shatter(20)
	else:
		Sfx.play("crack")
		if Game.fx:
			Game.fx.debris(at, Game.BLUE, 4)


func _after_boss_hit(_boss) -> void:
	shatter(20)


func _draw() -> void:
	var r := rect()
	Px.frame(self, r, Game.LINE, Color(0.1, 0.12, 0.2, 0.97), 2.0, shadow_off(3.0))
	var tb := Rect2(r.position + Vector2(2, 2), Vector2(SZ.x - 4.0, 12))
	draw_rect(tb, Game.BLUE)
	Px.text(self, tb.position + Vector2(4, 1), "광고 차단기.exe", 10, Game.BG, Game.font_small)
	if stuck:
		# 잘린 쪽 가장자리가 깨진 줄무늬로 보인다
		var ex := r.end.x - 3.0 if side > 0.0 else r.position.x
		for i in int(SZ.y / 4.0):
			if (i + int(Game.now * 6.0)) % 2 == 0:
				draw_rect(Rect2(ex, r.position.y + i * 4.0, 3, 2), Color(Game.BLUE, 0.6))
	Px.text_center(self, Vector2(0, -2), "광고를 차단합니다", 10, Game.TEXT, Game.font_small)
	Px.text_center(self, Vector2(0, 13), "(응답 없음)" if not stuck else "■■■■□□□", 10, Game.DIM, Game.font_small)
	for c in cracks:
		draw_line(c[0], c[1], Color(1, 1, 1, 0.75), 1.0)
