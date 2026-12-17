extends RefCounted
## 슬롭과 진짜 작품의 생김새·문구. 문구를 추가하려면 아래 배열에 한 줄씩 넣으면 된다.
##
## 위장 슬롭(DISGUISED)은 사람이 만든 진짜(HUMAN)와 똑같은 카드 모양이다.
## 차이는 문체뿐: "단순한 ~를 넘어", "여정", "결론적으로", "어우러진", 줄표(—) 같은 AI 말투.
## 플레이어는 글을 읽고 구분하거나 Q(AI 판별)로 확인한다.

const Fx := preload("res://scripts/fx.gd")

const OBVIOUS_KINDS := ["hand", "poster", "ramble", "thumb"]
const CARD_FAMILIES := ["review", "post", "photo"]

# --- 노골적 AI 슬롭 문구 ---

const POSTER_TEXTS := [
	"GRAND\nOPNEING\nSAEL!!",
	"HAPPPY\nBRITHDAY\nMOM",
	"CAFFE\nESPRSOO\n50% ÖFF",
	"그랜드 오픈닝\n대박 셰일",
	"생일 춖하해\n사랑헤요",
	"WELCOM\nTO TEH\nPARTTY",
	"신메뉴 출시\n맛잇는 버거",
]

const RAMBLE_TEXTS := [
	"물론입니다! 좋은 질문이에요. 결론부터 말씀드리면, 이 주제는 다양한 측면에서 살펴볼 필요가 있습니다. 첫째,",
	"요약하자면, 이 글의 요약은 다음과 같습니다. 요약: 요약은 중요합니다. 다시 요약하면,",
	"훌륭한 관점입니다! 이 문제는 단순한 질문을 넘어 우리 모두의 여정이라고 할 수 있습니다. 먼저 배경부터",
	"다음은 점심 메뉴를 고르는 10가지 핵심 전략입니다. 1. 배고픔을 인식하기 2. 메뉴를 고려하기 3.",
	"이 질문에 답하기 전에, 질문이 무엇인지 깊이 탐구(delve)해 보는 것이 중요합니다. 탐구란",
]

const THUMB_TEXTS := [
	"충격!!\n실화?",
	"이거 모르면\n손해",
	"AI가 다\n해줍니다",
	"역대급\n꿀팁 ㄷㄷ",
]

const BULLET_TEXTS := [
	"Certainly!", "물론이죠!", "좋은 질문!", "Delve", "결론적으로", "다양한 측면",
	"여정", "혁신적인", "핵심은", "As an AI", "도움이 되었나요?",
]

# --- 카드형: 사람 vs 위장 슬롭 ---

const CARD_COLORS := {
	"review": Color(0.95, 0.6, 0.15),
	"post": Color(0.25, 0.55, 0.95),
	"photo": Color(0.35, 0.35, 0.42),
}

const HANDLES := ["@퇴근하고싶다", "@점심메뉴장인", "@고양이집사3년차", "@월요병환자", "@동네빵집러버"]

const HUMAN_TEXTS := {
	"review": [
		"라떼 맛있음. 근데 의자 딱딱해서 허리 나감 ㅋㅋ 그래도 또 감",
		"사장님이 쿠키 서비스로 주심. 맛은 그냥 그럼",
		"주차 지옥. 음식은 괜찮았는데 30분 기다림",
		"국물은 좋은데 좀 짬. 별 셋",
		"알바생 친절함. 화장실이 밖에 있어서 추웠음",
	],
	"post": [
		"버스 놓쳐서 걸어옴. 다리 아픔",
		"고양이가 키보드 밟아서 보고서 날아감;;",
		"점심 뭐 먹지 고민하다 3시 됨",
		"퇴근!!! 오늘은 아무것도 안 할 거임",
		"택배 왔는데 내가 뭘 시켰는지 기억 안 남",
	],
	"photo": [
		"우리 집 강아지 (흔들림)",
		"딸이 그려준 내 얼굴. 코가 두 개임",
		"직접 끓인 김치찌개. 비주얼은 별로",
		"출근길 하늘. 폰카라 좀 흐림",
	],
}

