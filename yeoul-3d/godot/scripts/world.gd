class_name SchoolWorld
extends Node3D
## 하늘 · 햇빛 · 학교 모델 · 충돌 · 반사 · 그래픽 품질

const LAYER_WORLD := 1      # 부딪히고 거미줄도 붙음
const LAYER_ANCHOR := 2     # 거미줄만 붙음 (나무 꼭대기)
const NO_COLLIDE := ["leaf_card_round", "leaf_card_pine", "leaf_card_red", "pitch_line"]

var env: Environment
var sun: DirectionalLight3D
var probe: ReflectionProbe
var quality := 2
var is_web := OS.has_feature("web")


func _ready() -> void:
	_build_sky()
	_load_school()
	probe = ReflectionProbe.new()
	probe.size = Vector3(170, 60, 150)
	probe.position = Vector3(15, 14, 8)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.max_distance = 400
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)


func _build_sky() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var ps := ShaderMaterial.new()
	ps.shader = load("res://scripts/sky.gdshader")
	ps.set_shader_parameter("clouds", load("res://assets/tex/clouds.png"))
	sky.sky_material = ps
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.3
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.72, 0.8, 0.9)
	env.fog_density = 0.0009
	env.fog_aerial_perspective = 0.7
	env.fog_sky_affect = 0.0
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.8
	env.ssao_power = 1.4
	env.ssil_radius = 4.0
	env.sdfgi_use_occlusion = true
	env.sdfgi_read_sky_light = true
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_cascades = 4
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.0
	env.volumetric_fog_density = 0.0035
	env.volumetric_fog_albedo = Color(0.85, 0.9, 1.0)
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -42, 0)     # 남서쪽 오후 해
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 1.15
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_blend_splits = true
	add_child(sun)


func _load_school() -> void:
	var school: Node3D = load("res://assets/school.glb").instantiate()
	add_child(school)
	for mi in school.find_children("*", "MeshInstance3D", true, false):
		_setup_mesh(mi as MeshInstance3D)


func _setup_mesh(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	if mesh == null:
		return
	var first := ""
	for s in mesh.get_surface_count():
		var src := mesh.surface_get_material(s)
		var nm := src.resource_name if src else ""
		if s == 0:
			first = nm
		mi.set_surface_override_material(s, Mats.make(nm))
	if first.begins_with("leaf_card"):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if first in NO_COLLIDE:
		return
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_ANCHOR if first == "leaf_core" else LAYER_WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	mi.add_child(body)


## 0 = 낮음, 1 = 중간, 2 = 높음
func apply_quality(q: int) -> void:
	quality = q
	var vp := get_viewport()
	var desktop := not is_web
	env.ssao_enabled = desktop and q >= 1
	env.ssil_enabled = desktop and q >= 2
	env.sdfgi_enabled = desktop and q >= 2
	env.ssr_enabled = desktop and q >= 2
	env.volumetric_fog_enabled = desktop and q >= 2
	env.glow_enabled = q >= 1
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [70.0, 110.0, 160.0][q]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][q], true)
	if is_web:
		vp.scaling_3d_scale = 1.0
		vp.msaa_3d = Viewport.MSAA_2X if q >= 1 else Viewport.MSAA_DISABLED
	else:
		vp.use_taa = q >= 2
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q < 2 else Viewport.SCREEN_SPACE_AA_DISABLED
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q == 0 else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 0.75 if q == 0 else 1.0
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.visible = q >= 1
