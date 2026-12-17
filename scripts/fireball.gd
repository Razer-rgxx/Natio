extends Node3D
## 충전형 불덩이. 무언가에 닿거나 수명이 다하면 범위 폭발한다.
## 폭발은 슬롭을 날려 보내고(넉백), 날아간 슬롭끼리 부딪혀 연쇄로 부서진다.
## 사람이 만든 진짜도 같이 날아가니 조심 (더미 속 흰 빛줄기 = 사진).

const Fx := preload("res://scripts/fx.gd")

const COLOR := Color(1.0, 0.45, 0.1)

var velocity := Vector3.ZERO
var charge := 0.0
var radius := 3.0
var life := 4.0
var start_pos := Vector3.ZERO
var exploded := false
var exclude: Array[RID] = []
var light: OmniLight3D


## add_child 전에 호출
func setup(start: Vector3, dir: Vector3, c: float, skip: Array[RID] = []) -> void:
	start_pos = start
	charge = c
	velocity = dir * lerpf(32.0, 24.0, c)
	radius = lerpf(2.5, 6.0, c) * (1.0 + 0.4 * Game.up("blast"))
	exclude = skip


func _ready() -> void:
	global_position = start_pos
	var size := lerpf(0.18, 0.45, charge)
	Fx.mesh(self, Fx.sphere(size), Fx.mat(Color(1.0, 0.85, 0.4), 6.0, true))
	Fx.mesh(self, Fx.sphere(size * 1.6), Fx.mat(COLOR, 3.0, true, 0.45))
	light = OmniLight3D.new()
	light.light_color = COLOR
	light.light_energy = 3.0
	light.omni_range = 4.0 + charge * 3.0
	add_child(light)
	# 꼬리 불꽃
	var trail := CPUParticles3D.new()
	trail.amount = 24
	trail.lifetime = 0.35
	trail.local_coords = false
	trail.mesh = Fx.sphere(size * 0.5)
	trail.material_override = Fx.mat(COLOR, 3.0, true, 0.7)
	trail.direction = Vector3.UP
	trail.spread = 180.0
	trail.initial_velocity_min = 0.2
	trail.initial_velocity_max = 1.0
	trail.gravity = Vector3(0, 1.5, 0)
	trail.scale_amount_min = 0.4
	trail.scale_amount_max = 1.0
	add_child(trail)
	trail.emitting = true


func _physics_process(delta: float) -> void:
	if exploded:
		return
	life -= delta
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD | Game.LAYER_SLOP | Game.LAYER_BOSS, exclude)
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_explode(hit["position"])
		return
	global_position = to
	if life <= 0.0 or global_position.y < -1.0:
		_explode(global_position)


func _explode(pos: Vector3) -> void:
	exploded = true
	Fx.explosion(Game.world, pos, radius, COLOR)
	if Game.player != null:
		var d: float = Game.player.global_position.distance_to(pos)
		Game.player.add_shake(clampf(1.0 - d / 30.0, 0.0, 1.0) * (0.3 + charge * 0.6))
	Sfx.play("boom", lerpf(-6.0, 0.0, charge), lerpf(1.15, 0.85, charge))
	Game.blast(pos, radius, lerpf(2.0, 4.0, charge), lerpf(9.0, 16.0, charge), "fire")
	if Game.boss != null and Game.boss.is_point_near(pos, radius):
		Game.boss.take_damage(lerpf(3.0, 10.0, charge), "fire")
	queue_free()