const DISGUISED_TEXTS := {
	"review": [
		"이곳은 단순한 카페를 넘어, 일상에 특별한 쉼표를 선사하는 공간입니다.",
		"맛과 분위기, 서비스까지 — 모든 요소가 조화롭게 어우러진 경험이었습니다.",
		"결론적으로, 미식의 여정을 떠나고 싶은 모든 분께 강력히 추천드립니다.",
		"세심한 서비스와 정성 가득한 음식이 어우러져 잊지 못할 순간을 선사했습니다.",
	],
	"post": [
		"오늘 작은 실패를 통해 큰 성장을 배웠습니다. 여러분은 어떤 교훈을 얻으셨나요?",
		"생산성의 핵심은 무엇일까요? 바로 '꾸준함'입니다.",
		"퇴근길 노을을 보며 깨달았습니다. 진정한 행복은 멀리 있지 않다는 것을.",
		"새로운 도전 앞에서 설렘과 두려움이 공존합니다. 그것이 바로 성장의 여정이죠.",
	],
	"photo": [
		"따스한 햇살 아래 평화롭게 휴식을 취하는 사랑스러운 강아지",
		"황금빛 노을과 고요한 호수가 어우러진 완벽한 풍경",
		"정성 가득한 수제 요리, 따뜻한 가정의 맛을 담다",
		"가족과 함께한 소중한 순간 — 행복이 가득한 하루",
	],
}


## s = slop.gd 인스턴스. s.kind / s.category를 보고 생김새를 만든다.
static func build(s) -> void:
	match s.kind:
		"hand":
			_build_hand(s)
		"poster":
			_build_poster(s)
		"ramble":
			_build_ramble(s)
		"thumb":
			_build_thumb(s)
		"bullet":
			_build_bullet(s)
		_:
			_build_card(s)


static func _build_hand(s) -> void:
	var root: Node3D = s.body
	var skin := Fx.mat(Color(1.0, 0.78, 0.64))
	skin.roughness = 0.25  # 수상하게 매끈한 피부
	s.main_color = Color(1.0, 0.78, 0.64)
	s.tint_meshes.append(Fx.mesh(root, Fx.box(Vector3(0.62, 0.7, 0.18)), skin))
	# 손가락 5개 + 엄지 = 6개. 길이도 제각각.
	for i in 5:
		var x := lerpf(-0.26, 0.26, i / 4.0)
		var h := 0.42 + randf_range(-0.06, 0.14)
		var f := Fx.mesh(root, Fx.cylinder(0.055, h), skin, Vector3(x, 0.35 + h * 0.5, 0))
		f.rotation.z = randf_range(-0.18, 0.18)
		s.tint_meshes.append(f)
	var thumb := Fx.mesh(root, Fx.cylinder(0.065, 0.36), skin, Vector3(-0.42, 0.0, 0))
	thumb.rotation.z = 0.9
	s.tint_meshes.append(thumb)
	var tag := Fx.label(root, "(손가락 6개)", 34, Color(1, 0.35, 0.35), Vector3(0, -0.55, 0.1))
	tag.outline_size = 8
	root.scale = Vector3.ONE * 1.5
	s.radius = 0.9
	s.hp = 1.0


