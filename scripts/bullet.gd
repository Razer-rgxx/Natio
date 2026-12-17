extends Area3D
## 찻지피티가 쏘는 말풍선 탄. 똑바로 날아온다.
## 방어막으로 막으면 보스에게 반사되고, 염력으로 들고 있는 슬롭을 방패처럼 써서 막을 수도 있다.

const Fx := preload("res://scripts/fx.gd")
const SlopData := preload("res://scripts/slop_data.gd")

const LIFETIME := 7.0
const REFLECT_SPEED := 30.0

var category: int = Game.Cat.BULLET
var dead := false
var radius := 0.45
var hp := 1.0
var velocity := Vector3.ZERO
var reflected := false
var perfect := false
var age := 0.0
var start_pos := Vector3.ZERO
var text := ""
var visual: Node3D
var sprite: Sprite3D
var flash := 0.0


## add_child 전에 호출
func setup(from: Vector3, vel: Vector3, t: String) -> void:
	start_pos = from
	velocity = vel
	text = t


func _ready() -> void:
	add_to_group("slop")
	collision_layer = Game.LAYER_SLOP
	collision_mask = 0
	monitoring = false
	var col := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	col.shape = sh
	add_child(col)
	visual = Node3D.new()
	add_child(visual)
	sprite = SlopData.sprite(visual, "bubble", 0.95, true)
	var l := Fx.label(visual, text, 40, Color(0.17, 0.13, 0.12), Vector3(0, 0.62, 0), true)
	l.outline_size = 10
	l.outline_modulate = Color(1, 1, 1, 1)
	global_position = start_pos


func _physics_process(delta: float) -> void:
	if dead:
		return
	age += delta
	flash = maxf(0.0, flash - delta * 5.0)
	if reflected:
		_tick_reflected(delta)
		return
	global_position += velocity * delta
	var player = Game.player
	if player != null and Game.is_playing():
		# 염력으로 들고 있는 슬롭에 맞으면 막힌다
		if player.caster.blocks(global_position, radius):
			Fx.burst_at(Game.world, global_position, Color(0.8, 0.7, 1.0), 8, 4.0)
			Sfx.play("pop", -6.0, 1.2, global_position)
			_pop(false)
			return
		var res: int = player.caster.shield_check(global_position)
		if res > 0:
			reflect(res == 2)
			return
		if global_position.distance_to(player.chest_position()) < radius + 0.45:
			player.take_hit("말풍선 탄에 맞았다!", Game.SPAM_BULLET)
			_pop(false)
			return
	if age > LIFETIME or global_position.y < -0.5:
		_pop(false)


func _tick_reflected(delta: float) -> void:
	var boss = Game.boss
	if boss == null or boss.dead:
		_pop(false)
		return
	var to: Vector3 = boss.core_position() - global_position
	var d := to.length()
	if d < 2.5 or boss.is_point_near(global_position, 0.5):
		var dmg := 2.0
		if perfect:
			dmg *= 2.0 * (2.0 if Game.up("shield") > 0 else 1.0)
		boss.take_damage(dmg, "reflect")
		_pop(false)
		return
	global_position += to / d * REFLECT_SPEED * delta
	visual.rotation.z += delta * 15.0


func reflect(is_perfect: bool) -> void:
	if dead or reflected:
		return
	reflected = true
	perfect = is_perfect
	Game.reflects += 1
	if is_perfect:
		Game.add_gauge(5.0)
		Fx.float_text(Game.world, global_position, "퍼펙트 반사!", Color(0.5, 0.9, 1.0), 56)
	else:
		Fx.float_text(Game.world, global_position, "반사!", Color(0.6, 0.8, 1.0), 44)
	Fx.burst_at(Game.world, global_position, Color(0.5, 0.8, 1.0), 10, 5.0)
	Sfx.play("pop", -2.0 if is_perfect else -5.0, 1.5 if is_perfect else 1.2)
	sprite.modulate = Color(0.6, 0.9, 1.6)
	if Game.player != null:
		Game.player.add_shake(0.15)


func take_damage(amount: float, _source: String) -> void:
	if dead or reflected:
		return
	hp -= amount
	if hp <= 0.0:
		_pop(true)


## 폭발에 휘말리면 그냥 터진다
func push(_impulse: Vector3) -> void:
	take_damage(1.0, "push")


func reveal(_duration: float) -> bool:
	return false


func vanish() -> void:
	_pop(false)


func _pop(scored: bool) -> void:
	if dead:
		return
	dead = true
	Fx.shatter(Game.world, global_position, Color(0.95, 0.95, 1.0), 0.3)
	if scored:
		var gained := Game.on_bullet_popped()
		Sfx.play("pop", -8.0, 1.0, global_position)
		Fx.float_text(Game.world, global_position, "+%d" % gained, Color(1, 1, 1), 36)
	queue_free()
