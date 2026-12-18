class_name CoolBar
extends AnimatableBody2D
## 대시 쿨타임 막대. 대시가 끝난 자리 발밑에 생겨서 차오르는 동안 위에서 밟을 수 있다 (공중 발판).
## 다 차면 사라지고 대시를 다시 쓸 수 있다. 마우스로 잡아서 옮기면 올라탄 채로 같이 움직인다.

const SIZE := Vector2(36, 6)
const LIFT_SPEED := 200.0
const SEGS := 6

var t := 0.0
var player: Node
var held := false
var grab_off := Vector2.ZERO
var priority := 1


func _ready() -> void:
	collision_layer = Game.L_SOLID
	collision_mask = 0
	sync_to_physics = true
	z_index = 2
	var cs := CollisionShape2D.new()
	var s := RectangleShape2D.new()
	s.size = SIZE
	cs.shape = s
	cs.one_way_collision = true
	cs.one_way_collision_margin = 3.0
	add_child(cs)


func _physics_process(delta: float) -> void:
	t += delta
	if t >= Game.DASH_CD:
		_done()
	queue_redraw()


func _done() -> void:
	if is_instance_valid(player):
		player.dash_ready = true
	if Game.fx:
		Game.fx.burst(global_position, Game.BLUE, 6, 60.0)
	Sfx.play("ready", -8.0)
	queue_free()


func press(point: Vector2, button: int) -> int:
	if button != MOUSE_BUTTON_LEFT:
		return 0
	held = true
	grab_off = global_position - point
	Sfx.play("grab", -4.0)
	return 2


func hold_to(mouse: Vector2, delta: float) -> void:
	var target := mouse + grab_off
	target.x = clampf(target.x, SIZE.x * 0.5, Game.W - SIZE.x * 0.5)
	target.y = clampf(target.y, 40.0, Game.floor_y - 4.0)
	global_position = global_position.move_toward(target, LIFT_SPEED * delta)


func release(_vel: Vector2) -> void:
	held = false


func _draw() -> void:
	var r := Rect2(-SIZE * 0.5, SIZE)
	Px.frame(self, r, Game.BLUE, Color(0, 0, 0, 0.85), 1.0, Vector2(1, 1))
	var k := clampf(t / Game.DASH_CD, 0.0, 1.0)
	var w := (SIZE.x - 2.0 - (SEGS - 1)) / SEGS
	for i in SEGS:
		var on := float(i) + 0.5 < k * SEGS
		draw_rect(Rect2(r.position.x + 1.0 + i * (w + 1.0), r.position.y + 1.0, w, SIZE.y - 2.0), Game.BLUE if on else Color(1, 1, 1, 0.1))
