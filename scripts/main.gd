extends Node3D
## 메인 씬. 경기장/조명/플레이어/보스/HUD를 코드로 조립하고,
## "인터넷 콘텐츠"(사람이 만든 진짜 + 위장 슬롭)를 경기장 가장자리에서 흘려보낸다.

const Fx := preload("res://scripts/fx.gd")
const Player := preload("res://scripts/player.gd")
const Boss := preload("res://scripts/boss.gd")
const Slop := preload("res://scripts/slop.gd")
const SlopData := preload("res://scripts/slop_data.gd")
const Hud := preload("res://scripts/hud.gd")

const ARENA_RADIUS := 20.0
const MAX_CARDS := 6

var card_timer := 2.0
var blink_mats: Array[StandardMaterial3D] = []
var t := 0.0


func _ready() -> void:
	randomize()
	Game.reset()
	Game.world = self
	_build_environment()
	_build_arena()

	var player = Player.new()
	add_child(player)
	player.global_position = Vector3(0, 0.1, 9)
	Game.player = player

	var boss = Boss.new()
	add_child(boss)
	Game.boss = boss

	add_child(Hud.new())

	# 시작하자마자 진짜 하나, 위장 하나를 띄워서 차이를 보여준다
	_spawn_card(Game.Cat.HUMAN, Vector3(-5, 2.0, 2))
	_spawn_card(Game.Cat.DISGUISED, Vector3(5, 2.0, 2))


func _process(delta: float) -> void:
	t += delta
	for i in blink_mats.size():
		blink_mats[i].emission_energy_multiplier = 1.0 + 2.0 * maxf(0.0, sin(t * 3.0 + i * 1.7))

	if not Game.is_playing() or Game.boss == null or Game.boss.dead:
		return
	card_timer -= delta
	if card_timer <= 0.0:
		var phase: int = Game.boss.phase
		card_timer = randf_range(2.5, 4.0) if phase == 1 else randf_range(1.8, 3.0)
		var fake_chance: float = 0.4 if phase == 1 else 0.55
		var cat: int = Game.Cat.DISGUISED if randf() < fake_chance else Game.Cat.HUMAN
		_spawn_card(cat, _edge_point())


func _spawn_card(cat: int, pos: Vector3) -> void:
	var cards := 0
	for s in get_tree().get_nodes_in_group("slop"):
		if s.category == Game.Cat.HUMAN or s.category == Game.Cat.DISGUISED:
			cards += 1
	if cards >= MAX_CARDS:
		return
	var s = Slop.new()
	s.setup_drift(cat, SlopData.CARD_FAMILIES.pick_random(), pos)
	add_child(s)
	Fx.portal_flash(self, pos, Color(0.7, 0.8, 1.0))
	if Game.boss != null:
		Game.boss.on_card_spawned(cat == Game.Cat.DISGUISED)


## 경기장 가장자리 아무 곳 (플레이어 바로 옆은 피한다)
func _edge_point() -> Vector3:
	var p := Vector3.ZERO
	for i in 8:
		var ang := randf() * TAU
		p = Vector3(cos(ang), 0.0, sin(ang)) * (ARENA_RADIUS - 3.0)
		p.y = randf_range(1.4, 2.8)
		if Game.player == null or p.distance_to(Game.player.global_position) > 6.0:
			break
	return p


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
func _build_arena() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Game.LAYER_WORLD
	floor_body.collision_mask = 0
	add_child(floor_body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(60, 1, 60)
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

	# 가장자리 서버랙 (깜빡이는 불빛)
	var rack_mat := Fx.mat(Color(0.1, 0.1, 0.13))
	var count := 18
	for i in count:
		var ang := TAU * float(i) / float(count)
		var p := Vector3(cos(ang), 0, sin(ang)) * (ARENA_RADIUS + 1.2)
		if p.z < -ARENA_RADIUS * 0.7:
			continue  # 보스 쪽은 비워 둔다
		var rack := Node3D.new()
		add_child(rack)
		rack.position = p
		rack.rotation.y = -ang - PI * 0.5  # 앞면(+Z)이 경기장 중앙을 보게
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
