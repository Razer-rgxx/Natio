extends RefCounted
## 메시/재질/이펙트 생성 도우미 모음. 전부 static이라 preload해서 Fx.xxx()로 쓴다.
## 지금은 아트 에셋 없이 기본 도형만으로 만든다. 나중에 모델로 갈아끼우면 된다.


# --- 재질 ---

static func mat(color: Color, emission := 0.0, unshaded := false, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## 맞았을 때 번쩍임/판별 빛을 덧씌우는 재질 (material_overlay 용)
static func overlay_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0, 0, 0, 0)
	return m


# --- 기본 도형 ---

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 20
	s.rings = 10
	return s


static func cylinder(radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 12
	return c


static func prism(size: Vector3) -> PrismMesh:
	var p := PrismMesh.new()
	p.size = size
	return p


static func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 48
	t.ring_segments = 8
	return t


static func mesh(parent: Node, m: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


## 3D 글자. Godot 기본 폰트엔 한글이 없어서 항상 글꼴을 넣어 준다 (따로 안 주면 갈무리11).
## 픽셀이 고르게 나오도록 size는 12의 배수로 쓴다.
static func label(parent: Node, text: String, size: int, color: Color, pos := Vector3.ZERO, billboard := false, width := 0.0, font: Font = null) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font if font != null else Game.font
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	if width > 0.0:
		l.text = Game.keep_words(text)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = width
	parent.add_child(l)
	return l


# --- 이펙트 ---

## 일정 시간 뒤 스스로 사라지는 빈 노드. 이펙트를 여기에 붙인다.
static func temp_root(world: Node, pos: Vector3, life: float) -> Node3D:
	var root := Node3D.new()
	world.add_child(root)
	root.global_position = pos
	var tw := root.create_tween()
	tw.tween_interval(life)
	tw.tween_callback(root.queue_free)
	return root


## 작은 조각이 사방으로 튀는 파편
static func burst(parent: Node3D, local_pos: Vector3, color: Color, amount: int, speed: float, size := 0.12) -> void:
	var p := CPUParticles3D.new()
	p.position = local_pos
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.9
	p.mesh = box(Vector3.ONE * size)
	p.material_override = mat(color, 1.5)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.5
	parent.add_child(p)
	p.emitting = true


static func burst_at(world: Node, pos: Vector3, color: Color, amount: int, speed: float) -> void:
	var root := temp_root(world, pos, 1.2)
	burst(root, Vector3.ZERO, color, amount, speed)


## 슬롭이 깨질 때
static func shatter(world: Node, pos: Vector3, color: Color, radius: float) -> void:
	var root := temp_root(world, pos, 1.2)
	burst(root, Vector3.ZERO, color, 18, 6.0 + radius * 2.0, 0.08 + radius * 0.08)
	burst(root, Vector3.ZERO, Color(1, 1, 1), 8, 4.0, 0.06)
	var ring := mesh(root, sphere(radius), mat(color, 3.0, true, 0.6))
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 2.0, 0.25).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.25)


static func explosion(world: Node, pos: Vector3, radius: float, color: Color) -> void:
	var root := temp_root(world, pos, 1.3)
	var ball := mesh(root, sphere(1.0), mat(color, 4.0, true, 0.85))
	ball.scale = Vector3.ONE * 0.2
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 6.0
	light.omni_range = radius * 2.5
	root.add_child(light)
	burst(root, Vector3.ZERO, color, 28, radius * 3.0, 0.16)
	burst(root, Vector3.ZERO, Color(1.0, 0.9, 0.5), 12, radius * 2.0, 0.1)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * radius, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(ball.material_override, "albedo_color:a", 0.0, 0.4)
	tw.tween_property(light, "light_energy", 0.0, 0.45)


## 지그재그 번개 줄기
static func bolt(world: Node, from: Vector3, to: Vector3, color: Color, width := 0.07) -> void:
	var root := temp_root(world, Vector3.ZERO, 0.18)
	var dir := to - from
	var dist := dir.length()
	var points: Array[Vector3] = [from]
	var segs := 7
	for i in range(1, segs):
		var t := float(i) / float(segs)
		var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * dist * 0.03
		points.append(from + dir * t + jitter)
	points.append(to)
	var m := mat(color, 6.0, true)
	for i in range(points.size() - 1):
		segment(root, points[i], points[i + 1], width, m)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.0
	light.omni_range = 6.0
	root.add_child(light)
	light.global_position = to
	var tw := root.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.15)


