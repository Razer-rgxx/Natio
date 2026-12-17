extends Node3D
## 메인 씬. 경기장/조명/플레이어/보스/HUD를 코드로 조립하고,
## "인터넷 사진"(사람이 찍은 진짜 + AI가 만든 위장 슬롭)을 경기장 가장자리에서 흘려보낸다.
## 가끔은 같은 설명의 진짜와 가짜가 나란히 나온다. 그림 속 이상한 곳(다리 다섯, 해 두 개...)으로 구분.

const Fx := preload("res://scripts/fx.gd")
const Player := preload("res://scripts/player.gd")
const Boss := preload("res://scripts/boss.gd")
const Slop := preload("res://scripts/slop.gd")
const SlopData := preload("res://scripts/slop_data.gd")
const Hud := preload("res://scripts/hud.gd")

const ARENA_RADIUS := 20.0
const MAX_CARDS := 6
const PAIR_CHANCE := 0.35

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

	# 시작하자마자 같은 설명의 진짜 하나, 가짜 하나를 나란히 띄워서 차이를 보여준다
	_spawn_card(Game.Cat.HUMAN, "dog", Vector3(-3.5, 2.2, 3))
	_spawn_card(Game.Cat.DISGUISED, "dog", Vector3(3.5, 2.2, 3))


func _process(delta: float) -> void:
	t += delta
	for i in blink_mats.size():
		blink_mats[i].emission_energy_multiplier = 1.0 + 2.0 * maxf(0.0, sin(t * 3.0 + i * 1.7))

	if not Game.is_playing() or Game.boss == null or Game.boss.dead:
		return
	card_timer -= delta
	if card_timer <= 0.0:
		var hard: bool = Game.boss.phase >= 2 or Game.version >= 3
		card_timer = randf_range(1.8, 3.0) if hard else randf_range(2.5, 4.0)
		var id: String = SlopData.PHOTO_IDS.pick_random()
		var p := _edge_point()
		if randf() < PAIR_CHANCE and _card_count() + 2 <= MAX_CARDS:
			# 진짜와 가짜를 나란히 (좌우는 무작위)
			var side := p.cross(Vector3.UP).normalized() * 1.9
			var flip: float = 1.0 if randf() < 0.5 else -1.0
			_spawn_card(Game.Cat.HUMAN, id, p + side * flip)
			_spawn_card(Game.Cat.DISGUISED, id, p - side * flip)
		else:
			var fake_chance := 0.4 + 0.05 * Game.version
			var cat: int = Game.Cat.DISGUISED if randf() < fake_chance else Game.Cat.HUMAN
			_spawn_card(cat, id, p)


func _card_count() -> int:
	var cards := 0
	for s in get_tree().get_nodes_in_group("slop_body"):
		if not s.dead and (s.category == Game.Cat.HUMAN or s.category == Game.Cat.DISGUISED):
			cards += 1
	return cards


func _spawn_card(cat: int, id: String, pos: Vector3) -> void:
	if _card_count() >= MAX_CARDS:
		return
	var s = Slop.new()
	s.setup_drift(cat, id, pos)
	add_child(s)
	Fx.portal_flash(self, pos, Color(0.7, 0.8, 1.0))
	if Game.boss != null:
		Game.boss.on_card_spawned(cat == Game.Cat.DISGUISED)


## 경기장 가장자리 아무 곳 (플레이어 바로 옆은 피한다)
func _edge_point() -> Vector3:
	var p := Vector3.ZERO
	for i in 8:
		var ang := randf() * TAU
		p = Vector3(cos(ang), 0.0, sin(ang)) * (ARENA_RADIUS - 4.0)
		p.y = randf_range(1.8, 2.8)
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
		if p.z < -ARENA_RADIUS * 0.7:
			continue  # 보스 쪽은 비워 둔다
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
