class_name ClippedWindow
extends UiBody
## 화면 가장자리에 반쯤 잘려서 끼어 있는 창 ("광고 차단기.exe"). 화면 밖으로 삐져나간 버그 같은 모양.
## 가끔 덜컥 들썩여서 건드릴 수 있는 물건이란 게 보인다.
## 잡고 안쪽으로 쭉 잡아당기면 뽁 하고 튀어나오면서 차단기가 켜져 광고창이 한 번 크게 깎인다. 그다음엔 단단한 판때기라서
## 총알을 튕기고 내려찍기도 한 번 막는다 (정작 광고는 못 막는다). 광고창에 던지면 크게 들어간다.

const SZ := Vector2(104, 54)
const PULL_OUT := 30.0
const SHOW := 54.0        # 화면 안으로 보이는 폭

var side := -1.0          # -1 = 왼쪽 가장자리, 1 = 오른쪽
var stuck := true
var pull_from := Vector2.ZERO
var pull := Vector2.ZERO
var hits_left := 5
var cracks: Array = []
var home := Vector2.ZERO
var twitch_cd := 1.5
var twitch_t := 0.0


static func make(on_side: float, y: float) -> ClippedWindow:
	var c := ClippedWindow.new()
	c.side = on_side
	c.home = Vector2((Game.W + SZ.x * 0.5 - SHOW) if on_side > 0.0 else (SHOW - SZ.x * 0.5), y)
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


func _physics_process(delta: float) -> void:
	super(delta)
	if not stuck or held:
		return
	# 덜컥: 몇 초마다 안쪽으로 살짝 튀어나왔다 들어간다
	twitch_cd -= delta
	if twitch_cd <= 0.0:
		twitch_cd = randf_range(2.2, 3.6)
		twitch_t = 0.22
	twitch_t = maxf(0.0, twitch_t - delta)
	var off := 0.0
	if twitch_t > 0.0:
		off = 5.0 if twitch_t > 0.11 else 2.0
	position = home + Vector2(-side * off, 0)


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
	# 차단기가 켜지면서 광고창이 한 번 크게 깎인다
	var b = Game.boss
	if is_instance_valid(b) and b.is_open():
		b.take_hit(Game.BLOCKER_DMG, b.global_position + Vector2(side * Boss.SIZE.x * 0.4, 0), 20.0)
		Game.say("광고 차단기가 실행되었습니다")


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
	Px.frame(self, r, Game.LINE, Color(0.1, 0.12, 0.2, 0.97), 2.0, shadow_off(4.0))
	var tb := Rect2(r.position + Vector2(2, 2), Vector2(SZ.x - 4.0, 12))
	draw_rect(tb, Game.BLUE)
	if stuck:
		# 끼어 있을 때는 보이는 쪽 절반에 맞춰 그린다: 제목 끝 "차단기.exe", 방패 그림, 꺼진 막대
		var vx := -side * (SZ.x * 0.5 - SHOW * 0.5)
		var title := "차단기.exe"
		var tw := Px.text_size(title, 10, Game.font_small).x
		var tx := (r.end.x - 4.0 - tw) if side < 0.0 else (r.position.x + 4.0)
		Px.text(self, Vector2(tx, tb.position.y + 1), title, 10, Game.BG, Game.font_small)
		_shield(Vector2(vx, 4.0))
		Px.text_center(self, Vector2(vx, 18), "꺼짐", 10, Game.DIM, Game.font_small)
		# 잘린 쪽 가장자리가 깨진 줄무늬로 보인다
		var ex := r.end.x - 3.0 if side > 0.0 else r.position.x
		for i in int(SZ.y / 4.0):
			if (i + int(Game.now * 6.0)) % 2 == 0:
				draw_rect(Rect2(ex, r.position.y + i * 4.0, 3, 2), Color(Game.BLUE, 0.6))
	else:
		Px.text(self, tb.position + Vector2(4, 1), "광고 차단기.exe", 10, Game.BG, Game.font_small)
		_shield(Vector2(-34, 4.0))
		Px.text(self, Vector2(-22, -6), "광고 차단 중", 10, Game.TEXT, Game.font_small)
		var k := float(hits_left) / 5.0
		draw_rect(Rect2(-22, 9, 60, 5), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(-21, 10, 58 * k, 3), Game.BLUE)
	for c in cracks:
		draw_line(c[0], c[1], Color(1, 1, 1, 0.75), 1.0)


## 방패 그림 (12x14)
func _shield(c: Vector2) -> void:
	var o := (c - Vector2(6, 7)).round()
	var col := Game.BLUE if not stuck else Color(Game.BLUE, 0.6)
	var rows := [[1, 10], [0, 12], [0, 12], [0, 12], [0, 12], [1, 10], [1, 10], [2, 8], [3, 6], [4, 4], [5, 2]]
	for i in rows.size():
		draw_rect(Rect2(o.x + rows[i][0], o.y + i + 1, rows[i][1], 1), col)
	draw_rect(Rect2(o.x + 5, o.y + 3, 2, 6), Color(1, 1, 1, 0.6))
	draw_rect(Rect2(o.x + 3, o.y + 5, 6, 2), Color(1, 1, 1, 0.6))
