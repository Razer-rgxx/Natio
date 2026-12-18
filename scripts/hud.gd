extends CanvasLayer
## 화면 UI: 점수, 버틴 시간과 쏟는 양 단계, 찻지피티 대사 자막, 슬롭 수위/마나/Regenerate, 연쇄,
## 조준점(손 커서), 손 인식 상태, 시작/일시정지/프롬프트 카드(업그레이드)/결과 화면.
##
## 모양: 옛날 PC 게임 창처럼 각진 픽셀 창 + 갈무리 글꼴. 둥근 모서리·흐린 그림자·기울기 없음.
## 글자 크기는 픽셀이 고르게 나오는 배수만 쓴다 (갈무리11 = 24/36/48/72, 갈무리9 = 20).
## 조작 설명과 규칙은 시작 화면에만 둔다 (게임 중 화면 아래 설명 줄은 없음).

const BG := Color(0.06, 0.05, 0.1, 0.95)
const LINE := Color(0.9, 0.86, 0.78)
const TEXT := Color(0.94, 0.91, 0.85)
const DIM := Color(0.62, 0.59, 0.66)
const ACCENT := Color(1.0, 0.76, 0.24)
const RED := Color(0.96, 0.33, 0.27)
const GREEN := Color(0.5, 0.9, 0.55)
const PINK := Color(0.98, 0.5, 0.74)
const BLUE := Color(0.4, 0.65, 1.0)
const CARD_SIZE := Vector2i(320, 260)

## 시작 화면 규칙 (줄이지 말 것: 게임 규칙은 여기서만 설명한다)
const RULES := [
	"찻지피티가 슬롭을 쉬지 않고 쏟아붓는다. 시간이 갈수록 더 많이 쏟는다.",
	"바닥에 쌓인 슬롭만큼 수위가 오른다. 수위 100%에서 3초를 넘기면 파묻혀서 끝.",
	"번개, 불덩이, 돌풍으로 더미째 박살 내라. 염력으로 한 무더기 집어서 찻지피티 입에 도로 던져 넣어도 된다.",
	"더미 사이로 흰 빛줄기가 솟으면 사진이다. 사람이 만든 진짜면 보관함으로 구하자. 500점에, 주변 슬롭까지 치워 준다.",
	"AI가 만든 가짜를 보관하거나 진짜를 부수면 수위가 확 오른다. 다리 개수, 해 개수를 잘 볼 것.",
	"슬롭을 많이 부술 때마다 프롬프트 카드를 한 장 골라 마법을 키운다.",
]
## 마우스 조작: 짧은 것은 두 칸씩, 긴 것은 한 줄씩
const KEYS_SHORT := [["WASD", "걷기"], ["Shift", "대시"], ["좌클릭", "번개"], ["Q", "AI 판별"], ["Space", "점프"], ["Esc", "일시정지"]]
const KEYS_LONG := [
	["꾹 눌렀다 떼기", "불덩이. 오래 누를수록 크게 터진다"],
	["우클릭", "돌풍. 앞쪽 슬롭을 한꺼번에 날린다. 사진을 들고 있으면 보관함으로"],
	["E", "누르는 동안 한 무더기 집기, 떼면 던지기"],
	["R", "Regenerate. 게이지가 차면 경기장을 싹 쓸어버린다"],
]
const GESTURES := [
	["검지", "번개"], ["주먹 쥐었다 펴기", "불덩이"], ["손바닥", "돌풍"], ["락앤롤", "잡기, 풀면 던지기"],
	["브이", "AI 판별"], ["엄지 아래", "Regenerate"], ["사진 들고 엄지 위", "보관"],
]

const GESTURE_COLORS := {
	"Closed_Fist": Color(1.0, 0.6, 0.25),
	"Open_Palm": Color(0.6, 0.9, 1.0),
	"Pointing_Up": Color(0.6, 0.9, 1.0),
	"Victory": Color(1.0, 0.85, 0.3),
	"Thumb_Up": Color(0.6, 1.0, 0.7),
	"Thumb_Down": Color(0.5, 1.0, 0.65),
}


## 픽셀 창 테두리: 각진 테두리, 계단 모양 모서리, 번지지 않는 그림자
class PixelFrame extends StyleBox:
	var bg := Color(0.06, 0.05, 0.1, 0.95)
	var line := Color(0.9, 0.86, 0.78)
	var width := 4
	var shadow := 6

	func _draw(ci: RID, r: Rect2) -> void:
		if shadow > 0:
			_notched(ci, Rect2(r.position + Vector2(shadow, shadow), r.size), width, Color(0, 0, 0, 0.6))
		if width > 0:
			_notched(ci, r, width, line)
		_notched(ci, r.grow(-width), width * 0.5, bg)

	func _notched(ci: RID, r: Rect2, n: float, c: Color) -> void:
		RenderingServer.canvas_item_add_rect(ci, Rect2(r.position.x + n, r.position.y, r.size.x - 2.0 * n, r.size.y), c)
		RenderingServer.canvas_item_add_rect(ci, Rect2(r.position.x, r.position.y + n, r.size.x, r.size.y - 2.0 * n), c)


