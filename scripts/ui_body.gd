class_name UiBody
extends RigidBody2D
## 화면 위 UI 하나. 전부 물리 물체라서 마우스(손)로 잡고, 끌고, 던질 수 있다.
## 잡기 / 던지기 / HUD 자리로 돌아가기 / 수명 / 부서지기는 여기서 하고,
## 모양과 특별한 반응은 상속한 스크립트(숫자, 체력바, 일시정지 창 ...)에서 한다.
##
## 손(hand.gd)과 주고받는 함수:
##   press(점, 버튼) -> 0 무시 / 1 눌렀음(클릭으로 끝) / 2 잡았음(이제부터 hold_to)
##   hold_to(마우스, delta)  잡고 있는 동안 매 물리 프레임
##   turn(각도)              우클릭·휠로 돌리기
##   release(마우스 속도)     놓기 = 던지기

var size := Vector2(40, 16)
var shape: RectangleShape2D
var held := false
var grab_local := Vector2.ZERO
var target_angle := 0.0
var hold_speed := 900.0          # 마우스를 따라가는 최고 속도 (무거울수록 느리게)
var thrown_at := -10.0
var dock = null                  # Vector2: HUD 자리. null이면 자리가 없다
var dock_angle := 0.0
var docked := false
var returning := false
var return_after := -1.0         # 놓고 가만히 이만큼 지나면 자리로 돌아간다 (음수면 안 돌아감)
var idle := 0.0
var life := -1.0                 # 남은 수명 (음수면 영원히)
var boss_damage := 0             # 던져서 광고창에 맞히면 들어가는 데미지
var boss_stagger := 0.0
var priority := 0                # 겹쳐 있을 때 먼저 잡히는 순서 (클수록 먼저)
var prev_vel := Vector2.ZERO     # 바로 전 물리 프레임 속도 (부딪히기 직전 세기)
var color_main := Game.LINE      # 부서질 때 파편 색
var last_touch := -10.0          # 손이 마지막으로 만진 시각


func setup(sz: Vector2, layer: int, m := 1.0, bounce := 0.2) -> void:
	add_to_group("ui_body")
	size = sz
	shape = RectangleShape2D.new()
	shape.size = sz
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	collision_layer = layer
	collision_mask = Game.UI_MASK
	mass = m
	contact_monitor = true
	max_contacts_reported = 4
	continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	angular_damp = 1.0
	var pm := PhysicsMaterial.new()
	pm.bounce = bounce
	pm.friction = 0.7
	physics_material_override = pm
	# 물리 계산 도중에는 물체를 만들거나 얼릴 수 없어서, 부딪힘 처리는 한 박자 뒤에
	body_entered.connect(_on_body_entered, CONNECT_DEFERRED)


func set_size(sz: Vector2) -> void:
	size = sz
	shape.size = sz
	queue_redraw()


func rect() -> Rect2:
	return Rect2(-size * 0.5, size)


## 돌아가 있어도 그림자는 화면 기준 오른쪽 아래로
func shadow_off(d := 2.0) -> Vector2:
	return Vector2(d, d).rotated(-global_rotation)


# --- HUD 자리 ---

func dock_to(pos: Vector2, ang := 0.0) -> void:
	dock = pos
	dock_angle = ang
	_set_docked(true)


func _set_docked(on: bool) -> void:
	docked = on
	returning = false
	freeze = on
	if on:
		global_position = dock
		rotation = dock_angle
		linear_velocity = Vector2.ZERO
		angular_velocity = 0.0


func start_return() -> void:
	if dock == null or held:
		return
	returning = true
	idle = 0.0
	freeze = true


# --- 손 ---

func press(point: Vector2, button: int) -> int:
	if button == MOUSE_BUTTON_LEFT:
		grab(point)
		return 2
	return 0


func grab(point: Vector2) -> void:
	held = true
	if docked or returning:
		docked = false
		returning = false
	freeze = false
	sleeping = false
	grab_local = to_local(point)
	target_angle = rotation
	idle = 0.0
	last_touch = Game.now
	_on_grab()