static func _build_poster(s) -> void:
	var root: Node3D = s.body
	var colors := [Color(1.0, 0.45, 0.75), Color(0.45, 0.8, 1.0), Color(1.0, 0.8, 0.3), Color(0.6, 1.0, 0.5)]
	var c: Color = colors.pick_random()
	s.main_color = c
	s.tint_meshes.append(Fx.mesh(root, Fx.box(Vector3(1.5, 2.0, 0.06)), Fx.mat(c, 0.4)))
	# 뭉개진 그림 덩어리
	for i in 3:
		var blob := Fx.mesh(root, Fx.sphere(randf_range(0.15, 0.3)), Fx.mat(Color(randf(), randf(), randf()), 0.3), Vector3(randf_range(-0.5, 0.5), randf_range(-0.75, -0.25), 0.05))
		blob.scale.z = 0.2
	var text: String = POSTER_TEXTS.pick_random()
	var l := Fx.label(root, text, 64, Color(0.12, 0.05, 0.18), Vector3(0, 0.35, 0.04))
	l.rotation.z = randf_range(-0.08, 0.08)
	s.radius = 1.1
	s.hp = 1.0


static func _build_ramble(s) -> void:
	var root: Node3D = s.body
	var white := Fx.mat(Color(0.95, 0.95, 0.97), 0.25)
	s.main_color = Color(0.95, 0.95, 0.97)
	s.tint_meshes.append(Fx.mesh(root, Fx.box(Vector3(2.3, 1.5, 0.12)), white))
	var tail := Fx.mesh(root, Fx.prism(Vector3(0.4, 0.4, 0.12)), white, Vector3(-0.7, -0.92, 0))
	tail.rotation.z = PI
	s.tint_meshes.append(tail)
	var text: String = RAMBLE_TEXTS.pick_random()
	Fx.label(root, text, 30, Color(0.15, 0.15, 0.2), Vector3(0, 0.08, 0.07), false, 520.0)
	Fx.label(root, "... (더 보기 ▼)", 26, Color(0.4, 0.4, 0.55), Vector3(0.55, -0.58, 0.07))
	s.radius = 1.2
	s.hp = 2.0  # 장황해서 두 번 때려야 한다


static func _build_thumb(s) -> void:
	var root: Node3D = s.body
	s.main_color = Color(0.95, 0.15, 0.1)
	s.tint_meshes.append(Fx.mesh(root, Fx.box(Vector3(1.9, 1.1, 0.06)), Fx.mat(Color(0.95, 0.15, 0.1), 0.6)))
	# 깜짝 놀란 얼굴
	var face := Fx.mesh(root, Fx.sphere(0.32), Fx.mat(Color(1.0, 0.8, 0.6)), Vector3(-0.55, -0.05, 0.08))
	face.scale.z = 0.4
	var eye_mat := Fx.mat(Color(1, 1, 1))
	var pupil_mat := Fx.mat(Color(0, 0, 0))
	for i in 2:
		var x := -0.66 + i * 0.22
		Fx.mesh(root, Fx.sphere(0.08), eye_mat, Vector3(x, 0.05, 0.2))
		Fx.mesh(root, Fx.sphere(0.035), pupil_mat, Vector3(x, 0.05, 0.27))
	Fx.mesh(root, Fx.sphere(0.07), pupil_mat, Vector3(-0.55, -0.17, 0.2))
	var text: String = THUMB_TEXTS.pick_random()
	var l := Fx.label(root, text, 60, Color(1, 1, 0.25), Vector3(0.3, 0.05, 0.05))
	l.outline_size = 16
	l.outline_modulate = Color(0, 0, 0, 1)
	s.radius = 1.0
	s.hp = 1.0


static func _build_bullet(s) -> void:
	var root: Node3D = s.body
	s.main_color = Color(0.92, 0.95, 1.0)
	s.tint_meshes.append(Fx.mesh(root, Fx.sphere(0.32), Fx.mat(Color(0.92, 0.95, 1.0), 1.2)))
	var l := Fx.label(root, s.bullet_text, 40, Color(0.1, 0.1, 0.18), Vector3(0, 0.55, 0), true)
	l.outline_size = 10
	l.outline_modulate = Color(1, 1, 1, 1)
	s.radius = 0.4
	s.hp = 1.0


