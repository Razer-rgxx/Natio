extends Node2D
## 파편, 떠오르는 글자, 화면 흔들림. 전부 이 노드 하나가 그린다 (가볍게).

const MAX_PARTS := 500

var parts: Array = []   # [위치, 속도, 색, 남은 시간, 크기]
var texts: Array = []   # [위치, 글자, 색, 남은 시간, 크게?]
var cuts: Array = []    # 벤 자리 선 [위치, 각도, 남은 시간, 길이]
var rings: Array = []   # 퍼지는 고리 [위치, 최대 반지름, 색, 지난 시간]
var shard_list: Array = []  # 깨진 창 조각 [위치, 속도, 크기, 각도, 회전 속도, 제목색, 남은 시간, 제목줄 조각?]
var zaps: Array = []    # 번개 [점들, 색, 남은 시간]
var flash_col := Color(1, 1, 1, 0)
var flash_t := 0.0
var flash_max := 0.0
var shake_amt := 0.0
var shake_dir := Vector2.DOWN
var shake_t := 0.0


func _ready() -> void:
	z_index = 40


func burst(pos: Vector2, col: Color, n := 8, speed := 120.0, sz := 2.0) -> void:
	for i in n:
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		var v := Vector2.from_angle(randf() * TAU) * randf_range(speed * 0.3, speed) + Vector2(0, -speed * 0.3)
		parts.append([pos, v, col, randf_range(0.35, 0.8), sz if randf() < 0.7 else sz + 1.0])


## 사각 도트 파편: 바닥(작업 표시줄 위)까지 떨어져 튀고 굴러가다가 몇 초 뒤 사라진다
func debris(pos: Vector2, col: Color, n := 6, speed := 140.0) -> void:
	for i in n:
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		var v := Vector2(randf_range(-1.0, 1.0) * speed, randf_range(-1.2, -0.3) * speed)
		var sz := 2.0 if randf() < 0.6 else 3.0
		var c := col.darkened(randf_range(0.0, 0.35))
		parts.append([pos, v, c, randf_range(2.2, 3.4), sz, true])


## 바닥에 뭔가 쿵 떨어졌을 때: 양옆으로 퍼지는 먼지
func dust(pos: Vector2, width: float, n := 8) -> void:
	for i in n:
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		var side := -1.0 if i % 2 == 0 else 1.0
		var p := Vector2(pos.x + side * randf_range(0.2, 0.5) * width, pos.y - 1.0)
		var v := Vector2(side * randf_range(40.0, 110.0), randf_range(-60.0, -20.0))
		parts.append([p, v, Color(Game.LINE, randf_range(0.35, 0.6)), randf_range(0.25, 0.45), 2.0 if randf() < 0.6 else 3.0])


## 무거운 것이 바닥(작업 표시줄)에 떨어졌다. power = 대략 무게 × 속도 / 100
func impact(pos: Vector2, width: float, power: float) -> void:
	if power < 2.0:
		return
	dust(Vector2(pos.x, Game.floor_y), width, clampi(int(power), 4, 14))
	Game.floor_bump = maxf(Game.floor_bump, clampf(power * 0.25, 1.0, 3.0))
	Sfx.play("thud", clampf(-14.0 + power * 1.2, -14.0, 0.0), clampf(1.25 - power * 0.03, 0.75, 1.2))
	if power > 6.0:
		shake(clampf(power * 0.3, 1.0, 4.0), Vector2.DOWN)


func float_text(pos: Vector2, s: String, col: Color, big := false) -> void:
	texts.append([pos, s, col, 0.9 if not big else 1.2, big])
	if texts.size() > 30:
		texts.pop_front()


## 벤 자리: 칼이 지나간 방향으로 짧은 흰 선이 번쩍했다가 가늘어진다
func cut(pos: Vector2, ang: float, length := 26.0) -> void:
	cuts.append([pos, ang, CUT_TIME, length])
	if cuts.size() > 12:
		cuts.pop_front()


const CUT_TIME := 0.12
const RING_TIME := 0.35


