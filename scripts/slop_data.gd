extends RefCounted
## 슬롭 생김새. 그림은 assets/slop/*.svg (tools/art/make_slop_art.py 로 다시 만들 수 있다).
##
## 슬롭 한 장 = 앞뒤로 그림이 보이는 얇은 판. 수백 장이 쌓이므로 메시와 재질은 종류별로 하나만 만들어 같이 쓴다.
## 밈 슬롭에는 글자를 붙이지 않는다. 사진에만 설명 한 줄.

const Fx := preload("res://scripts/fx.gd")

## 밈 슬롭(노골적 AI). w = 가로 크기(m), hp = 체력, weight = 더미 게이지에 차지하는 양
const MEMES := {
	"shrimp": {"tex": "shrimp_jesus", "w": 1.5, "hp": 1.0, "weight": 1.0, "color": Color(0.93, 0.54, 0.36)},
	"hand": {"tex": "hand6", "w": 1.15, "hp": 1.0, "weight": 1.0, "color": Color(0.93, 0.72, 0.58)},
	"anime": {"tex": "anime_pfp", "w": 1.15, "hp": 1.0, "weight": 1.0, "color": Color(0.89, 0.5, 0.4)},
	"thumb": {"tex": "thumb_shock", "w": 1.7, "hp": 1.0, "weight": 1.0, "color": Color(0.95, 0.3, 0.2)},
	"ramble": {"tex": "ramble", "w": 1.6, "hp": 1.5, "weight": 1.2, "color": Color(0.96, 0.95, 0.93)},
	"poster": {"tex": "poster_garbled", "w": 1.05, "hp": 1.0, "weight": 1.0, "color": Color(0.95, 0.56, 0.66)},
}
const MEME_KINDS := ["shrimp", "hand", "anime", "thumb", "ramble", "poster"]

## 사람 사진 / AI 사진 쌍. 설명은 똑같다.
const PHOTOS := {
	"dog": "우리 집 댕댕이",
	"family": "딸이 그려준 우리 가족",
	"stew": "직접 끓인 김치찌개",
	"sky": "퇴근길 하늘",
}
const PHOTO_IDS := ["dog", "family", "stew", "sky"]
const PHOTO_W := 1.3
const PHOTO_HP := 2.0
const FAKE_WEIGHT := 1.5

const BULLET_TEXTS := [
	"Certainly!", "물론이죠!", "좋은 질문!", "Delve", "결론적으로", "다양한 측면",
	"여정", "혁신적인", "핵심은", "As an AI", "도움이 되었나요?",
]

## 덧칠 색 (잡힘 / 판별: 가짜 / 판별: 진짜)
const TINTS := {
	"held": Color(0.75, 0.55, 1.0, 0.45),
	"fake": Color(1.0, 0.15, 0.1, 0.5),
	"real": Color(1.0, 0.85, 0.2, 0.45),
}

static var _textures := {}
static var _mats := {}
static var _meshes := {}
static var _frag_mats := {}
static var _frag_meshes := {}
static var _tints := {}
static var _beam_mesh: Mesh
static var _beam_mat: StandardMaterial3D


static func texture(name: String) -> Texture2D:
	if not _textures.has(name):
		_textures[name] = load("res://assets/slop/%s.svg" % name)
	return _textures[name]


## 그림 이름과 가로 크기
static func tex_of(cat: int, kind: String) -> String:
	if cat == Game.Cat.OBVIOUS:
		return MEMES.get(kind, MEMES["hand"])["tex"]
	var id: String = kind if PHOTOS.has(kind) else "dog"
	return "photo_%s_%s" % [id, "ai" if cat == Game.Cat.DISGUISED else "human"]


static func width_of(tex: String) -> float:
	for k in MEMES:
		if MEMES[k]["tex"] == tex:
			return MEMES[k]["w"]
	return PHOTO_W


static func size_of(tex: String) -> Vector2:
	var t := texture(tex)
	var w := width_of(tex)
	return Vector2(w, w * float(t.get_height()) / float(t.get_width()))


static func material(tex: String) -> StandardMaterial3D:
	if not _mats.has(tex):
		var m := StandardMaterial3D.new()
		m.albedo_texture = texture(tex)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.roughness = 0.85
		_mats[tex] = m
	return _mats[tex]


static func mesh(tex: String) -> QuadMesh:
	if not _meshes.has(tex):
		var q := QuadMesh.new()
		q.size = size_of(tex)
		_meshes[tex] = q
	return _meshes[tex]


