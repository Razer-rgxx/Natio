class_name Mats
extends RefCounted
## 학교 GLB 의 재질 이름 → 실사 재질 (텍스처는 tools/make_textures.py 가 만든 것)
## GLB 의 UV 는 '미터' 단위라서 uv1_scale = 1 / 타일 크기(m)

const TEX := "res://assets/tex/"
static var _cache := {}


static func tex(n: String) -> Texture2D:
	return load(TEX + n + ".png")


static func pbr(set_name: String, tile: Vector2, tint := Color.WHITE, rough := 1.0, metal := 0.0, nscale := 1.0) -> BaseMaterial3D:
	var m := ORMMaterial3D.new()
	m.albedo_texture = tex(set_name + "_albedo")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = tex(set_name + "_normal")
	m.normal_scale = nscale
	m.orm_texture = tex(set_name + "_orm")
	m.ao_enabled = true
	m.ao_light_affect = 0.25
	m.roughness = rough
	m.metallic = metal
	m.uv1_scale = Vector3(1.0 / tile.x, 1.0 / tile.y, 1.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func paint(hexc: String, rough := 0.85, metal := 0.0) -> BaseMaterial3D:
	return pbr("plaster", Vector2(3, 3), Color(hexc), rough, metal, 0.6)


static func flat(hexc: String, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hexc)
	m.roughness = rough
	m.metallic = metal
	return m


static func leaves(n: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(n + "_albedo")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.45
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.normal_enabled = true
	m.normal_texture = tex(n + "_normal")
	m.roughness = 0.75
	m.backlight_enabled = true
	m.backlight = Color(0.32, 0.4, 0.12)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func cutout(n: String, tile: Vector2, rough := 0.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(n + "_albedo")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = rough
	m.uv1_scale = Vector3(1.0 / tile.x, 1.0 / tile.y, 1.0)
	return m


static func make(name: String) -> Material:
	if _cache.has(name):
		return _cache[name]
	var m: Material
	match name:
		"brick": m = pbr("brick", Vector2(1.2, 1.2))
		"brick2": m = pbr("brick", Vector2(1.2, 1.2), Color(0.9, 0.88, 0.88))
		"orange_grid": m = pbr("panel", Vector2(2.2, 2.2), Color("#ea4a22"), 0.6)
		"white": m = paint("#ecebe6")
		"white_panel": m = paint("#dedfda")
		"beige": m = paint("#e3d7c3")
		"peach": m = paint("#dfa47c")
		"yellow": m = paint("#f2c612", 0.7)
		"yellow_trim": m = paint("#efc419", 0.55)
		"red": m = paint("#cf3324", 0.6)
		"pink": m = paint("#e7a1a6", 0.7)
		"blue": m = paint("#1f4fb0", 0.45)
		"navy": m = paint("#1b3f86", 0.5)
		"gray": m = paint("#8f9496")
		"metal_band": m = paint("#a2a8ab", 0.45, 0.4)
		"rail_stripe": m = paint("#e6e6e2", 0.5)
		"frame": m = paint("#eef0ed", 0.35)
		"darkframe": m = paint("#3a3f42", 0.4)
		"sill": m = paint("#d9d7d0", 0.7)
		"granite": m = pbr("pavers", Vector2(1.2, 1.2), Color(0.8, 0.78, 0.76), 0.7)
		"roof": m = pbr("roof", Vector2(6, 6))
		"apartment": m = pbr("apartment", Vector2(8, 5.7))
		"asphalt": m = pbr("asphalt", Vector2(4, 4))
		"ground": m = pbr("pavers", Vector2(2.4, 2.4))
		"grass": m = pbr("grass", Vector2(3, 3))
		"hedge": m = pbr("grass", Vector2(1.2, 1.2), Color(0.55, 0.75, 0.5), 1.0, 0.0, 2.0)
		"turf_cine", "turf": m = pbr("turf", Vector2(10, 10))
		"bark": m = pbr("bark", Vector2(1, 1))
		"leaf_card_round": m = leaves("leaves_round")
		"leaf_card_pine": m = leaves("leaves_pine")
		"leaf_card_red": m = leaves("leaves_red")
		"leaf_core": m = flat("#1d3316", 1.0)
		"glass_lit", "glass":
			var g := StandardMaterial3D.new()
			g.albedo_color = Color("#1d2a33")
			g.roughness = 0.04
			g.metallic = 0.15
			g.metallic_specular = 1.0
			m = g
		"canopy_glass":
			var g2 := StandardMaterial3D.new()
			g2.albedo_color = Color(0.36, 0.66, 0.43, 0.55)
			g2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g2.roughness = 0.08
			g2.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = g2
		"fence_mesh": m = cutout("chainlink", Vector2(0.24, 0.24))
		"goal_net": m = cutout("net", Vector2(0.48, 0.48), 0.9)
		"fence_post": m = flat("#3f8f4f", 0.45, 0.3)
		"pole": m = flat("#9aa0a4", 0.35, 0.7)
		"solar": m = flat("#1f2c44", 0.1, 0.3)
		"lamp_head": m = flat("#e9ebe8", 0.4)
		"clock_face": m = flat("#f7f7f4", 0.3)
		"black": m = flat("#151515", 0.5)
		"dark_interior": m = flat("#1c2124", 0.7)
		"pitch_line": m = flat("#efeee9", 0.9)
		"soccer_ball": m = flat("#f4f4f2", 0.45)
		_: m = flat("#bbbbbb")
	_cache[name] = m
	return m