## 칸으로 나뉜 막대 (수위, 마나, Regenerate, 단계)
class SegBar extends Control:
	var value := 0.0          # 0~1
	var segments := 20
	var seg_w := 12
	var gap := 2
	var fill := Color(1, 1, 1)
	var empty := Color(1, 1, 1, 0.1)

	func setup(n: int, w: int, h: int, c: Color) -> void:
		segments = n
		seg_w = w
		fill = c
		custom_minimum_size = Vector2(4 + n * w + (n - 1) * gap, h)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.75))
		var lit := value * segments
		for i in segments:
			var on := float(i) + 0.5 < lit
			draw_rect(Rect2(2 + i * (seg_w + gap), 2, seg_w, size.y - 4), fill if on else empty)


## 조준점. 마우스면 가운데 십자, 손이면 손 위치를 따라다니는 고리.
class Cursor extends Control:
	var hand_mode := false
	var color := Color(1, 1, 1, 0.9)
	var grab_ready := false
	var holding := false
	var t := 0.0

	func _draw() -> void:
		var shadow := Color(0, 0, 0, 0.55)
		if hand_mode:
			draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 40, shadow, 6.0, true)
			draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 40, color, 3.0, true)
			draw_circle(Vector2.ZERO, 3.5, color)
		else:
			for r in [Rect2(-1, -11, 2, 7), Rect2(-1, 4, 2, 7), Rect2(-11, -1, 7, 2), Rect2(4, -1, 7, 2), Rect2(-1, -1, 2, 2)]:
				draw_rect(r.grow(1.0), shadow)
				draw_rect(r, color)
		if grab_ready or holding:
			var purple := Color(0.8, 0.6, 1.0, 0.95)
			var rad := 31.0 + (2.5 * sin(t * 8.0) if grab_ready else 0.0)
			# 잡을 수 있으면 끊긴 고리, 들고 있으면 꽉 찬 고리
			if holding:
				draw_arc(Vector2.ZERO, rad, 0.0, TAU, 48, purple, 3.0, true)
			else:
				for i in 4:
					var a := t * 1.5 + i * TAU / 4.0
					draw_arc(Vector2.ZERO, rad, a, a + 0.9, 12, purple, 3.0, true)


var root: Control
var subtitle: Label
var subtitle_box: PanelContainer
var time_label: Label
var stage_label: Label
var stage_bar: SegBar
var level_label: Label
var level_bar: SegBar
var combo_label: Label
var combo_mult_label: Label
var combo_box: VBoxContainer
var bury_rect: ColorRect
var mana_bar: SegBar
var gauge_bar: SegBar
var gauge_label: Label
var score_label: Label
var stat_label: Label
var card_label: Label
var popup_label: Label
var hand_status: Label
var upgrades_label: Label
var cursor: Cursor
var cursor_label: Label
var charge_bar: SegBar
var hurt_rect: ColorRect
var hud_group: Control
var title_panel: Control
var title_hand_note: Label
var best_label: Label
var start_label: Label
var pause_panel: Control
var pause_label: Label
var pause_stats: Label
var upgrade_panel: Control
var upgrade_title: Label
var upgrade_sub: Label
var upgrade_footer: Label
var card_row: HBoxContainer
var cards: Array[PanelContainer] = []
var card_hover := -1
var card_style: PixelFrame
var card_hi_style: PixelFrame
var result_panel: Control
var result_title: Label
var result_record: Label
var result_grid: GridContainer
var result_hint: Label
var copy_button: Button

var subtitle_time := 0.0
var popup_time := 0.0
var hurt := 0.0
var combo_pop := 0.0
var shown_level := 0.0
var t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	hurt_rect = ColorRect.new()
	hurt_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hurt_rect.color = Color(1, 0, 0, 0)
	hurt_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hurt_rect)

	# 수위가 높아지면 화면이 탁해진다 (파묻히는 느낌)
	bury_rect = ColorRect.new()
	bury_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bury_rect.color = Color(0.35, 0.12, 0.25, 0)
	bury_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bury_rect)

	hud_group = Control.new()
	hud_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_group)
	_build_hud()
	_build_title()
	_build_pause()
	_build_upgrade()
	_build_result()

	# 손 인식 상태는 어느 화면에서나 보이게 맨 위에 (웹판은 손 인식이 없어서 안 보임)
	hand_status = _text("", 20, TEXT, Game.font_small, 2)
	hand_status.anchor_left = 1.0
	hand_status.anchor_right = 1.0
	hand_status.offset_left = -520
	hand_status.offset_right = -18
	hand_status.offset_top = 12
	hand_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hand_status.visible = not Hand.web
	root.add_child(hand_status)

	Game.popup.connect(_on_popup)
	Game.boss_said.connect(_on_boss_said)
	Game.state_changed.connect(_on_state_changed)
	Game.player_hurt.connect(_on_player_hurt)
	Game.upgrade_offered.connect(_on_upgrade_offered)
	Game.combo_changed.connect(_on_combo_changed)
	_on_state_changed(Game.state)