func hold_to(mouse: Vector2, delta: float) -> void:
	var p := to_global(grab_local)
	var v := (mouse - p) / maxf(delta, 0.001) * 0.45
	linear_velocity = v.limit_length(hold_speed)
	var da := wrapf(target_angle - rotation, -PI, PI)
	angular_velocity = clampf(da * 16.0, -24.0, 24.0)
	last_touch = Game.now


func turn(step: float) -> void:
	target_angle += step


func release(vel: Vector2) -> void:
	held = false
	idle = 0.0
	last_touch = Game.now
	var v := vel.limit_length(minf(Game.THROW_MAX, hold_speed * 1.15))
	linear_velocity = v
	if v.length() > Game.THROW_MIN:
		thrown_at = Game.now
	_on_release()


func is_armed() -> bool:
	return not held and Game.now - thrown_at < Game.ARMED_TIME and linear_velocity.length() > 90.0


func disarm() -> void:
	thrown_at = -10.0


## 플레이어가 대시로 들이받음
func kick(dir: Vector2) -> void:
	if docked or returning:
		return
	sleeping = false
	linear_velocity = dir * 320.0
	thrown_at = Game.now


## 광고창 판정 상자에 들어와 있음 (boss.gd가 매 프레임 부른다)
func hit_boss(boss) -> void:
	if boss_damage <= 0 or not is_armed():
		return
	disarm()
	boss.take_hit(boss_damage, global_position, boss_stagger)
	_after_boss_hit(boss)


func _after_boss_hit(boss) -> void:
	linear_velocity = (global_position - boss.global_position).normalized() * 220.0 + Vector2(0, -80)


# --- 상속해서 쓰는 곳 ---

func _on_grab() -> void:
	pass


func _on_release() -> void:
	pass


func _on_body_entered(_b: Node) -> void:
	pass


# --- 매 프레임 ---

func _physics_process(delta: float) -> void:
	if returning:
		var d: Vector2 = dock - global_position
		var step := 560.0 * delta
		if d.length() <= step:
			_set_docked(true)
		else:
			global_position += d.normalized() * step
			rotation = lerp_angle(rotation, dock_angle, 0.25)
	elif not held and not docked and dock != null and return_after >= 0.0:
		idle += delta
		if idle >= return_after:
			start_return()
	# 쿵: 빠르게 떨어지다가 뭔가에 걸려 확 멈췄다
	if not held and not docked and not freeze and prev_vel.y > 180.0 \
			and prev_vel.y - linear_velocity.y > prev_vel.y * 0.5 and get_contact_count() > 0:
		_landed(prev_vel.y)
	prev_vel = linear_velocity


## 떨어져서 부딪힘. 바닥이면 작업 표시줄이 눌리고 먼지가 난다. 무거울수록 크게
func _landed(speed: float) -> void:
	var power := mass * speed / 100.0
	var half_h := (absf(cos(rotation)) * size.y + absf(sin(rotation)) * size.x) * 0.5
	var bottom := global_position.y + half_h
	if Game.fx and bottom > Game.floor_y - 8.0:
		var half_w := (absf(cos(rotation)) * size.x + absf(sin(rotation)) * size.y) * 0.5
		Game.fx.impact(Vector2(global_position.x, bottom), half_w * 2.0, power)
	elif power > 2.5:
		Sfx.play("thud", -12.0, 1.3)


func _process(delta: float) -> void:
	if life >= 0.0 and not held:
		life -= delta
		if life <= 0.0:
			vanish()
			return
		visible = life > 2.0 or int(life * 8.0) % 2 == 0
	queue_redraw()


func vanish() -> void:
	if Game.fx:
		Game.fx.burst(global_position, color_main, 6, 60.0)
	queue_free()


func shatter(n := 14) -> void:
	if Game.fx:
		Game.fx.burst(global_position, color_main, n / 2, 160.0, 2.0)
		Game.fx.debris(global_position, color_main, n, 170.0)
	Sfx.play("crunch", -2.0)
	Game.hitstop(0.035, 0.05)
	queue_free()
