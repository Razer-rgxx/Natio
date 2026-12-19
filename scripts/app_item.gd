class_name AppItem
extends UiBody
## 부품을 합쳐 만든 앱 (팝업 대검만 ad_strip.gd). 종류마다 scripts/apps/<id>.gd가 이 스크립트를 상속한다.
## 쓰는 법은 셋:
##   THROW  던져서 맞힌다 (광고창, 창)
##   PLACE  놓아두면 멈춘 자리에서 켜진다
##   RUN    더블클릭하면 바로 실행된다 (광고창에 던져 맞혀도 실행)
## 한 번 쓰면 없어진다. power = 부품을 하나 더 넣어 강화했으면 1.5

enum { THROW, PLACE, RUN }
const DOUBLE_CLICK := 0.4
const USE_TEXT := ["던지기", "놓아두기", "더블클릭"]

var kind := "virus"
var power := 1.0
var used := false
var spin := 0.0
var released_t := -1.0
var last_press := -10.0
var deployed := false        # PLACE: 켜졌다
var stuck_to = null          # 붙어 있는 대상 (바이러스·톱니)
var stuck_off := Vector2.ZERO


# --- 종류별 스크립트가 채우는 곳 ---

func use_type() -> int:
	return THROW


func app_size() -> Vector2:
	return Vector2(16, 16)


func app_color() -> Color:
	return Game.LINE


func _on_hit_boss(_boss) -> void:
	pass


func _on_hit_window(_w: PopupAd) -> void:
	pass


## 무엇이든 닿았다 (thrown = 방금 던졌나)
func _on_touch(_b: Node, _thrown: bool) -> void:
	pass


func _on_deploy() -> void:
	pass


func _on_run() -> void:
	pass


func _on_released() -> void:
	pass


func _app_process(_delta: float) -> void:
	pass


func _draw_app() -> void:
	pass


# --- 공통 ---

func _ready() -> void:
	setup(app_size(), Game.L_SMALL, 0.6, 0.25)
	add_to_group("app")
	priority = 2
	z_index = 7
	hold_speed = 1200.0
	color_main = app_color()
	boss_damage = 1   # hit_boss를 부르게만 (실제 효과는 종류마다)
	if use_type() == RUN:
		Game.show_hint("run", self, "lmb2", Vector2(0, -20), func(): return Game.stats.runs > 0, func(): return not used, 3)


func app_name() -> String:
	var r := Recipes.by_id(kind)
	return str(r.get("name", kind)) + (" +" if power > 1.0 else "")


func press(point: Vector2, button: int) -> int:
	if used or deployed or stuck_to != null:
		return 0
	if button == MOUSE_BUTTON_LEFT and use_type() == RUN:
		if Game.now - last_press < DOUBLE_CLICK:
			run()
			return 1
		last_press = Game.now
	var r := super(point, button)
	if r == 2:
		Sfx.play("grab", 0.0, 1.1)
	return r


func _on_release() -> void:
	released_t = 0.0
	_on_released()


## 실행 (더블클릭). 한 번만
func run() -> void:
	if used:
		return
	used = true
	disarm()
	held = false
	if is_instance_valid(Game.hand):
		Game.hand.let_go(self)
	Game.stats.runs += 1
	Sfx.play("click", 0.0, 1.25)
	if Game.fx:
		Game.fx.burst(global_position, app_color(), 12, 160.0)
		Game.fx.ring(global_position, 30.0, app_color())
	_on_run()
	if not is_queued_for_deletion():
		queue_free()


## 작업 관리자가 끝내 버림
func force_quit() -> void:
	if used:
		return
	used = true
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -14), "작업 끝냄", Game.RED)
	vanish()


func hit_boss(boss) -> void:
	if used or not is_armed():
		return
	match use_type():
		RUN:
			run()
		THROW:
			_on_hit_boss(boss)
		_:
			disarm()
			linear_velocity = (global_position - boss.global_position).normalized() * 160.0 + Vector2(0, -60)


func _on_body_entered(b: Node) -> void:
	if used or deployed or not is_instance_valid(b) or b.is_queued_for_deletion() or held:
		return
	# 부딪힘은 한 박자 뒤에 불려서 그땐 이미 튕겨 느려져 있다: 속도 말고 던진 시각으로 본다
	var thrown := Game.now - thrown_at < 1.5
	if use_type() == THROW and thrown and b is PopupAd and not b.crushed and stuck_to == null:
		_on_hit_window(b)
		if used or is_queued_for_deletion():
			return
	_on_touch(b, thrown)


## 붙는다 (바이러스·톱니): 맞은 자리 그대로 매달려 따라다닌다. 창보다 앞에 그린다
func stick(target: Node2D) -> void:
	disarm()
	stuck_to = target
	stuck_off = global_position - target.global_position
	z_index = 30
	freeze = true
	collision_layer = 0
	collision_mask = 0
	if is_instance_valid(Game.hand):
		Game.hand.let_go(self)


## 붙은 대상이 사라졌나
func stuck_gone() -> bool:
	var tgt = stuck_to
	return not is_instance_valid(tgt) or tgt.is_queued_for_deletion() or (tgt is PopupAd and tgt.crushed)


## PLACE: 그 자리에 선다 (못 집는다, 안 부딪힌다)
func plant(upright := true) -> void:
	freeze = true
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	if upright:
		rotation = 0.0
	if is_instance_valid(Game.hand):
		Game.hand.let_go(self)


func _physics_process(delta: float) -> void:
	super(delta)
	if is_queued_for_deletion():
		return
	spin += delta
	if released_t >= 0.0 and not held:
		released_t += delta
	if use_type() == PLACE and not deployed and not used and not held and released_t >= 0.0 \
			and (released_t > 1.0 or (released_t > 0.2 and linear_velocity.length() < 40.0)):
		deployed = true
		Sfx.play("drop", -2.0, 0.8)
		_on_deploy()
	if not is_queued_for_deletion():
		_app_process(delta)


# --- 그리기 ---

func _draw() -> void:
	_draw_app()
	# 이름과 쓰는 법: 손이 올라가 있거나 들고 있을 때
	var hovered: bool = is_instance_valid(Game.hand) and Game.hand.hover == self
	if (held or hovered) and stuck_to == null and not deployed and not used:
		draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
		var n := app_name()
		var top := -maxf(size.x, size.y) * 0.5 - 8.0
		Px.text_outline(self, Vector2(-Px.text_size(n, 10, Game.font_small).x * 0.5, top - 20.0), n, 10, Game.ACCENT, Game.font_small, Vector2(1, 1))
		var u: String = USE_TEXT[use_type()]
		Px.text_outline(self, Vector2(-Px.text_size(u, 10, Game.font_small).x * 0.5, top - 10.0), u, 10, Game.DIM, Game.font_small, Vector2(1, 1))
		draw_set_transform(Vector2.ZERO)


## 작은 앱 아이콘 바탕 (그림자 + 검은 테두리 + 색 판)
func icon_base(r: Rect2, col: Color, notch := 1.0) -> void:
	if stuck_to == null and not deployed:
		Px.notched(self, Rect2(r.position + shadow_off(2.0), r.size), notch, Px.SHADOW)
	Px.notched(self, r.grow(1.0), notch, Color(0.05, 0.04, 0.09))
	Px.notched(self, r, notch, col)
	draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2.0, 1)), Color(1, 1, 1, 0.3))


## 화면 기준 좌표로 그리기 시작 / 끝
func begin_screen() -> void:
	draw_set_transform_matrix(global_transform.affine_inverse())


func end_screen() -> void:
	draw_set_transform(Vector2.ZERO)