## 폭발 고리: 빠르게 퍼지며 옅어진다
func ring(pos: Vector2, radius: float, col: Color) -> void:
	rings.append([pos, radius, col, 0.0])
	if rings.size() > 8:
		rings.pop_front()


## 창이 깨질 때: 창이 네 조각(위 둘은 제목줄 색)으로 쪼개져 빙글빙글 날아가 바닥에 튄다
func shards(pos: Vector2, sz: Vector2, rot: float, title_col: Color) -> void:
	for i in 2:
		for j in 2:
			var off := Vector2((i - 0.5) * sz.x * 0.5, (j - 0.5) * sz.y * 0.5)
			var piece := Vector2(sz.x * 0.5, sz.y * 0.5) * randf_range(0.75, 0.95)
			var v := off.normalized() * randf_range(110.0, 220.0) + Vector2(randf_range(-30.0, 30.0), -170.0)
			shard_list.append([pos + off.rotated(rot), v, piece.round(), rot, randf_range(-9.0, 9.0), title_col, randf_range(1.1, 1.5), j == 0])
	while shard_list.size() > 28:
		shard_list.pop_front()


## 화면 전체가 잠깐 번쩍
func flash(col: Color, sec := 0.2) -> void:
	flash_col = col
	flash_t = sec
	flash_max = sec


## 두 점 사이 번개 (지그재그)
func zap(a: Vector2, b: Vector2, col := Game.BLUE, sec := 0.15) -> void:
	var pts := PackedVector2Array()
	var n := maxi(3, int(a.distance_to(b) / 14.0))
	var side := (b - a).orthogonal().normalized()
	for i in n + 1:
		var k := float(i) / n
		var j := 0.0 if i == 0 or i == n else randf_range(-6.0, 6.0)
		pts.append((a.lerp(b, k) + side * j).round())
	zaps.append([pts, col, sec])
	if zaps.size() > 16:
		zaps.pop_front()


## 화면 흔들림. 좌우로 덜덜이 아니라 한 방향(기본은 위아래)으로 쿵 하고 빨리 잦아든다
func shake(a: float, dir := Vector2.ZERO) -> void:
	if a >= shake_amt * 0.7:
		shake_dir = dir.normalized() if dir != Vector2.ZERO else Vector2(randf_range(-0.35, 0.35), 1.0).normalized()
		shake_t = 0.0
	shake_amt = maxf(shake_amt, a)


