class_name BossBar
extends Node2D
## 위 가운데 광고 체력바. 빨간 칸의 오른쪽 끝을 잡고 잡아당기면 한 토막이 찢겨 나간다 (그만큼 데미지).
## 찢긴 토막(BossPiece)은 손에 들린 채로 나온다. 광고창에 닿으면 도로 붙어서 회복되니 멀리 버려야 한다.
## 한 번 찢으면 잠깐 못 찢는다 (끝이 회색).

const X0 := 216.0
const WIDTH := 208.0
const Y := 8.0
const HGT := 10.0
const RIP_DIST := 44.0

var tear_cd := 0.0
var tearing := false
var pull := Vector2.ZERO
var shown := float(Game.BOSS_HP)
var priority := 8
var area: Area2D


func _ready() -> void:
	z_index = 3
	area = Area2D.new()
	area.collision_layer = Game.L_POINTER
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape2D.new()
	var s := RectangleShape2D.new()
	s.size = Vector2(14, 18)
	cs.shape = s
	area.add_child(cs)
	area.set_meta("press_target", self)
	add_child(area)


func fill_end() -> Vector2:
	var k := float(Game.boss_hp) / Game.BOSS_HP
	return Vector2(X0 + 2.0 + (WIDTH - 4.0) * k, Y + HGT * 0.5)


func can_tear() -> bool:
	return tear_cd <= 0.0 and Game.boss_hp > 0 and Game.state == Game.State.PLAYING \
		and is_instance_valid(Game.boss) and Game.boss.is_open()


func _physics_process(delta: float) -> void:
	tear_cd = maxf(0.0, tear_cd - delta)
	area.position = fill_end()
	shown = move_toward(shown, Game.boss_hp, 260.0 * delta)
	queue_redraw()


func press(point: Vector2, button: int) -> int:
	if button != MOUSE_BUTTON_LEFT or not can_tear():
		return 0
	tearing = true
	pull = point
	Sfx.play("grab", -2.0, 0.8)
	return 2


func hold_to(mouse: Vector2, _delta: float) -> void:
	pull = mouse
	if not can_tear():
		tearing = false
		Game.hand.holding = null
		return
	if (mouse - fill_end()).length() > RIP_DIST:
		_rip(mouse)


func release(_vel: Vector2) -> void:
	tearing = false


func _rip(mouse: Vector2) -> void:
	tearing = false
	tear_cd = Game.TEAR_COOLDOWN
	Game.stats.tears += 1
	Sfx.play("tear")
	var at := fill_end()
	Game.boss.take_hit(Game.TEAR_DMG, at + Vector2(0, 14), 10.0)
	var piece := BossPiece.make(Game.TEAR_DMG)
	piece.position = mouse
	Game.main.spawn(piece)
	Game.hand.hold(piece, mouse)
	if Game.fx:
		Game.fx.burst(at, Game.RED, 10, 120.0)


func _draw() -> void:
	var r := Rect2(X0, Y, WIDTH, HGT)
	var name_size := Px.text_size("광고.exe", 10, Game.font_small)
	Px.text(self, Vector2(X0 - 5.0 - name_size.x, Y - 1.0), "광고.exe", 10, Game.TEXT, Game.font_small, Vector2(1, 1))
	Px.frame(self, r, Game.LINE, Color(0, 0, 0, 0.85), 2.0, Vector2(2, 2))
	var inner := r.grow(-2.0)
	var end := fill_end()
	# 방금 깎인 만큼 노랗게 남았다가 줄어든다
	var shown_x := inner.position.x + inner.size.x * shown / Game.BOSS_HP
	if shown_x > end.x:
		draw_rect(Rect2(end.x, inner.position.y, shown_x - end.x, inner.size.y), Game.ACCENT)
	draw_rect(Rect2(inner.position.x, inner.position.y, end.x - inner.position.x, inner.size.y), Game.RED)
	for i in range(1, 10):
		var x := inner.position.x + inner.size.x * i / 10.0
		if x < end.x:
			draw_rect(Rect2(x, inner.position.y + 1.0, 1, inner.size.y - 2.0), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(inner.position.x, inner.position.y, end.x - inner.position.x, 1), Color(1, 1, 1, 0.3))
	if Game.boss_hp <= 0:
		return
	# 잡을 수 있는 끝
	var hovered: bool = Game.hand != null and is_instance_valid(Game.hand) and Game.hand.hover == self
	var tip := Color(0.5, 0.5, 0.55) if not can_tear() else (Game.TEXT if hovered or int(Game.now * 3.0) % 2 == 0 else Game.RED)
	draw_rect(Rect2(end.x - 2.0, inner.position.y - 2.0, 3, inner.size.y + 4.0), tip)
	if tearing:
		var d := pull - end
		var k := clampf(d.length() / RIP_DIST, 0.0, 1.0)
		var w := lerpf(5.0, 1.0, k)
		draw_line(end, end + d * 0.5, Game.RED, w)
		draw_line(end + d * 0.5, pull, Game.RED, maxf(1.0, w - 1.0))
