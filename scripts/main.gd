extends Node3D
## 메인 씬. 경기장/조명/플레이어/찻지피티/HUD를 코드로 조립한다.
## 플레이어 뒤쪽(찻지피티 반대편)에는 "사람 작품 보관함" 벽이 있어서, 구출한 사진이 여기에 걸린다.

const Fx := preload("res://scripts/fx.gd")
const Player := preload("res://scripts/player.gd")
const Boss := preload("res://scripts/boss.gd")
const Slop := preload("res://scripts/slop.gd")
const SlopData := preload("res://scripts/slop_data.gd")
const Shreds := preload("res://scripts/shreds.gd")
const Hud := preload("res://scripts/hud.gd")

const ARENA_RADIUS := 20.0
const GALLERY_Z := 21.0           # 보관함 벽 위치 (경기장 가장자리 바로 바깥)
const GALLERY_COLS := 6
const GALLERY_ROWS := 3
const GALLERY_STEP := Vector2(1.75, 1.75)
const GALLERY_BOTTOM := 1.6
const START_PILE := 28            # 시작할 때 깔려 있는 밈 슬롭 수

var blink_mats: Array[StandardMaterial3D] = []
var gallery: Node3D
var gallery_next := 0
var gallery_frames: Array[MeshInstance3D] = []
var t := 0.0


func _ready() -> void:
	randomize()
	Game.reset()
	Game.world = self
	_build_environment()
	_build_arena()
	_build_gallery()

	var shreds = Shreds.new()
	add_child(shreds)
	Game.shreds = shreds

	var player = Player.new()
	add_child(player)
	player.global_position = Vector3(0, 0.1, 9)
	Game.player = player

	var boss = Boss.new()
	add_child(boss)
	Game.boss = boss

	add_child(Hud.new())
	_spawn_start_pile()


func _process(delta: float) -> void:
	t += delta
	for i in blink_mats.size():
		blink_mats[i].emission_energy_multiplier = 1.0 + 2.0 * maxf(0.0, sin(t * 3.0 + i * 1.7))


## 시작할 때부터 슬롭이 좀 쌓여 있다. 플레이어 앞에는 같은 설명의 진짜 하나, 가짜 하나.
func _spawn_start_pile() -> void:
	for i in START_PILE:
		var ang := randf_range(-PI, 0.0)  # 플레이어 앞(찻지피티 쪽) 반원
		var r := randf_range(3.0, 12.0)
		var p := Vector3(cos(ang) * r * 1.2, randf_range(0.5, 3.5), 2.0 + sin(ang) * r)
		var s = Slop.new()
		s.setup_rest(Game.Cat.OBVIOUS, SlopData.MEME_KINDS.pick_random(), p)
		add_child(s)
	var flip: float = 1.0 if randf() < 0.5 else -1.0
	for k in 2:
		var s = Slop.new()
		var cat: int = Game.Cat.HUMAN if k == 0 else Game.Cat.DISGUISED
		s.setup_rest(cat, "dog", Vector3(2.2 * flip * (1.0 if k == 0 else -1.0), 0.6, 4.5))
		add_child(s)


# --- 사람 작품 보관함 ---

## 보관함 벽에서 다음 빈 칸 (사진이 날아갈 곳). 벽은 경기장 중앙을 바라본다.
func gallery_slot() -> Transform3D:
	var i := gallery_next % (GALLERY_COLS * GALLERY_ROWS)
	var col := i % GALLERY_COLS
	var row := i / GALLERY_COLS
	var x := (float(col) - (GALLERY_COLS - 1) * 0.5) * GALLERY_STEP.x
	var y := GALLERY_BOTTOM + float(GALLERY_ROWS - 1 - row) * GALLERY_STEP.y
	var b := Basis(Vector3.UP, PI)  # 앞면(+Z)이 경기장 쪽(-Z)을 보게
	return Transform3D(b, Vector3(x, y, GALLERY_Z - 0.25))


## 구출한 사진을 벽에 건다 (game.gd가 부른다)
func hang_in_gallery(tex: String, _from: Vector3) -> void:
	var slot := gallery_slot()
	var i := gallery_next % (GALLERY_COLS * GALLERY_ROWS)
	gallery_next += 1
	var m: MeshInstance3D = gallery_frames[i]
	m.mesh = SlopData.mesh(tex)
	m.material_override = SlopData.material(tex)
	m.global_transform = slot
	m.visible = true
	m.scale = Vector3.ONE * 0.2
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector3.ONE * 1.12, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "scale", Vector3.ONE, 0.15)
	Fx.burst_at(self, slot.origin, Color(1.0, 0.85, 0.3), 16, 4.0)


