extends Node3D
## 찢어진 그림 조각. 슬롭이 부서지면 자기 그림이 4조각으로 찢어져 날아가고, 바닥에 떨어져 잠깐 남는다.
## 수십 장이 한꺼번에 터져도 버티게 조각 노드를 미리 만들어 두고 돌려 쓴다. main.gd가 하나 만든다.

const SlopData := preload("res://scripts/slop_data.gd")

const POOL := 240
const GRAVITY := 16.0
const LIFE := 1.6

var nodes: Array[MeshInstance3D] = []
var vel: Array[Vector3] = []
var spin: Array[Vector3] = []
var life: PackedFloat32Array
var base_scale: PackedFloat32Array
var next := 0


func _ready() -> void:
	life.resize(POOL)
	base_scale.resize(POOL)
	for i in POOL:
		var m := MeshInstance3D.new()
		m.visible = false
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		nodes.append(m)
		vel.append(Vector3.ZERO)
		spin.append(Vector3.ZERO)
		life[i] = 0.0


## tex = 그림 이름, xf = 슬롭의 위치·회전, push = 날아가는 방향과 세기
func burst(tex: String, xf: Transform3D, size: Vector2, push: Vector3) -> void:
	for q in 4:
		var i := next
		next = (next + 1) % POOL
		var m := nodes[i]
		m.mesh = SlopData.frag_mesh(tex)
		m.material_override = SlopData.frag_material(tex, q)
		var local := Vector3((float(q % 2) - 0.5) * size.x * 0.5, (0.5 - float(q / 2)) * size.y * 0.5, 0.0)
		var pos := xf * local
		m.global_transform = Transform3D(xf.basis.orthonormalized(), pos)
		m.visible = true
		var out := (pos - xf.origin)
		out = out.normalized() if out.length() > 0.01 else Vector3.UP
		vel[i] = push + out * randf_range(2.5, 5.0) + Vector3(randf_range(-1, 1), randf_range(2.0, 5.0), randf_range(-1, 1))
		spin[i] = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		life[i] = LIFE * randf_range(0.8, 1.0)
		base_scale[i] = 1.0


func _process(delta: float) -> void:
	for i in POOL:
		if life[i] <= 0.0:
			continue
		life[i] -= delta
		var m := nodes[i]
		if life[i] <= 0.0:
			m.visible = false
			continue
		var xf := m.global_transform
		var v := vel[i]
		v.y -= GRAVITY * delta
		var p := xf.origin + v * delta
		if p.y < 0.04:
			# 바닥에 떨어지면 납작하게 눕는다
			p.y = 0.04
			v = Vector3(v.x * 0.5, absf(v.y) * 0.15, v.z * 0.5)
			spin[i] *= 0.4
		vel[i] = v
		var b := xf.basis
		var s := spin[i]
		if s.length() > 0.01:
			b = b.rotated(s.normalized(), s.length() * delta).orthonormalized()
		var k := clampf(life[i] / 0.35, 0.0, 1.0)
		m.global_transform = Transform3D(b.scaled(Vector3.ONE * maxf(0.01, k)), p)