# --- 만들기 ---

## 글자. shadow > 0 이면 그만큼 오른쪽 아래로 까만 그림자 (게임 화면 위에 바로 쓰는 글자)
func _text(text: String, size: int, color := TEXT, font: Font = null, shadow := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font != null else Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if shadow > 0:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("shadow_offset_x", shadow)
		l.add_theme_constant_override("shadow_offset_y", shadow)
		l.add_theme_constant_override("shadow_outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 여러 줄로 감기는 글자 (한글이 낱말 중간에서 안 끊기게)
func _wrap(text: String, size: int, width: float, color := TEXT, font: Font = null) -> Label:
	var l := _text(Game.keep_words(text), size, color, font)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l


func _frame(line := LINE, width := 4, shadow := 6, bg := BG, margin := 18) -> PixelFrame:
	var f := PixelFrame.new()
	f.line = line
	f.width = width
	f.shadow = shadow
	f.bg = bg
	f.set_content_margin_all(margin)
	return f


func _window(parent: Control, style: StyleBox = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", style if style != null else _frame())
	parent.add_child(p)
	return p


func _vbox(parent: Control, sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v


func _hbox(parent: Control, sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h


## 창 제목: 노란 글씨 + 아래 가는 줄
func _heading(parent: Control, text: String, color := ACCENT) -> void:
	parent.add_child(_text(text, 24, color, Game.font_bold))
	var rule := ColorRect.new()
	rule.color = Color(LINE, 0.35)
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)


## 키 / 손동작 이름표: 각진 테두리 안에 글자. 키는 노랑, 손동작은 분홍.
func _key(text: String, gesture := false) -> PanelContainer:
	var c := PINK if gesture else ACCENT
	var f := _frame(c, 2, 0, Color(0, 0, 0, 0.5), 0)
	f.content_margin_left = 8
	f.content_margin_right = 8
	f.content_margin_top = 2
	f.content_margin_bottom = 2
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.add_theme_stylebox_override("panel", f)
	p.add_child(_text(text, 20, c, Game.font_small))
	return p


## 키 + 설명 한 줄
func _key_row(key: String, desc: String, desc_width: float, gesture := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.add_child(_key(key, gesture))
	var d := _wrap(desc, 20, desc_width, TEXT, Game.font_small)
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.custom_minimum_size.y = 28
	d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(d)
	return row


func _seg(n: int, w: int, h: int, c: Color) -> SegBar:
	var b := SegBar.new()
	b.setup(n, w, h, c)
	return b


func _full_overlay(alpha: float) -> ColorRect:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.02, 0.06, alpha)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	return bg


func _center(parent: Control) -> CenterContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	return center


func _centered(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## 픽셀 창 버튼 (마우스를 올리면 노란 테두리, 누르면 노랑 바탕)
func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(192, 56)
	b.add_theme_font_override("font", Game.font_bold)
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_stylebox_override("normal", _frame(LINE, 4, 4, BG, 8))
	b.add_theme_stylebox_override("hover", _frame(ACCENT, 4, 4, Color(0.14, 0.11, 0.2), 8))
	b.add_theme_stylebox_override("pressed", _frame(ACCENT, 4, 0, ACCENT, 8))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", ACCENT)
	b.add_theme_color_override("font_pressed_color", BG)
	b.add_theme_color_override("font_focus_color", TEXT)
	return b


func _build_hud() -> void:
	# 왼쪽 위: 점수 + 박살/구출 + 다음 카드
	var tl := _window(hud_group, _frame(LINE, 0, 0, Color(0, 0, 0, 0.55), 12))
	tl.position = Vector2(16, 14)
	var tlv := _vbox(tl, 2)
	score_label = _text("0", 36, TEXT, Game.font_bold)
	tlv.add_child(score_label)
	stat_label = _text("", 20, DIM, Game.font_small)
	tlv.add_child(stat_label)
	card_label = _text("", 20, ACCENT, Game.font_small)
	tlv.add_child(card_label)

	# 위 가운데: 버틴 시간 + 쏟는 양 단계 + 찻지피티 대사 자막
	var top := VBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	top.anchor_left = 0.5
	top.anchor_right = 0.5
	top.offset_left = -400
	top.offset_right = 400
	top.offset_top = 10
	top.add_theme_constant_override("separation", 4)
	hud_group.add_child(top)
	time_label = _centered(_text("0:00", 36, TEXT, Game.font_bold, 3))
	top.add_child(time_label)
	var stage_row := HBoxContainer.new()
	stage_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stage_row.add_theme_constant_override("separation", 10)
	top.add_child(stage_row)
	stage_label = _text("", 20, Color(1.0, 0.7, 0.55), Game.font_small, 2)
	stage_row.add_child(stage_label)
	stage_bar = _seg(Game.STAGE_BAR, 10, 14, Color(1.0, 0.55, 0.4))
	stage_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stage_row.add_child(stage_bar)
	var sub_center := CenterContainer.new()
	sub_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sub_center)
	subtitle_box = _window(sub_center, _frame(LINE, 0, 0, Color(0, 0, 0, 0.6), 8))
	subtitle = _wrap("", 20, 720, TEXT, Game.font_small)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_box.add_child(subtitle)

	# 오른쪽 가운데: 연쇄
	combo_box = VBoxContainer.new()
	combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo_box.anchor_left = 1.0
	combo_box.anchor_right = 1.0
	combo_box.anchor_top = 0.42
	combo_box.anchor_bottom = 0.42
	combo_box.offset_left = -330
	combo_box.offset_right = -30
	combo_box.offset_top = -60
	combo_box.offset_bottom = 60
	combo_box.add_theme_constant_override("separation", 0)
	combo_box.modulate.a = 0.0
	hud_group.add_child(combo_box)
	combo_label = _text("", 48, ACCENT, Game.font_bold, 4)
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_box.add_child(combo_label)
	combo_mult_label = _text("", 36, Color(1.0, 0.55, 0.3), Game.font_bold, 3)
	combo_mult_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_box.add_child(combo_mult_label)

	# 왼쪽 아래: 슬롭 수위 / 마나 / Regenerate
	var bl := _window(hud_group, _frame(LINE, 0, 0, Color(0, 0, 0, 0.55), 12))
	bl.anchor_top = 1.0
	bl.anchor_bottom = 1.0
	bl.offset_left = 16
	bl.offset_bottom = -16
	bl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var blv := _vbox(bl, 4)
	level_label = _text("", 24, TEXT, Game.font_bold)
	blv.add_child(level_label)
	level_bar = _seg(25, 12, 22, PINK)
	blv.add_child(level_bar)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	blv.add_child(gap)
	var mana_row := _hbox(blv, 10)
	var ml := _text("마나", 20, BLUE, Game.font_small)
	ml.custom_minimum_size = Vector2(60, 0)
	mana_row.add_child(ml)
	mana_bar = _seg(20, 12, 14, BLUE)
	mana_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mana_row.add_child(mana_bar)
	gauge_label = _text("Regenerate (R)", 20, GREEN, Game.font_small)
	blv.add_child(gauge_label)
	gauge_bar = _seg(25, 12, 14, GREEN)
	blv.add_child(gauge_bar)

	# 오른쪽 아래: 적용된 프롬프트
	upgrades_label = _text("", 20, Color(0.7, 1.0, 0.75), Game.font_small, 2)
	upgrades_label.anchor_left = 1.0
	upgrades_label.anchor_right = 1.0
	upgrades_label.anchor_top = 1.0
	upgrades_label.anchor_bottom = 1.0
	upgrades_label.offset_left = -460
	upgrades_label.offset_right = -18
	upgrades_label.offset_top = -260
	upgrades_label.offset_bottom = -18
	upgrades_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	upgrades_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hud_group.add_child(upgrades_label)

	# 조준점 + 충전 바 + 잡기 안내
	cursor = Cursor.new()
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_group.add_child(cursor)
	charge_bar = _seg(10, 6, 10, Color(1.0, 0.55, 0.15))
	charge_bar.position = Vector2(-charge_bar.size.x * 0.5, 40)
	cursor.add_child(charge_bar)
	cursor_label = _text("", 20, Color(0.9, 0.8, 1.0), Game.font_small, 2)
	cursor_label.position = Vector2(40, -14)
	cursor_label.size = Vector2(360, 28)
	cursor.add_child(cursor_label)

	# 알림 (화면 위쪽 1/3)
	popup_label = _centered(_text("", 36, TEXT, Game.font_bold, 3))
	popup_label.anchor_left = 0.0
	popup_label.anchor_right = 1.0
	popup_label.anchor_top = 0.3
	popup_label.anchor_bottom = 0.3
	popup_label.offset_top = -30
	popup_label.offset_bottom = 30
	hud_group.add_child(popup_label)


## 시작 화면: 위에 제목, 왼쪽 규칙 창, 오른쪽 조작 창, 아래 시작 안내
func _build_title() -> void:
	title_panel = _full_overlay(0.6)

	var logo := HBoxContainer.new()
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.position = Vector2(40, 22)
	logo.add_theme_constant_override("separation", 24)
	title_panel.add_child(logo)
	logo.add_child(_text("찻지피티", 72, TEXT, Game.font_bold, 6))
	logo.add_child(_text("슬롭 파괴", 72, RED, Game.font_bold, 6))

	best_label = _text("", 20, DIM, Game.font_small)
	best_label.anchor_left = 1.0
	best_label.anchor_right = 1.0
	best_label.offset_left = -560
	best_label.offset_right = -40
	best_label.offset_top = 56
	best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title_panel.add_child(best_label)

	# 왼쪽: 규칙
	var rules_win := _window(title_panel)
	rules_win.position = Vector2(40, 122)
	rules_win.custom_minimum_size = Vector2(620, 520)
	var rv := _vbox(rules_win, 16)
	_heading(rv, "규칙")
	for i in RULES.size():
		var row := _hbox(rv, 10)
		var num := _text("%d." % (i + 1), 20, ACCENT, Game.font_small)
		num.custom_minimum_size = Vector2(26, 0)
		num.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(num)
		var text := _wrap(RULES[i], 20, 540, TEXT, Game.font_small)
		text.add_theme_constant_override("line_spacing", 4)
		row.add_child(text)

	# 오른쪽: 조작
	var keys_win := _window(title_panel)
	keys_win.anchor_left = 1.0
	keys_win.anchor_right = 1.0
	keys_win.offset_left = -40 - 548
	keys_win.offset_right = -40
	keys_win.offset_top = 122
	keys_win.custom_minimum_size = Vector2(548, 520)
	var kv := _vbox(keys_win, 8)
	_heading(kv, "조작 (마우스·키보드)")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 6)
	for k in KEYS_SHORT:
		grid.add_child(_key_row(k[0], k[1], 140))
	kv.add_child(grid)
	for k in KEYS_LONG:
		kv.add_child(_key_row(k[0], k[1], 300))

	if Hand.web:
		var note := _wrap("웹캠 손동작은 PC판(Godot)에서만 된다", 20, 500, DIM, Game.font_small)
		kv.add_child(note)
	else:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 2)
		kv.add_child(gap)
		var head := _hbox(kv, 14)
		head.add_child(_text("손동작", 24, PINK, Game.font_bold))
		title_hand_note = _text("H를 누르면 웹캠이 켜진다", 20, DIM, Game.font_small)
		title_hand_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(title_hand_note)
		var g2 := GridContainer.new()
		g2.columns = 2
		g2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g2.add_theme_constant_override("h_separation", 16)
		g2.add_theme_constant_override("v_separation", 6)
		for g in GESTURES:
			g2.add_child(_key_row(g[0], g[1], 80, true))
		kv.add_child(g2)

	# 아래: 시작 (깜빡임)
	start_label = _centered(_text("▶ 클릭해서 시작", 36, ACCENT, Game.font_bold, 3))
	start_label.anchor_left = 0.0
	start_label.anchor_right = 1.0
	start_label.anchor_top = 1.0
	start_label.anchor_bottom = 1.0
	start_label.offset_top = -66
	start_label.offset_bottom = -20
	title_panel.add_child(start_label)


func _build_pause() -> void:
	pause_panel = _full_overlay(0.6)
	var win := _window(_center(pause_panel), _frame(LINE, 4, 6, BG, 28))
	var col := _vbox(win, 14)
	col.add_child(_centered(_text("일시정지", 48, TEXT, Game.font_bold)))
	pause_stats = _centered(_text("", 20, DIM, Game.font_small))
	col.add_child(pause_stats)
	pause_label = _centered(_text("클릭하면 계속 (Esc나 P도 됨)", 24, ACCENT))
	col.add_child(pause_label)


func _build_upgrade() -> void:
	upgrade_panel = _full_overlay(0.75)
	card_style = _frame(LINE, 4, 6, BG, 18)
	card_hi_style = _frame(ACCENT, 4, 6, Color(0.13, 0.1, 0.18, 0.98), 18)
	var col := _vbox(_center(upgrade_panel), 12)
	upgrade_title = _centered(_text("프롬프트 카드", 48, ACCENT, Game.font_bold, 4))
	col.add_child(upgrade_title)
	upgrade_sub = _centered(_text("", 24, TEXT, Game.font, 2))
	col.add_child(upgrade_sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	col.add_child(gap)
	card_row = HBoxContainer.new()
	card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	card_row.add_theme_constant_override("separation", 28)
	card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(card_row)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 14)
	col.add_child(gap2)
	upgrade_footer = _centered(_text("", 24, ACCENT, Game.font, 2))
	col.add_child(upgrade_footer)


## 카드 한 장. 컨테이너는 자식 위치를 덮어써서, 빈 Control(받침)에 올려 고른 카드만 살짝 들어 올린다.
func _make_card(i: int, u: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(CARD_SIZE)
	card.size = Vector2(CARD_SIZE)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", card_style)
	var v := _vbox(card, 10)
	v.add_child(_text("[%d]" % (i + 1), 36, ACCENT, Game.font_bold))
	v.add_child(_wrap("\"%s\"" % u["prompt"], 24, 276, TEXT))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(spacer)
	v.add_child(_wrap(str(u["effect"]), 20, 276, GREEN, Game.font_small))
	var have := Game.up(u["id"])
	v.add_child(_text("지금 %d / 최대 %d" % [have, int(u["max"])], 20, DIM, Game.font_small))
	card.gui_input.connect(_on_card_input.bind(i))
	card.mouse_entered.connect(func(): card_hover = i)
	card.mouse_exited.connect(func():
		if card_hover == i:
			card_hover = -1)
	return card


func _build_result() -> void:
	result_panel = _full_overlay(0.7)
	var sb := _frame(LINE, 4, 6, BG, 0)
	sb.content_margin_left = 44
	sb.content_margin_right = 44
	sb.content_margin_top = 26
	sb.content_margin_bottom = 30
	var win := _window(_center(result_panel), sb)
	win.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := _vbox(win, 12)
	result_title = _centered(_text("파묻혔다", 72, RED, Game.font_bold, 6))
	col.add_child(result_title)
	result_record = _centered(_text("", 24, ACCENT, Game.font_bold))
	col.add_child(result_record)
	result_grid = GridContainer.new()
	result_grid.columns = 2
	result_grid.add_theme_constant_override("h_separation", 48)
	result_grid.add_theme_constant_override("v_separation", 4)
	col.add_child(result_grid)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	col.add_child(gap)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	col.add_child(buttons)
	copy_button = _button("결과 복사")
	copy_button.pressed.connect(_on_copy_pressed)
	buttons.add_child(copy_button)
	var retry := _button("다시 하기")
	retry.pressed.connect(_on_retry_pressed)
	buttons.add_child(retry)
	result_hint = _centered(_text("", 20, DIM, Game.font_small))
	col.add_child(result_hint)


# --- 매 프레임 ---

func _process(delta: float) -> void:
	t += delta
	var hand_on: bool = Hand.online()
	var hand_active: bool = Hand.is_active()

	_update_level(delta)
	mana_bar.value = Game.mana / Game.MAX_MANA
	mana_bar.queue_redraw()
	gauge_bar.value = Game.gauge / Game.GAUGE_MAX
	gauge_bar.queue_redraw()
	var regen_key := "엄지 아래" if hand_on else "R"
	if Game.gauge >= Game.GAUGE_MAX:
		gauge_label.text = "Regenerate 준비 완료 (%s)" % regen_key
		gauge_label.visible = fmod(t, 0.5) < 0.32
	else:
		gauge_label.text = "Regenerate (%s)" % regen_key
		gauge_label.visible = true

	score_label.text = "%d점" % Game.score
	stat_label.text = "박살 %d   구출 %d" % [Game.slop_destroyed, Game.rescued]
	var left := Game.next_card_at - Game.slop_destroyed
	card_label.text = "다음 카드까지 %d장" % left if left > 0 and left < 100000 else ""
	card_label.visible = card_label.text != ""
	var sec := int(Game.play_time)
	time_label.text = "%d:%02d" % [sec / 60, sec % 60]
	stage_label.text = "쏟는 양 %d단계" % Game.stage
	stage_bar.value = minf(1.0, float(Game.stage) / float(Game.STAGE_BAR))
	stage_bar.queue_redraw()

	combo_pop = maxf(0.0, combo_pop - delta * 5.0)
	combo_box.pivot_offset = combo_box.size * Vector2(1.0, 0.5)
	combo_box.scale = Vector2.ONE * (1.0 + 0.3 * combo_pop)
	if Game.combo < 3:
		combo_box.modulate.a = maxf(0.0, combo_box.modulate.a - delta * 3.0)

	_update_cursor(hand_active)
	_update_hand_status(hand_on, hand_active)
	if Game.state == Game.State.UPGRADE:
		_update_cards(hand_active)

	popup_time = maxf(0.0, popup_time - delta)
	popup_label.modulate.a = clampf(popup_time, 0.0, 1.0)
	subtitle_time = maxf(0.0, subtitle_time - delta)
	subtitle_box.modulate.a = clampf(subtitle_time, 0.0, 1.0)
	hurt = maxf(0.0, hurt - delta * 2.5)
	hurt_rect.color = Color(1, 0, 0, hurt * 0.35)
	# 깜빡임 (옛날 게임처럼 켰다 껐다)
	var blink_on := fmod(t, 1.0) < 0.62
	start_label.visible = blink_on
	upgrade_footer.visible = blink_on or Game.state_time < 1.0
	start_label.text = "▶ 클릭이나 엄지 위로 시작" if hand_on else "▶ 클릭해서 시작"
	pause_label.text = "클릭하거나 엄지 위로 계속 (Esc나 P도 됨)" if hand_on else "클릭하면 계속 (Esc나 P도 됨)"


func _update_cursor(hand_active: bool) -> void:
	var player = Game.player
	var caster = null
	if player != null and is_instance_valid(player):
		cursor.position = player.aim_screen_point()
		caster = player.caster
	else:
		cursor.position = root.size * 0.5
	cursor.t = t
	cursor.hand_mode = hand_active
	cursor.color = GESTURE_COLORS.get(Hand.gesture, Color(1, 1, 1, 0.9)) if hand_active else Color(1, 1, 1, 0.9)

	var charge := 0.0
	var holding := false
	var can_grab := false
	var photo := false
	var count := 0
	if caster != null:
		if caster.charging:
			charge = caster.charge
		holding = not caster.held.is_empty()
		count = caster.held.size()
		photo = holding and caster.holding_photo()
		can_grab = not holding and caster.grab_candidate != null
	cursor.holding = holding
	cursor.grab_ready = can_grab
	charge_bar.visible = charge > 0.0
	charge_bar.value = charge
	charge_bar.queue_redraw()

	var text := ""
	var by_hand: bool = hand_active and holding and caster.hold_by_hand
	if photo:
		text = "엄지 위면 보관함, 풀면 던지기" if by_hand else "우클릭이면 보관함, E 떼면 던지기"
	elif holding:
		text = ("풀면 던지기 (%d장)" if by_hand else "E 떼면 던지기 (%d장)") % count
	elif can_grab:
		var target_photo: bool = caster.grab_candidate.is_photo()
		if hand_active:
			text = "락앤롤: 사진 잡기" if target_photo else "락앤롤: 한 무더기 잡기"
		else:
			text = "E: 사진 잡기" if target_photo else "E: 한 무더기 잡기"
	elif hand_active:
		text = Hand.gesture_name()
	cursor_label.text = text
	cursor.queue_redraw()


func _update_level(delta: float) -> void:
	var lv := Game.level()
	shown_level = lerpf(shown_level, lv, minf(1.0, delta * 6.0))
	level_bar.value = minf(1.0, shown_level)
	var col := GREEN.lerp(ACCENT, clampf(lv / 0.6, 0.0, 1.0))
	if lv > 0.6:
		col = ACCENT.lerp(RED, clampf((lv - 0.6) / 0.4, 0.0, 1.0))
	if lv >= 1.0 and fmod(t, 0.25) < 0.12:
		col = Color(1, 1, 1)
	level_bar.fill = col
	level_bar.queue_redraw()
	if Game.bury_time > 0.0 and lv >= 1.0:
		level_label.text = "파묻히는 중! %.1f초" % maxf(0.0, Game.BURY_TIME - Game.bury_time)
		level_label.add_theme_color_override("font_color", RED)
	else:
		level_label.text = "슬롭 수위 %d%%" % roundi(lv * 100.0)
		level_label.add_theme_color_override("font_color", TEXT if lv < 0.85 else RED)
	var murk := clampf((lv - 0.7) / 0.3, 0.0, 1.0) * 0.28
	if Game.bury_time > 0.0:
		murk += Game.bury_time / Game.BURY_TIME * 0.35
	bury_rect.color.a = murk if Game.state == Game.State.PLAYING else 0.0


func _on_combo_changed(combo: int) -> void:
	if combo >= 3:
		combo_label.text = "%d 연쇄" % combo
		combo_mult_label.text = "x%.1f" % Game.combo_mult()
		combo_box.modulate.a = 1.0
		combo_pop = 1.0


func _update_hand_status(hand_on: bool, hand_active: bool) -> void:
	if Hand.web:
		return
	hand_status.visible = Game.state != Game.State.TITLE
	if title_hand_note != null:
		if not Hand.listening:
			title_hand_note.text = "포트 %d가 사용 중이라 손 인식을 못 켬" % Hand.PORT
		elif not hand_on:
			title_hand_note.text = "H를 누르면 웹캠이 켜진다"
		elif not hand_active:
			title_hand_note.text = "웹캠 연결됨. 손을 보여 줘"
		else:
			title_hand_note.text = "손 인식 중" + ("" if Hand.gesture == "None" else ": " + Hand.gesture_name())
	if not Hand.listening:
		hand_status.text = "손 인식 불가 (포트 %d 사용 중)" % Hand.PORT
		hand_status.modulate = Color(1, 0.6, 0.5)
	elif not hand_on:
		hand_status.text = "손 인식 꺼짐 (H로 켜기)"
		hand_status.modulate = Color(1, 1, 1, 0.55)
	elif not hand_active:
		hand_status.text = "손 인식 연결됨. 카메라에 손을 보여 주세요"
		hand_status.modulate = Color(1, 0.9, 0.6)
	else:
		hand_status.text = "손 인식 중" + ("" if Hand.gesture == "None" else ": " + Hand.gesture_name())
		hand_status.modulate = Color(0.7, 1.0, 0.8)


func _update_cards(hand_active: bool) -> void:
	if Hand.online():
		upgrade_footer.text = "손을 카드 쪽으로 옮기고 엄지 위 (클릭이나 1, 2, 3 키도 됨)"
	else:
		upgrade_footer.text = "클릭하거나 1, 2, 3 키"
	var pick := card_hover
	if hand_active:
		pick = Game.hand_pick_index()
	for i in cards.size():
		var hi := i == pick
		cards[i].add_theme_stylebox_override("panel", card_hi_style if hi else card_style)
		cards[i].position = Vector2(0, -10 if hi else 0)


func _refresh_upgrade_list() -> void:
	var lines: Array[String] = []
	for u in Game.UPGRADES:
		var n := Game.up(u["id"])
		if n > 0:
			lines.append(str(u["effect"]) + ("  x%d" % n if n > 1 else ""))
	upgrades_label.text = ("넣은 프롬프트\n" + "\n".join(lines)) if not lines.is_empty() else ""


# --- 신호 ---

func _on_popup(text: String, color: Color) -> void:
	popup_label.text = text
	popup_label.add_theme_color_override("font_color", color)
	popup_time = 2.0


func _on_boss_said(text: String) -> void:
	subtitle.text = Game.keep_words("찻지피티: " + text)
	subtitle_time = 4.0


func _on_player_hurt() -> void:
	hurt = 1.0


func _on_upgrade_offered(choices: Array) -> void:
	cards.clear()
	card_hover = -1
	for c in card_row.get_children():
		c.queue_free()
	for i in choices.size():
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.custom_minimum_size = Vector2(CARD_SIZE)
		card_row.add_child(holder)
		var card := _make_card(i, choices[i])
		holder.add_child(card)
		cards.append(card)
	upgrade_sub.text = "슬롭 %d장 박살. 마법에 넣을 프롬프트를 한 장 고르자" % Game.slop_destroyed


func _on_card_input(event: InputEvent, i: int) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		# 번개를 연타하던 손이 카드를 잘못 고르지 않게 잠깐 막는다
		if Game.state_time >= Game.CARD_LOCK:
			Game.choose_upgrade(i)


func _on_state_changed(state: int) -> void:
	title_panel.visible = state == Game.State.TITLE
	pause_panel.visible = state == Game.State.PAUSED
	upgrade_panel.visible = state == Game.State.UPGRADE
	result_panel.visible = state == Game.State.RESULT
	hud_group.visible = state == Game.State.PLAYING or state == Game.State.PAUSED
	_refresh_upgrade_list()
	if state == Game.State.TITLE:
		if Game.best_score > 0:
			best_label.text = "최고 점수 %d점, 가장 오래 %s 버팀" % [Game.best_score, Game.time_text(Game.best_time)]
		else:
			best_label.text = ""
	if state == Game.State.PAUSED:
		pause_stats.text = "%s 버팀, %d점" % [Game.play_time_text(), Game.score]
	if state == Game.State.RESULT:
		_fill_result()


func _result_row(name: String, value: String, warn := false) -> void:
	result_grid.add_child(_text(name, 24, DIM))
	var v := _text(value, 24, RED if warn else TEXT)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	result_grid.add_child(v)


func _fill_result() -> void:
	for c in result_grid.get_children():
		c.queue_free()
	if Game.new_record:
		result_record.text = "새 최고 점수!"
	else:
		result_record.text = "최고 점수 %d점" % Game.best_score
	_result_row("점수", "%d점" % Game.score)
	_result_row("버틴 시간", "%s (%d단계)" % [Game.play_time_text(), Game.stage])
	_result_row("박살 낸 슬롭", "%d장" % Game.slop_destroyed)
	_result_row("구한 사람 작품", "%d점" % Game.rescued)
	_result_row("들킨 가짜 사진", "%d장" % Game.disguised_caught)
	_result_row("한 방에 최대", "%d장" % Game.biggest_blast)
	_result_row("최대 연쇄", "%d" % Game.best_combo)
	_result_row("장외 / 돌려주기", "%d장 / %d장" % [Game.ring_outs, Game.returned])
	if Game.human_destroyed > 0 or Game.fakes_archived > 0:
		_result_row("실수", "진짜 부숨 %d, 가짜 보관 %d" % [Game.human_destroyed, Game.fakes_archived], true)
	copy_button.text = "결과 복사"
	result_hint.text = "엄지 위를 하면 다시 시작" if Hand.online() else ""


func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(Game.result_text())
	copy_button.text = "복사됨!"


func _on_retry_pressed() -> void:
	get_tree().reload_current_scene()