func _process(delta: float) -> void:
	for p in parts:
		var heavy: bool = p.size() > 5
		p[1].y += (700.0 if heavy else 520.0) * delta
		p[0] += p[1] * delta
		var floor_y: float = Game.floor_y - (p[4] if heavy else 0.0)
		if p[0].y > floor_y and p[1].y > 0.0:
			p[0].y = floor_y
			p[1].y *= -0.35 if not heavy else -0.3
			p[1].x *= 0.6 if not heavy else 0.8
			if heavy and absf(p[1].y) < 25.0:
				p[1].y = 0.0
		if heavy and p[0].y >= floor_y - 0.5:
			p[1].x = move_toward(p[1].x, 0.0, 160.0 * delta)   # 굴러가다 멈춘다
		if heavy and (p[0].x < 0.0 or p[0].x > Game.W):
			p[1].x = -p[1].x * 0.5
			p[0].x = clampf(p[0].x, 0.0, Game.W)
		p[3] -= delta
	parts = parts.filter(func(p): return p[3] > 0.0)
	for t in texts:
		t[0].y -= 22.0 * delta
		t[3] -= delta
	texts = texts.filter(func(t): return t[3] > 0.0)
	for c in cuts:
		c[2] -= delta
	cuts = cuts.filter(func(c): return c[2] > 0.0)
	for r in rings:
		r[3] += delta
	rings = rings.filter(func(r): return r[3] < RING_TIME)
	for sh in shard_list:
		sh[1].y += 760.0 * delta
		sh[0] += sh[1] * delta
		sh[3] += sh[4] * delta
		var bottom: float = Game.floor_y - minf(sh[2].x, sh[2].y) * 0.4
		if sh[0].y > bottom and sh[1].y > 0.0:
			sh[0].y = bottom
			sh[1].y *= -0.35
			sh[1].x *= 0.6
			sh[4] *= 0.5
		sh[6] -= delta
	shard_list = shard_list.filter(func(sh): return sh[6] > 0.0)
	for z in zaps:
		z[2] -= delta
	zaps = zaps.filter(func(z): return z[2] > 0.0)
	flash_t = maxf(0.0, flash_t - delta)
	shake_t += delta
	shake_amt = maxf(0.0, shake_amt * exp(-delta * 9.0) - delta * 3.0)
	Game.floor_bump = maxf(0.0, Game.floor_bump - delta * 18.0)
	var cam: Camera2D = Game.main.camera if Game.main else null
	if cam:
		if shake_amt > 0.3:
			var o := shake_dir * cos(shake_t * 52.0) * shake_amt
			o += Vector2(-shake_dir.y, shake_dir.x) * randf_range(-0.25, 0.25) * shake_amt
			cam.offset = o.round()
		else:
			cam.offset = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	for sh in shard_list:
		var a: float = clampf(sh[6] / 0.35, 0.0, 1.0)
		var half: Vector2 = sh[2] * 0.5
		draw_set_transform(sh[0].round(), sh[3], Vector2.ONE)
		var r := Rect2(-half, sh[2])
		draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.5 * a))
		draw_rect(r, Color(Game.LINE, a))
		draw_rect(r.grow(-1.0), Color(0.12, 0.09, 0.18, a))
		if sh[7]:
			draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2.0, minf(6.0, r.size.y - 2.0))), Color(sh[5], a))
		# 깨진 자리 금
		draw_rect(Rect2(Vector2(-1, -half.y * 0.6), Vector2(1, half.y * 0.8)), Color(Game.TEXT, 0.4 * a))
	draw_set_transform(Vector2.ZERO)
	for z in zaps:
		var pts: PackedVector2Array = z[0]
		var col: Color = z[1]
		draw_polyline(pts, Color(col, 0.6), 4.0)
		draw_polyline(pts, Game.TEXT, 1.0)
	for r in rings:
		var k: float = r[3] / RING_TIME
		var rad: float = r[1] * (0.35 + 0.65 * sqrt(k))
		var col: Color = r[2]
		draw_arc(r[0], rad, 0.0, TAU, 48, Color(col, 1.0 - k), 3.0 if k < 0.5 else 2.0)
		draw_arc(r[0], rad * 0.8, 0.0, TAU, 40, Color(Game.TEXT, (1.0 - k) * 0.5), 1.0)
	for c in cuts:
		var k: float = c[2] / CUT_TIME
		var d: Vector2 = Vector2.from_angle(c[1]) * float(c[3]) * (0.6 + 0.4 * k) * 0.5
		draw_line(c[0] - d, c[0] + d, Game.PINK, 4.0 if k > 0.5 else 2.0)
		draw_line(c[0] - d * 0.9, c[0] + d * 0.9, Game.TEXT, 2.0 if k > 0.5 else 1.0)
	for p in parts:
		var c: Color = p[2]
		var fade := 0.6 if p.size() > 5 else 0.2
		if p[3] < fade:
			c.a *= p[3] / fade
		draw_rect(Rect2(p[0].round(), Vector2(p[4], p[4])), c)
	for t in texts:
		var c: Color = t[2]
		if t[3] < 0.3:
			c.a = t[3] / 0.3
		var size := 24 if t[4] else 12
		var s: String = t[1]
		var sz := Px.text_size(s, size, Game.font_bold)
		Px.text_outline(self, t[0] - sz * 0.5, s, size, c, Game.font_bold, Vector2(1, 1), Color(0, 0, 0, c.a))
	if flash_t > 0.0:
		var k := flash_t / maxf(flash_max, 0.001)
		draw_rect(Rect2(-40, -40, Game.W + 80, Game.H + 80), Color(flash_col, flash_col.a * 0.0 + 0.55 * k))