## 그림 위에 덧칠 (그림의 투명한 부분은 그대로 투명)
static func tint(tex: String, which: String) -> StandardMaterial3D:
	var key := tex + "/" + which
	if not _tints.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = texture(tex)
		m.albedo_color = TINTS[which]
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_tints[key] = m
	return _tints[key]


## 사진 위로 솟는 흰 빛줄기 (더미에 파묻힌 사진을 찾기 쉽게. 진짜든 가짜든 똑같다)
static func beam(parent: Node3D) -> MeshInstance3D:
	if _beam_mesh == null:
		var c := CylinderMesh.new()
		c.top_radius = 0.01
		c.bottom_radius = 0.07
		c.height = 5.0
		c.radial_segments = 8
		c.rings = 1
		_beam_mesh = c
		_beam_mat = Fx.mat(Color(1.0, 0.97, 0.85), 2.0, true, 0.35)
	var m := MeshInstance3D.new()
	m.mesh = _beam_mesh
	m.material_override = _beam_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.top_level = true
	parent.add_child(m)
	return m


## 찢어진 조각 (그림의 4분의 1). q = 0 왼쪽 위, 1 오른쪽 위, 2 왼쪽 아래, 3 오른쪽 아래
static func frag_material(tex: String, q: int) -> StandardMaterial3D:
	var key := "%s/%d" % [tex, q]
	if not _frag_mats.has(key):
		var m: StandardMaterial3D = material(tex).duplicate()
		m.uv1_scale = Vector3(0.5, 0.5, 1.0)
		m.uv1_offset = Vector3(0.5 * float(q % 2), 0.5 * float(q / 2), 0.0)
		_frag_mats[key] = m
	return _frag_mats[key]


static func frag_mesh(tex: String) -> QuadMesh:
	if not _frag_meshes.has(tex):
		var q := QuadMesh.new()
		q.size = size_of(tex) * 0.5
		_frag_meshes[tex] = q
	return _frag_meshes[tex]


## s = slop.gd 인스턴스. s.kind / s.category 를 보고 생김새를 붙인다.
static func build(s) -> void:
	var tex := tex_of(s.category, s.kind)
	s.tex = tex
	s.size = size_of(tex)
	s.radius = maxf(s.size.x, s.size.y) * 0.5
	var face := MeshInstance3D.new()
	face.mesh = mesh(tex)
	face.material_override = material(tex)
	s.visual.add_child(face)
	s.face = face
	if s.category == Game.Cat.OBVIOUS:
		var info: Dictionary = MEMES.get(s.kind, MEMES["hand"])
		s.hp = info["hp"]
		s.weight = info["weight"]
		s.main_color = info["color"]
		return
	# 사진: 액자 아래 여백에 설명 (그림 높이 480 중 330~470 구간)
	s.hp = PHOTO_HP
	s.weight = FAKE_WEIGHT if s.category == Game.Cat.DISGUISED else 0.0
	s.main_color = Color(0.96, 0.95, 0.92)
	var id: String = s.kind if PHOTOS.has(s.kind) else "dog"
	var h: float = s.size.y
	var l := Fx.label(s.visual, PHOTOS[id], 30, Color(0.17, 0.13, 0.12), Vector3(0, -h * 0.333, 0.01), false, 300.0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.caption = l
	# AI 판별로 드러나는 도장. 평소엔 숨겨 둔다.
	var is_fake: bool = s.category == Game.Cat.DISGUISED
	# 사진이 더미에 누워 있어도 읽히게 화면을 바라보는 도장
	var stamp := Fx.label(s.visual, "AI 생성" if is_fake else "사람이 만듦", 124 if is_fake else 100,
		Color(1.0, 0.15, 0.15) if is_fake else Color(0.15, 0.7, 0.3), Vector3(0, 0, 0.05), true, 0.0, Game.font_hand)
	stamp.outline_size = 20
	stamp.outline_modulate = Color(1, 1, 1, 1)
	stamp.no_depth_test = true
	stamp.visible = false
	s.tag_label = stamp


## 예전처럼 화면을 바라보는 그림 (말풍선 탄 등)
static func sprite(parent: Node3D, tex_name: String, width: float, billboard := false) -> Sprite3D:
	var tex := texture(tex_name)
	var sp := Sprite3D.new()
	sp.texture = tex
	sp.pixel_size = width / float(tex.get_width())
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if billboard:
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(sp)
	return sp