## a에서 b까지 이어지는 막대 (부모는 원점에 회전 없이 있어야 한다)
static func segment(parent: Node3D, a: Vector3, b: Vector3, width: float, material: Material) -> MeshInstance3D:
	var d := a.distance_to(b)
	var mi := MeshInstance3D.new()
	mi.mesh = box(Vector3(width, width, maxf(d, 0.01)))
	mi.material_override = material
	parent.add_child(mi)
	var mid := (a + b) * 0.5
	mi.global_position = mid
	if d > 0.001:
		var up := Vector3.UP
		if absf((b - a).normalized().dot(up)) > 0.98:
			up = Vector3.RIGHT
		mi.look_at_from_position(mid, b, up)
	return mi


## 돌풍: 손에서 앞쪽 부채꼴로 바람 조각이 확 퍼진다
static func gust(world: Node, pos: Vector3, dir: Vector3, color: Color, reach: float) -> void:
	var root := temp_root(world, pos, 0.9)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = 56
	p.lifetime = 0.5
	p.local_coords = false
	p.mesh = box(Vector3(0.04, 0.7, 0.04))  # 긴 쪽이 Y: particle_flag_align_y로 날아가는 방향을 따라 눕는다
	var m := mat(color, 2.5, true, 0.8)
	p.material_override = m
	p.particle_flag_align_y = true
	p.direction = dir
	p.spread = 30.0
	p.initial_velocity_min = reach * 2.2
	p.initial_velocity_max = reach * 3.2
	p.damping_min = reach * 3.0
	p.damping_max = reach * 4.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	root.add_child(p)
	p.emitting = true


## 퍼져 나가는 둥근 파동 (AI 판별 마법)
static func shockwave(world: Node, pos: Vector3, max_radius: float, color: Color) -> void:
	var root := temp_root(world, pos, 1.0)
	var m := mat(color, 2.0, true, 0.35)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ball := mesh(root, sphere(1.0), m)
	ball.scale = Vector3.ONE * 0.5
	var ring := mesh(root, torus(0.9, 1.0), mat(color, 4.0, true, 0.9))
	ring.position.y = -0.9
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * max_radius, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.8)
	tw.tween_property(ring, "scale", Vector3(max_radius, 1.0, max_radius), 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.8)


## 하늘에서 내리꽂는 큰 기둥 (Regenerate 필살기)
static func pillar(world: Node, pos: Vector3, color: Color) -> void:
	var root := temp_root(world, pos, 1.6)
	var m := mat(color, 6.0, true, 0.9)
	var beam := mesh(root, cylinder(2.5, 60.0), m)
	beam.position.y = 30.0
	beam.scale = Vector3(0.1, 1.0, 0.1)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 10.0
	light.omni_range = 30.0
	root.add_child(light)
	burst(root, Vector3.ZERO, color, 40, 18.0, 0.3)
	var tw := root.create_tween()
	tw.tween_property(beam, "scale", Vector3(1.2, 1.0, 1.2), 0.15).set_ease(Tween.EASE_OUT)
	tw.tween_property(beam, "scale", Vector3(0.05, 1.0, 0.05), 0.9).set_ease(Tween.EASE_IN)
	var tw2 := root.create_tween()
	tw2.tween_property(light, "light_energy", 0.0, 1.2)


## 콘텐츠가 경기장에 나타날 때의 번쩍임
static func portal_flash(world: Node, pos: Vector3, color: Color) -> void:
	var root := temp_root(world, pos, 0.8)
	var m := mat(color, 3.0, true, 0.8)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ring := mesh(root, torus(0.9, 1.05), m)
	ring.rotation.x = PI * 0.5
	ring.scale = Vector3.ONE * 0.2
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.8, 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.6)


## 위로 떠오르며 사라지는 글자 (+100 등)
static func float_text(world: Node, pos: Vector3, text: String, color: Color, size := 72) -> void:
	var root := temp_root(world, pos, 1.3)
	var l := label(root, text, size, color, Vector3.ZERO, true, 0.0, Game.font_bold)
	l.no_depth_test = true
	l.outline_size = 14
	l.outline_modulate = Color(0, 0, 0, 1)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", 1.4, 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.6)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.6).set_delay(0.6)