## 리뷰 / SNS 글 / 사진 카드. 사람(HUMAN)과 위장 슬롭(DISGUISED)이 같은 모양을 쓴다.
static func _build_card(s) -> void:
	var root: Node3D = s.body
	var fam: String = s.kind
	var is_fake: bool = s.category == Game.Cat.DISGUISED
	var paper := Color(0.97, 0.96, 0.92)
	s.main_color = paper
	s.tint_meshes.append(Fx.mesh(root, Fx.box(Vector3(2.0, 1.4, 0.05)), Fx.mat(paper)))
	var header_col: Color = CARD_COLORS.get(fam, Color(0.5, 0.5, 0.5))
	s.tint_meshes.append(Fx.mesh(root, Fx.box(Vector3(2.0, 0.28, 0.06)), Fx.mat(header_col), Vector3(0, 0.56, 0.005)))

	var header := "방문자 리뷰"
	if fam == "post":
		header = HANDLES.pick_random()
	elif fam == "photo":
		header = "사진 · 방금 업로드"
	Fx.label(root, header, 30, Color(1, 1, 1), Vector3(0, 0.56, 0.04))

	var pool: Array = DISGUISED_TEXTS[fam] if is_fake else HUMAN_TEXTS[fam]
	var text: String = pool.pick_random()
	if fam == "photo":
		_build_picture(root, is_fake)
		s.text_label = Fx.label(root, text, 24, Color(0.15, 0.15, 0.2), Vector3(0, -0.47, 0.04), false, 470.0)
	else:
		if fam == "review":
			var stars: String = "★★★★★" if is_fake else ["★★★☆☆", "★★★★☆", "★★☆☆☆"].pick_random()
			Fx.label(root, stars, 30, Color(1.0, 0.7, 0.1), Vector3(0, 0.3, 0.04))
		s.text_label = Fx.label(root, text, 30, Color(0.15, 0.15, 0.2), Vector3(0, -0.12, 0.04), false, 470.0)

	# Q(AI 판별)로 드러나는 도장. 평소엔 숨겨 둔다.
	var stamp_text: String = "AI 생성" if is_fake else "사람이 만듦 ✓"
	var stamp_col: Color = Color(1.0, 0.15, 0.15) if is_fake else Color(0.2, 0.9, 0.4)
	var stamp := Fx.label(root, stamp_text, 80 if is_fake else 56, stamp_col, Vector3(0, 0, 0.12))
	stamp.rotation.z = -0.25
	stamp.outline_size = 14
	stamp.outline_modulate = Color(1, 1, 1, 1)
	stamp.no_depth_test = true
	stamp.visible = false
	s.tag_label = stamp
	root.scale = Vector3.ONE * 1.15
	s.radius = 1.25
	s.hp = 1.0


## 사진 영역. 사람 사진은 흐릿하고 삐뚤삐뚤, 위장 슬롭은 지나치게 번쩍이고 완벽하다.
static func _build_picture(root: Node3D, is_fake: bool) -> void:
	if is_fake:
		Fx.mesh(root, Fx.box(Vector3(1.1, 0.62, 0.03)), Fx.mat(Color(1.0, 0.55, 0.3), 0.9), Vector3(0, 0.08, 0.03))
		Fx.mesh(root, Fx.box(Vector3(1.1, 0.2, 0.035)), Fx.mat(Color(0.3, 0.45, 1.0), 0.8), Vector3(0, -0.13, 0.035))
		Fx.mesh(root, Fx.sphere(0.13), Fx.mat(Color(1.0, 0.95, 0.5), 3.0), Vector3(0, 0.12, 0.05))
	else:
		Fx.mesh(root, Fx.box(Vector3(1.1, 0.62, 0.03)), Fx.mat(Color(0.55, 0.52, 0.48)), Vector3(0.02, 0.08, 0.03))
		var blob := Fx.mesh(root, Fx.sphere(0.18), Fx.mat(Color(0.45, 0.32, 0.2)), Vector3(randf_range(-0.25, 0.25), 0.02, 0.05))
		blob.scale = Vector3(1.4, 0.8, 0.3)
		blob.rotation.z = randf_range(-0.4, 0.4)
