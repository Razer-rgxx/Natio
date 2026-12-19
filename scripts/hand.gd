extends Node2D
## 마우스 손. 화면 위 UI를 잡고, 끌고, 던진다. 한 번에 하나만 든다.
##   좌클릭 누름  = 잡기 (버튼·X면 누르기). 누른 채로 휘두르면 스치는 숫자·조각을 낚아챈다
##   좌클릭 뗌    = 놓기. 마우스를 빨리 움직이며 떼면 그 속도로 던진다
##   우클릭       = 숫자 글자 뜯기 / 들고 있으면 90도 돌리기
##   휠           = 들고 있는 것 조금씩 돌리기
##   사람이 팝업 조각 검을 쥐고 있는 동안은 좌클릭 = 커서 쪽으로 베기 (잡기 대신)

const PICK_RADIUS := 7.0
const SWEEP_RADIUS := 6.0

var mouse := Vector2.ZERO
var mouse_vel := Vector2.ZERO
var last_mouse := Vector2.ZERO
var holding = null
var left_down := false
var hover = null
var test_mouse = null   # 자동 테스트용: Vector2를 넣으면 진짜 마우스 대신 쓴다
var fling_t := 0.0      # 방금 던졌다 (커서에 바람 줄)


func _ready() -> void:
	mouse = _mouse()
	last_mouse = mouse


func active() -> bool:
	return (Game.state == Game.State.PLAYING or Game.state == Game.State.DYING or Game.state == Game.State.TITLE) \
		and not get_tree().paused


func _mouse() -> Vector2:
	return test_mouse if test_mouse != null else get_global_mouse_position()


