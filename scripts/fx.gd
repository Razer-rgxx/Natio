extends Node2D
## 파편, 떠오르는 글자, 화면 흔들림. 전부 이 노드 하나가 그린다 (가볍게).

const MAX_PARTS := 500

var parts: Array = []   # [위치, 속도, 색, 남은 시간, 크기]
var texts: Array = []   # [위치, 글자, 색, 남은 시간, 크게?]
var shake_amt := 0.0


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


func float_text(pos: Vector2, s: String, col: Color, big := false) -> void:
	texts.append([pos, s, col, 0.9 if not big else 1.2, big])
	if texts.size() > 30:
		texts.pop_front()


func shake(a: float) -> void:
	shake_amt = maxf(shake_amt, a)


func _process(delta: float) -> void:
	for p in parts:
		var heavy: bool = p.size() > 5
		p[1].y += (700.0 if heavy else 520.0) * delta
		p[0] += p[1] * delta
		var floor_y: float = Game.FLOOR_Y - (p[4] if heavy else 0.0)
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
	shake_amt = move_toward(shake_amt, 0.0, delta * 30.0)
	var cam: Camera2D = Game.main.camera if Game.main else null
	if cam:
		cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)).round() * shake_amt if shake_amt > 0.3 else Vector2.ZERO
	queue_redraw()


func _draw() -> void:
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
