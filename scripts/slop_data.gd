extends RefCounted
## 슬롭 생김새. 그림은 assets/slop/*.svg (tools/art/make_slop_art.py 로 다시 만들 수 있다).
##
## 글자는 최소한만: 노골적 슬롭은 짧은 밈 한 줄, 사진은 설명 한 줄.
## 위장 슬롭(AI 사진)과 진짜(사람 사진)는 같은 액자에 같은 설명이 붙는다. 그림 속 이상한 곳을 찾아야 구분된다.

const Fx := preload("res://scripts/fx.gd")

## 노골적 AI 슬롭. tex = 그림 파일, w = 가로 크기(m), hp = 체력, captions = 붙는 한 줄(빈 문자열이면 없음)
const OBVIOUS := {
	"shrimp": {"tex": "shrimp_jesus", "w": 2.0, "hp": 1.5, "color": Color(0.93, 0.54, 0.36),
		"captions": ["아멘 하면 복 받음", "좋아요 1000개 가자"]},
	"hand": {"tex": "hand6", "w": 1.6, "hp": 1.5, "color": Color(0.93, 0.72, 0.58), "captions": [""]},
	"anime": {"tex": "anime_pfp", "w": 1.6, "hp": 1.5, "color": Color(0.89, 0.5, 0.4),
		"captions": ["제가 직접 그렸어요 ^^", "프사 바꿨어요~"]},
	"thumb": {"tex": "thumb_shock", "w": 2.4, "hp": 1.5, "color": Color(0.95, 0.3, 0.2),
		"captions": ["충격!!", "실화?", "ㄷㄷ"]},
	"ramble": {"tex": "ramble", "w": 2.3, "hp": 2.5, "color": Color(0.96, 0.95, 0.93),
		"captions": ["물론입니다!", "좋은 질문이에요!"]},
	"poster": {"tex": "poster_garbled", "w": 1.4, "hp": 1.5, "color": Color(0.95, 0.56, 0.66), "captions": [""]},
}
const OBVIOUS_KINDS := ["shrimp", "hand", "anime", "thumb", "ramble", "poster"]

## 사람 사진 / AI 사진 쌍. 설명은 똑같다.
const PHOTOS := {
	"dog": "우리 집 댕댕이",
	"family": "딸이 그려준 우리 가족",
	"stew": "직접 끓인 김치찌개",
	"sky": "퇴근길 하늘",
}
const PHOTO_IDS := ["dog", "family", "stew", "sky"]
const PHOTO_W := 1.7

const BULLET_TEXTS := [
	"Certainly!", "물론이죠!", "좋은 질문!", "Delve", "결론적으로", "다양한 측면",
	"여정", "혁신적인", "핵심은", "As an AI", "도움이 되었나요?",
]

static var _textures := {}


static func texture(name: String) -> Texture2D:
	if not _textures.has(name):
		_textures[name] = load("res://assets/slop/%s.svg" % name)
	return _textures[name]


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


## s = slop.gd 인스턴스. s.kind / s.category 를 보고 생김새를 만든다.
static func build(s) -> void:
	if s.category == Game.Cat.OBVIOUS:
		_build_obvious(s)
	else:
		_build_photo(s)


static func _build_obvious(s) -> void:
	var info: Dictionary = OBVIOUS.get(s.kind, OBVIOUS["hand"])
	var w: float = info["w"]
	var sp := sprite(s.visual, info["tex"], w)
	var h: float = w * float(sp.texture.get_height()) / float(sp.texture.get_width())
	s.sprite = sp
	s.size = Vector2(w, h)
	s.radius = maxf(w, h) * 0.5
	s.hp = info["hp"]
	s.main_color = info["color"]
	var text: String = info["captions"].pick_random()
	if text == "":
		return
	var l: Label3D
	match s.kind:
		"thumb":  # 썸네일 위에 크게
			l = Fx.label(s.visual, text, 120, Color(1.0, 0.95, 0.3), Vector3(-w * 0.3, h * 0.27, 0.02))
			l.rotation.z = 0.12
			l.outline_size = 28
			l.outline_modulate = Color(0.1, 0.02, 0.02)
		"ramble":  # 말풍선 첫 줄
			l = Fx.label(s.visual, text, 56, Color(0.17, 0.13, 0.12), Vector3(-w * 0.33, h * 0.37, 0.02))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_:  # 그림 아래 댓글처럼
			l = Fx.label(s.visual, text, 52, Color(1, 1, 1), Vector3(0, -h * 0.5 - 0.14, 0.02))
			l.outline_size = 14
			l.outline_modulate = Color(0.17, 0.13, 0.12)
	s.caption = l


## 사진 액자. 사람 사진과 AI 사진이 같은 액자·같은 설명을 쓴다.
static func _build_photo(s) -> void:
	var is_fake: bool = s.category == Game.Cat.DISGUISED
	var id: String = s.kind if PHOTOS.has(s.kind) else "dog"
	var sp := sprite(s.visual, "photo_%s_%s" % [id, "ai" if is_fake else "human"], PHOTO_W)
	var w := PHOTO_W
	var h: float = w * float(sp.texture.get_height()) / float(sp.texture.get_width())
	s.sprite = sp
	s.size = Vector2(w, h)
	s.radius = maxf(w, h) * 0.5
	s.hp = 2.5
	s.main_color = Color(0.96, 0.95, 0.92)
	# 설명: 액자 아래 여백 (그림 높이 480 중 330~470 구간)
	var l := Fx.label(s.visual, PHOTOS[id], 40, Color(0.17, 0.13, 0.12), Vector3(0, -h * 0.333, 0.02), false, 340.0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.caption = l
	# AI 판별(Q)로 드러나는 도장. 평소엔 숨겨 둔다.
	var stamp_text: String = "AI 생성" if is_fake else "사람이 만듦 ✓"
	var stamp_col: Color = Color(1.0, 0.15, 0.15) if is_fake else Color(0.15, 0.75, 0.35)
	var stamp := Fx.label(s.visual, stamp_text, 96 if is_fake else 72, stamp_col, Vector3(0, h * 0.12, 0.05))
	stamp.rotation.z = -0.25
	stamp.outline_size = 18
	stamp.outline_modulate = Color(1, 1, 1, 1)
	stamp.no_depth_test = true
	stamp.visible = false
	s.tag_label = stamp