func _physics_process(delta: float) -> void:
	mouse = _mouse()
	var v := (mouse - last_mouse) / maxf(delta, 0.001)
	mouse_vel = mouse_vel.lerp(v, 0.5)
	last_mouse = mouse
	if holding != null and (not is_instance_valid(holding) or not holding.is_inside_tree()):
		holding = null
	if holding != null:
		if not active():
			drop()
		else:
			holding.hold_to(mouse, delta)
	elif left_down and active():
		_sweep_catch()
	hover = null
	var blade := _blade_on()
	if holding == null and active() and not blade:
		var t := targets_at(mouse, 0.0)
		if t.is_empty():
			t = targets_at(mouse, PICK_RADIUS)
		hover = t[0] if not t.is_empty() else null
	fling_t = maxf(0.0, fling_t - delta)
	var cur = Game.main.cursor if Game.main else null
	if cur:
		var sh := "arrow"
		if blade and holding == null:
			sh = "blade"
		elif holding != null:
			sh = "closed"
		elif hover != null and hover.has_method("is_button_at") and hover.is_button_at(mouse):
			sh = "point"
		elif fling_t > 0.0:
			sh = "fling"
		elif hover != null:
			sh = "open"
		cur.shape = sh
		cur.vel = mouse_vel


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	mouse = _mouse()
	if mb.button_index == MOUSE_BUTTON_LEFT:
		left_down = mb.pressed
		if mb.pressed:
			if active() and holding == null:
				if _blade_on():
					left_down = false   # 베는 중엔 누른 채 휘둘러 낚아채기 안 함
					Game.player.swing_at(mouse)
				else:
					press_at(mouse, MOUSE_BUTTON_LEFT)
		else:
			drop()
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		if holding != null:
			if holding.has_method("turn"):
				holding.turn(PI * 0.5)
		elif active():
			press_at(mouse, MOUSE_BUTTON_RIGHT)
	elif (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and mb.pressed:
		if holding != null and holding.has_method("turn"):
			holding.turn(PI / 8.0 * (1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0))


## 이 점에 있는 것을 누른다. 잡았으면 true
func press_at(point: Vector2, button: int) -> bool:
	var t := targets_at(point, 0.0)
	if t.is_empty():
		t = targets_at(point, PICK_RADIUS)
	for o in t:
		var r: int = o.press(point, button)
		if r == 2:
			holding = o
			return true
		if r == 1:
			return false
	return false


## 들고 있던 걸 다른 걸로 바꿔 든다 (광고 체력바를 찢으면 찢긴 조각을 든 채가 된다)
func hold(o, point: Vector2) -> void:
	holding = o
	if o.has_method("grab"):
		o.grab(point)


## 사람이 팝업 조각 검을 쥐고 있나
func _blade_on() -> bool:
	return is_instance_valid(Game.player) and Game.player.has_method("has_blade") and Game.player.has_blade()


## 들고 있던 게 사라진다 (팝업 조각을 사람이 받아 쥠). 던지지 않고 그냥 손을 비운다
func let_go(o) -> void:
	if holding == o:
		holding = null
	left_down = false


func drop() -> void:
	if holding != null and is_instance_valid(holding):
		var v := mouse_vel
		var o = holding
		o.release(v)
		if v.length() > Game.THROW_MIN and o is UiBody:
			Sfx.play("throw", -2.0, clampf(v.length() / 600.0, 0.8, 1.3))
			fling_t = 0.25
			if Game.copy_t > 0.0 and Game.copy_n > 0:
				paste(o, v)
	holding = null


## 복사 붙여넣기: 방금 던진 것과 똑같은 게 조금씩 다른 방향으로 같이 날아간다. 복사가 안 되는 건 그대로 둔다
func paste(o: UiBody, v: Vector2) -> int:
	var made := 0
	var angs := [0.22, -0.22, 0.44]
	for i in Game.copy_n:
		var c := clone_of(o)
		if c == null:
			break
		c.position = o.global_position + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		c.rotation = o.rotation
		Game.main.spawn(c)
		c.linear_velocity = v.limit_length(Game.THROW_MAX).rotated(angs[i % angs.size()])
		c.thrown_at = Game.now
		if c is PopupAd:
			c._fall()
			c.open_k = 1.0
		made += 1
	if made > 0:
		Game.copy_t = 0.0
		Game.copy_n = 0
		Sfx.play("snap", -2.0, 1.5)
		if Game.fx:
			Game.fx.float_text(o.global_position + Vector2(0, -22), "Ctrl+V ×%d" % made, Game.ACCENT, true)
	return made


## 복사본을 만든다 (안 되는 것이면 null)
static func clone_of(o: UiBody) -> UiBody:
	if o is DmgNumber:
		var n := DmgNumber.make(o.text, DmgNumber.MINE, o.big)
		return n
	if o is Part:
		var pp := Part.make(o.kind, Vector2.ZERO)
		pp.fresh = 0.0
		return pp
	if o is AppItem:
		return Recipes.make(o.kind, o.power)
	if o is AdStrip:
		var s := AdStrip.new()
		s.uses = o.uses
		return s
	if o is PopupAd:
		var w := PopupAd.new()
		w.kind = o.kind
		w.floating = false
		return w
	return null


## 누른 채로 휘두르면 스치는 숫자·조각·글자를 낚아챈다
func _sweep_catch() -> void:
	for o in targets_at(mouse, SWEEP_RADIUS, Game.L_SMALL | Game.L_SOLID):
		var ok: bool = (o is DmgNumber and not o.heavy()) or o is HpPiece or (o is Letter and o.is_over)
		if not ok:
			continue
		if o.press(mouse, MOUSE_BUTTON_LEFT) == 2:
			holding = o
			return


## 이 점(반지름 안)에 있는, 누를 수 있는 것들. 먼저 잡혀야 하는 순서로
func targets_at(point: Vector2, radius: float, mask := Game.L_SOLID | Game.L_SMALL | Game.L_POINTER) -> Array:
	var space := get_world_2d().direct_space_state
	var res: Array[Dictionary]
	if radius <= 0.0:
		var q := PhysicsPointQueryParameters2D.new()
		q.position = point
		q.collision_mask = mask
		q.collide_with_areas = true
		res = space.intersect_point(q, 24)
	else:
		var q := PhysicsShapeQueryParameters2D.new()
		var c := CircleShape2D.new()
		c.radius = radius
		q.shape = c
		q.transform = Transform2D(0.0, point)
		q.collision_mask = mask
		q.collide_with_areas = true
		res = space.intersect_shape(q, 24)
	var out: Array = []
	for r in res:
		var o = r.collider
		if o == null:
			continue
		if o.has_meta("press_target"):
			o = o.get_meta("press_target")
		if is_instance_valid(o) and o.has_method("press") and not out.has(o):
			out.append(o)
	out.sort_custom(func(a, b):
		var pa: int = a.get("priority") if a.get("priority") != null else 0
		var pb: int = b.get("priority") if b.get("priority") != null else 0
		if pa != pb:
			return pa > pb
		if a.z_index != b.z_index:
			return a.z_index > b.z_index
		return a.global_position.distance_squared_to(point) < b.global_position.distance_squared_to(point))
	return out