func _build_gallery() -> void:
	gallery = Node3D.new()
	add_child(gallery)
	var w := GALLERY_COLS * GALLERY_STEP.x + 1.0
	var h := GALLERY_ROWS * GALLERY_STEP.y + 1.4
	var wall := Fx.mesh(gallery, Fx.box(Vector3(w, h, 0.3)), Fx.mat(Color(0.16, 0.12, 0.2)),
		Vector3(0, GALLERY_BOTTOM - 0.9 + h * 0.5, GALLERY_Z + 0.1))
	wall.material_override.roughness = 0.9
	var trim := Fx.mat(Color(1.0, 0.82, 0.4), 1.6)
	Fx.mesh(gallery, Fx.box(Vector3(w + 0.3, 0.12, 0.4)), trim, Vector3(0, GALLERY_BOTTOM - 0.9, GALLERY_Z))
	Fx.mesh(gallery, Fx.box(Vector3(w + 0.3, 0.12, 0.4)), trim, Vector3(0, GALLERY_BOTTOM - 0.9 + h, GALLERY_Z))
	var title := Fx.label(gallery, "사람 작품 보관함", 192, Color(1.0, 0.88, 0.55),
		Vector3(0, GALLERY_BOTTOM - 0.9 + h + 0.55, GALLERY_Z - 0.1), false, 0.0, Game.font_bold)
	title.rotation.y = PI
	title.pixel_size = 0.006
	title.outline_size = 18
	title.outline_modulate = Color(0.1, 0.05, 0.15)
	# 빈 액자 자리
	var empty := Fx.mat(Color(0.24, 0.2, 0.3))
	for i in GALLERY_COLS * GALLERY_ROWS:
		gallery_next = i
		var slot := gallery_slot()
		var frame := Fx.mesh(gallery, Fx.box(Vector3(1.45, 1.45, 0.05)), empty)
		frame.global_transform = Transform3D(slot.basis, slot.origin + Vector3(0, 0, 0.12))
		var pic := MeshInstance3D.new()
		pic.visible = false
		gallery.add_child(pic)
		gallery_frames.append(pic)
	gallery_next = 0
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.6)
	light.light_energy = 1.5
	light.omni_range = 10.0
	gallery.add_child(light)
	light.position = Vector3(0, 4.0, GALLERY_Z - 3.0)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.05, 0.02, 0.12)
	sky_mat.sky_horizon_color = Color(0.35, 0.15, 0.45)
	sky_mat.ground_bottom_color = Color(0.02, 0.01, 0.04)
	sky_mat.ground_horizon_color = Color(0.3, 0.12, 0.38)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.25, 0.12, 0.35)
	env.fog_density = 0.006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.92, 0.85)
	sun.shadow_enabled = true
	add_child(sun)


## 떠 있는 원형 섬 + 가장자리 서버랙 + 멀리 떠다니는 데이터 큐브
## 섬은 둥근 모양 그대로 충돌하므로, 날려 보낸 슬롭은 가장자리 밖으로 떨어진다(장외).
func _build_arena() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Game.LAYER_WORLD
	floor_body.collision_mask = 0
	add_child(floor_body)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = ARENA_RADIUS
	shape.height = 1.0
	col.shape = shape
	col.position = Vector3(0, -0.5, 0)
	floor_body.add_child(col)

	var floor_mat := Fx.mat(Color(0.12, 0.1, 0.17))
	floor_mat.roughness = 0.85
	var top := CylinderMesh.new()
	top.top_radius = ARENA_RADIUS
	top.bottom_radius = ARENA_RADIUS
	top.height = 1.0
	top.radial_segments = 64
	Fx.mesh(self, top, floor_mat, Vector3(0, -0.5, 0))
	var under := CylinderMesh.new()
	under.top_radius = ARENA_RADIUS
	under.bottom_radius = 3.0
	under.height = 14.0
	under.radial_segments = 64
	Fx.mesh(self, under, Fx.mat(Color(0.08, 0.06, 0.12)), Vector3(0, -8.0, 0))

	# 바닥의 빛나는 동심원
	var ring_mat := Fx.mat(Color(0.55, 0.3, 1.0), 2.0, true)
	for r in [6.0, 12.0, ARENA_RADIUS - 0.3]:
		var ring := Fx.mesh(self, Fx.torus(r - 0.06, r + 0.06), ring_mat, Vector3(0, 0.01, 0))
		ring.scale = Vector3(1, 0.2, 1)

	# 가장자리 서버랙 (깜빡이는 불빛). 슬롭이 부딪혀 튕기도록 충돌도 있다
	var rack_mat := Fx.mat(Color(0.1, 0.1, 0.13))
	var count := 18
	for i in count:
		var ang := TAU * float(i) / float(count)
		var p := Vector3(cos(ang), 0, sin(ang)) * (ARENA_RADIUS - 0.6)
		if p.z < -ARENA_RADIUS * 0.7 or p.z > ARENA_RADIUS * 0.8:
			continue  # 찻지피티 쪽과 보관함 쪽은 비워 둔다
		var rack := StaticBody3D.new()
		rack.collision_layer = Game.LAYER_WORLD
		rack.collision_mask = 0
		add_child(rack)
		rack.position = p
		rack.rotation.y = -ang - PI * 0.5  # 앞면(+Z)이 경기장 중앙을 보게
		var rc := CollisionShape3D.new()
		var rs := BoxShape3D.new()
		rs.size = Vector3(1.4, 4.0, 1.0)
		rc.shape = rs
		rc.position = Vector3(0, 2.0, 0)
		rack.add_child(rc)
		Fx.mesh(rack, Fx.box(Vector3(1.4, 4.0, 1.0)), rack_mat, Vector3(0, 2.0, 0))
		var light_col: Color = Color(0.4, 1.0, 0.6) if i % 3 != 0 else Color(1.0, 0.4, 0.6)
		var blink := Fx.mat(light_col, 2.0)
		blink_mats.append(blink)
		for k in 4:
			Fx.mesh(rack, Fx.box(Vector3(1.1, 0.08, 0.05)), blink, Vector3(0, 0.8 + k * 0.9, 0.52))

	# 멀리 떠다니는 데이터 큐브
	var cube_mat := Fx.mat(Color(0.5, 0.35, 1.0), 1.5)
	for i in 40:
		var ang := randf() * TAU
		var dist := randf_range(40.0, 80.0)
		var p := Vector3(cos(ang) * dist, randf_range(-15.0, 25.0), sin(ang) * dist)
		var cube := Fx.mesh(self, Fx.box(Vector3.ONE * randf_range(0.8, 3.0)), cube_mat, p)
		cube.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
