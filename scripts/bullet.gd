class_name Bullet
extends RigidBody2D
## 광고창이 쏘는 알림 ("!"). 몸에 맞으면 빨간 숫자가 튀어나온다.
## 체력바·일시정지 창처럼 막을 수 있는 UI에 맞으면 튕겨 나가 노래지고, 그대로 광고창에 맞으면 조금 들어간다.
## 다른 UI(팝업, 글자)나 벽에 맞으면 그냥 터진다.
## 알림 센터의 알림 카드도 이것 (크기와 글자만 다르다). 알림 포탑이 쏘는 건 처음부터 튕긴 총알(노랑).

const SIZE := Vector2(10, 10)
const REFLECT_DMG := 4

var dmg := 8
var reflected := false
var life := 4.0
var size := SIZE
var label := "!"
var reflect_dmg := REFLECT_DMG   # 튕긴 채로 광고창에 맞으면


func _ready() -> void:
	collision_layer = Game.L_BULLET
	collision_mask = Game.L_WORLD | Game.L_SOLID
	gravity_scale = 0.0
	lock_rotation = true
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	mass = 0.2
	contact_monitor = true
	max_contacts_reported = 2
	continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	var pm := PhysicsMaterial.new()
	pm.bounce = 1.0
	pm.friction = 0.0
	physics_material_override = pm
	var cs := CollisionShape2D.new()
	var s := RectangleShape2D.new()
	s.size = size
	cs.shape = s
	add_child(cs)
	z_index = 5
	add_to_group("bullet")
	body_entered.connect(_on_hit, CONNECT_DEFERRED)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		pop()


func _on_hit(b: Node) -> void:
	if not is_instance_valid(b) or not is_inside_tree():
		return
	if not reflected and b.has_method("block_hit"):
		b.block_hit(dmg, global_position, "bullet")
		reflected = true
		life = 1.6
		queue_redraw()
		return
	pop()


func pop() -> void:
	if not is_inside_tree():
		return
	if Game.fx:
		Game.fx.burst(global_position, Game.ACCENT if reflected else Game.PINK, 5, 70.0)
	Sfx.play("pop", -6.0)
	queue_free()


## 튕겨 낸다: 노래지고 광고창 쪽으로 (방화벽, 백신 ...)
func bounce_to_boss(speed := 260.0) -> void:
	if reflected:
		return
	reflected = true
	life = 2.0
	var b = Game.boss
	var to: Vector2 = b.global_position if is_instance_valid(b) else Vector2(Game.W * 0.5, 0)
	linear_velocity = (to - global_position).normalized() * speed
	queue_redraw()


func _draw() -> void:
	var r := Rect2(-size * 0.5, size)
	var line := Game.ACCENT if reflected else Game.PINK
	Px.frame(self, r, line, Game.BG, 1.0, Vector2(1, 1))
	Px.text_center(self, Vector2(0, 0), label, 10, line, Game.font_small)
