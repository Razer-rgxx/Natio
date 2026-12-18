class_name Letter
extends UiBody
## 죽으면 떨어지는 GAME OVER 글자. 전부 잡고 던질 수 있는 물체다.
## O V E R 네 글자를 바닥에 닿기 전에 다 부수면 피 1로 살아난다.
## 부수는 법: 대시로 들이받기, 세게 던져서 어디든 부딪히기. 살살 바닥에 닿으면 그대로 GAME OVER.
## 시작 화면의 제목 글자도 이걸로 만든다 (logo): 건드리기 전까지 그 자리에 떠 있다.

const BREAK_SPEED := 240.0

var ch := "G"
var is_over := false
var fall := 1.0
var broken := false
var landed := false
var fsize := 24
var logo := false
var floating := false


static func make(c: String, over: bool, fall_mult: float) -> Letter:
	var l := Letter.new()
	l.ch = c
	l.is_over = over
	l.fall = fall_mult
	return l


static func make_logo(c: String, col: Color) -> Letter:
	var l := Letter.new()
	l.ch = c
	l.logo = true
	l.fsize = 36
	l.color_main = col
	return l


func _ready() -> void:
	var s := Px.text_size(ch, fsize, Game.font_bold)
	setup(Vector2(s.x + 2.0, fsize - 2.0), Game.L_SOLID, 1.0 if not logo else 1.6, 0.1)
	priority = 4
	z_index = 8
	hold_speed = 1000.0
	if logo:
		floating = true
		gravity_scale = 0.0
		linear_damp = 6.0
		angular_damp = 8.0
		return
	color_main = Game.RED
	if is_over:
		gravity_scale = 0.16 * fall
		linear_damp = 1.2
		angular_velocity = randf_range(-1.0, 1.0)
	else:
		gravity_scale = 0.6
		linear_damp = 0.2
		boss_damage = 5
		boss_stagger = 5.0


func _physics_process(delta: float) -> void:
	super(delta)
	if floating and (held or linear_velocity.length() > 60.0):
		floating = false
		gravity_scale = 0.7
		linear_damp = 0.2
		angular_damp = 1.0
	elif floating:
		angular_velocity = -rotation * 3.0


func _on_grab() -> void:
	linear_damp = 0.1
	Sfx.play("grab")


func _on_body_entered(b: Node) -> void:
	if not is_instance_valid(b) or not is_inside_tree() or broken or landed:
		return
	if not is_over or Game.state != Game.State.DYING:
		return
	if prev_vel.length() > BREAK_SPEED:
		_break()
	elif b.is_in_group("floor"):
		landed = true
		color_main = Color(0.6, 0.15, 0.12)
		Sfx.play("drop", 0.0, 0.6)
		Game.over_landed()


func kick(dir: Vector2) -> void:
	if is_over and Game.state == Game.State.DYING and not landed:
		_break()
		return
	super(dir)


func _break() -> void:
	broken = true
	if Game.fx:
		Game.fx.burst(global_position, Game.RED, 10, 180.0, 2.0)
		Game.fx.debris(global_position, Game.RED, 12, 180.0)
		Game.fx.burst(global_position, Game.ACCENT, 6, 120.0)
	Sfx.play("crunch")
	Game.hitstop(0.05, 0.1)
	Game.over_broken()
	queue_free()


func _draw() -> void:
	var col := color_main
	if is_over and not landed and Game.state == Game.State.DYING and int(Game.now * 6.0) % 2 == 0:
		col = Color(1.0, 0.5, 0.45)
	var top := -size.y * 0.5 - (1.0 if fsize <= 24 else 3.0)
	Px.text_outline(self, Vector2(-size.x * 0.5 + 1.0, top), ch, fsize, col, Game.font_bold, shadow_off(2.0 if fsize <= 24 else 3.0))
