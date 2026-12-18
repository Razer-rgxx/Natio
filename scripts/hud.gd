extends CanvasLayer
## 화면 UI: 보스 버전/체력, 슬롭 수위/마나/Regenerate, 연쇄, 조준점(손 커서), 손 인식 상태,
## 시작/일시정지/프롬프트 카드(업그레이드)/결과 화면.
##
## 글꼴 규칙: 사람(플레이어) 쪽 글자는 손으로 쓴 느낌(Game.font 도현체, Game.font_hand 동해독도체),
## 찻지피티 대사만 매끈한 글꼴(Game.font_ai). 시작 화면은 종이에 직접 써서 붙인 전단지처럼 만든다.
## 조작 설명은 시작 화면에만 둔다 (게임 중 화면 아래 설명 줄은 없음).

const PAPER := Color(0.95, 0.92, 0.85)
const CARD_PAPER := Color(0.98, 0.97, 0.93)
const NOTE_YELLOW := Color(0.98, 0.84, 0.3)
const INK := Color(0.11, 0.09, 0.08)
const INK_SOFT := Color(0.38, 0.34, 0.3)
const RED := Color(0.82, 0.2, 0.16)
const GREEN_INK := Color(0.1, 0.42, 0.24)
const CREAM := Color(1.0, 0.94, 0.8)
const CARD_SIZE := Vector2i(320, 250)

## 시작 화면 규칙 (줄이지 말 것: 게임 규칙은 여기서만 설명한다)
const RULES := [
	"찻지피티가 슬롭을 쉬지 않고 쏟아붓는다. 바닥에 쌓일수록 슬롭 수위가 오르고, 100%에서 3초를 넘기면 그대로 파묻힌다.",
	"불덩이로 더미째 날려 버려라. 염력으로 한 무더기 집어서 찻지피티한테 도로 던져 줘도 된다.",
	"더미 사이로 흰 빛줄기가 솟으면 사진이다. 사람이 만든 진짜면 보관함으로 구해 내자. 500점에, 주변 슬롭까지 치워 준다.",
	"AI가 만든 가짜를 보관하거나 진짜를 부수면 수위가 확 오른다. 다리 개수, 해 개수를 잘 볼 것.",
	"쓰러뜨리면 더 센 버전으로 업데이트해서 돌아온다. 그 사이에 프롬프트 카드를 한 장 골라 마법을 키운다.",
]
## 마우스 조작: 짧은 것은 두 칸씩, 긴 것은 한 줄씩
const KEYS_SHORT := [["WASD", "걷기"], ["Shift", "대시"], ["좌클릭", "번개"], ["Q", "AI 판별 도장"], ["Esc", "일시정지"]]
const KEYS_LONG := [
	["꾹 눌렀다 떼기", "불덩이. 오래 누를수록 크게 터진다"],
	["E", "누르는 동안 한 무더기 집기, 떼면 던지기"],
	["우클릭", "누르는 동안 방어막. 사진을 들고 있으면 보관함으로"],
	["R", "Regenerate. 게이지가 차면 경기장을 싹 쓸어버린다"],
]
const GESTURES := [
	["검지", "번개"], ["주먹 쥐었다 펴기", "불덩이"], ["락앤롤", "잡기, 풀면 던지기"], ["손바닥", "방어막"],
	["브이", "AI 판별"], ["엄지 아래", "Regenerate"], ["사진 들고 엄지 위", "보관"],
]

const GESTURE_COLORS := {
	"Closed_Fist": Color(1.0, 0.6, 0.25),
	"Open_Palm": Color(0.45, 0.75, 1.0),
	"Pointing_Up": Color(0.6, 0.9, 1.0),
	"Victory": Color(1.0, 0.85, 0.3),
	"Thumb_Up": Color(0.6, 1.0, 0.7),
	"Thumb_Down": Color(0.5, 1.0, 0.65),
}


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


## 손으로 찢은 종이 한 장: 그림자, 울퉁불퉁한 가장자리, 마스킹테이프
class Paper extends Control:
	var color := Color(0.95, 0.92, 0.85)
	var tape := true
	var seed_value := 1
	var _poly := PackedVector2Array()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(_rebuild)
		_rebuild()

	func _rebuild() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var pts := PackedVector2Array()
		var w := size.x
		var h := size.y
		var step := 14.0
		# 위아래는 찢은 것처럼 더 울퉁불퉁, 양옆은 거의 곧게
		var x := 0.0
		while x < w:
			pts.append(Vector2(x, rng.randf_range(-1.0, 4.0)))
			x += step * rng.randf_range(0.6, 1.4)
		var y := 0.0
		while y < h:
			pts.append(Vector2(w + rng.randf_range(-1.5, 0.8), y))
			y += step * 2.0
		x = w
		while x > 0.0:
			pts.append(Vector2(x, h + rng.randf_range(-4.0, 1.0)))
			x -= step * rng.randf_range(0.6, 1.4)
		y = h
		while y > 0.0:
			pts.append(Vector2(rng.randf_range(-0.8, 1.5), y))
			y -= step * 2.0
		_poly = pts
		queue_redraw()

	func _draw() -> void:
		if _poly.size() < 3:
			return
		var shadow := PackedVector2Array()
		for p in _poly:
			shadow.append(p + Vector2(8, 11))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
		draw_colored_polygon(_poly, color)
		if tape:
			_tape(Vector2(26, 4), -0.5)
			_tape(Vector2(size.x - 26, 2), 0.42)

	func _tape(at: Vector2, ang: float) -> void:
		var tw := 104.0
		var th := 30.0
		draw_set_transform(at, ang, Vector2.ONE)
		var pts := PackedVector2Array([
			Vector2(-tw * 0.5, -th * 0.5), Vector2(tw * 0.5, -th * 0.5 + 2.0), Vector2(tw * 0.5 - 4.0, -3.0),
			Vector2(tw * 0.5 + 1.0, th * 0.5), Vector2(-tw * 0.5 + 1.0, th * 0.5 - 1.0), Vector2(-tw * 0.5 + 5.0, 3.0),
		])
		draw_colored_polygon(pts, Color(0.95, 0.89, 0.68, 0.78))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 매직으로 두 번 그은 밑줄
class Scribble extends Control:
	var color := Color(0.82, 0.2, 0.16)

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var n := 28
		var a := PackedVector2Array()
		for i in n + 1:
			a.append(Vector2(size.x * i / n, size.y * 0.35 + sin(i * 0.7) * 1.5 + rng.randf_range(-1.2, 1.2) - i * 0.12))
		draw_polyline(a, color, 7.0, true)
		var b := PackedVector2Array()
		for i in range(n, 6, -1):
			b.append(Vector2(size.x * i / n - 10.0, size.y * 0.85 + rng.randf_range(-1.2, 1.2) - i * 0.05))
		draw_polyline(b, color, 4.5, true)


## 빨간 고무 도장 테두리
class StampBox extends Control:
	var color := Color(0.82, 0.2, 0.16, 0.88)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, color, false, 5.0)
		draw_rect(r.grow(-8.0), color, false, 2.0)


var root: Control
var boss_name: Label
var boss_bar: ProgressBar
var subtitle: Label
var level_label: Label
var level_bar: ProgressBar
var level_fill: StyleBoxFlat
var combo_label: Label
var bury_rect: ColorRect
var mana_bar: ProgressBar
var gauge_bar: ProgressBar
var gauge_label: Label
var score_label: Label
var stat_label: Label
var popup_label: Label
var hand_status: Label
var upgrades_label: Label
var cursor: Cursor
var cursor_label: Label
var charge_bar: ProgressBar
var hurt_rect: ColorRect
var hud_group: Control
var title_panel: Control
var start_note: Paper
var title_hand_note: Label
var start_label: Label
var pause_panel: Control
var pause_label: Label
var upgrade_panel: Control
var upgrade_title: Label
var upgrade_sub: Label
var upgrade_footer: Label
var card_row: HBoxContainer
var cards: Array[PanelContainer] = []
var card_hover := -1
var card_style: StyleBoxFlat
var card_hi_style: StyleBoxFlat
var result_panel: Control
var result_title: Label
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
	hand_status = _label("", 18, Color(0.8, 0.85, 1.0))
	hand_status.anchor_left = 1.0
	hand_status.anchor_right = 1.0
	hand_status.offset_left = -520
	hand_status.offset_right = -18
	hand_status.offset_top = 10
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

## 게임 화면 위에 띄우는 글자 (검은 테두리)
func _label(text: String, size: int, color := Color(1, 1, 1), font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font != null else Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, int(size / 6.0)))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 종이 위에 쓰는 글자 (테두리 없음)
func _ink(text: String, size: int, color := INK, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font != null else Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 키보드 키 / 손동작 이름표. 키는 까만 키캡, 손동작은 빨간 테두리.
func _key(text: String, gesture := false) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 1
	sb.content_margin_bottom = 3
	if gesture:
		sb.bg_color = Color(0, 0, 0, 0)
		sb.border_color = RED
		sb.set_border_width_all(2)
	else:
		sb.bg_color = INK
		sb.border_color = Color(0.0, 0.0, 0.0)
		sb.border_width_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(_ink(text, 18, RED if gesture else CARD_PAPER))
	return p


## 키 + 설명 한 줄
func _key_row(key: String, desc: String, desc_width: float, gesture := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.add_child(_key(key, gesture))
	var d := _ink(Game.keep_words(desc), 20, INK)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(desc_width, 0)
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(d)
	return row


func _paper(color: Color, seed_value: int, tape := true) -> Paper:
	var p := Paper.new()
	p.color = color
	p.seed_value = seed_value
	p.tape = tape
	return p


func _bar(fill: Color, min_size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = min_size
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.set_corner_radius_all(5)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func _full_overlay(alpha: float) -> ColorRect:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.02, 0.08, alpha)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	return bg


func _centered_column(parent: Control) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	center.add_child(col)
	return col


func _centered(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## 종이 카드 모양 (프롬프트 카드, 결과 카드)
func _paper_box(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(22)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 2
	sb.shadow_offset = Vector2(8, 11)
	return sb


func _build_hud() -> void:
	# 위: 보스 버전 이름 + 체력 + 대사 자막
	var top := VBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.anchor_left = 0.5
	top.anchor_right = 0.5
	top.offset_left = -340
	top.offset_right = 340
	top.offset_top = 12
	hud_group.add_child(top)
	boss_name = _centered(_label("찻지피티", 26, Color(0.95, 0.9, 1.0)))
	top.add_child(boss_name)
	boss_bar = _bar(Color(0.9, 0.25, 0.45), Vector2(680, 18))
	top.add_child(boss_bar)
	# 찻지피티 대사는 찻지피티 창과 같은 매끈한 글꼴로
	subtitle = _centered(_label("", 22, Color(1, 1, 1), Game.font_ai))
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(subtitle)

	# 왼쪽 위: 점수 + 박살/구출
	var tl := VBoxContainer.new()
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.position = Vector2(20, 8)
	tl.add_theme_constant_override("separation", -4)
	hud_group.add_child(tl)
	score_label = _label("", 36, CREAM)
	tl.add_child(score_label)
	stat_label = _label("", 20, Color(1, 1, 1, 0.85))
	tl.add_child(stat_label)

	# 오른쪽 가운데: 연쇄
	combo_label = _label("", 64, Color(1.0, 0.7, 0.25), Game.font_hand)
	combo_label.anchor_left = 1.0
	combo_label.anchor_right = 1.0
	combo_label.anchor_top = 0.42
	combo_label.anchor_bottom = 0.42
	combo_label.offset_left = -330
	combo_label.offset_right = -30
	combo_label.offset_top = -60
	combo_label.offset_bottom = 60
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_label.add_theme_constant_override("line_spacing", -14)
	hud_group.add_child(combo_label)

	# 왼쪽 아래: 슬롭 수위 / 마나 / Regenerate
	var bl := VBoxContainer.new()
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.anchor_top = 1.0
	bl.anchor_bottom = 1.0
	bl.offset_left = 20
	bl.offset_right = 420
	bl.offset_top = -230
	bl.offset_bottom = -20
	bl.alignment = BoxContainer.ALIGNMENT_END
	bl.add_theme_constant_override("separation", 6)
	hud_group.add_child(bl)
	level_label = _label("", 26, Color(1.0, 0.85, 0.9))
	bl.add_child(level_label)
	level_bar = _bar(Color(0.95, 0.4, 0.7), Vector2(380, 24))
	level_bar.max_value = 1.0
	level_fill = level_bar.get_theme_stylebox("fill") as StyleBoxFlat
	bl.add_child(level_bar)
	bl.add_child(_label(" ", 4))
	bl.add_child(_label("마나", 19, Color(0.7, 0.85, 1.0)))
	mana_bar = _bar(Color(0.3, 0.6, 1.0), Vector2(320, 14))
	mana_bar.max_value = Game.MAX_MANA
	bl.add_child(mana_bar)
	gauge_label = _label("Regenerate (R)", 19, Color(0.6, 1.0, 0.75))
	bl.add_child(gauge_label)
	gauge_bar = _bar(Color(0.35, 0.95, 0.6), Vector2(320, 14))
	gauge_bar.max_value = Game.GAUGE_MAX
	bl.add_child(gauge_bar)

	# 오른쪽 아래: 적용된 프롬프트
	upgrades_label = _label("", 18, Color(0.75, 1.0, 0.85, 0.9))
	upgrades_label.anchor_left = 1.0
	upgrades_label.anchor_right = 1.0
	upgrades_label.anchor_top = 1.0
	upgrades_label.anchor_bottom = 1.0
	upgrades_label.offset_left = -420
	upgrades_label.offset_right = -18
	upgrades_label.offset_top = -230
	upgrades_label.offset_bottom = -18
	upgrades_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	upgrades_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hud_group.add_child(upgrades_label)

	# 조준점 + 충전 바 + 잡기 안내
	cursor = Cursor.new()
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_group.add_child(cursor)
	charge_bar = _bar(Color(1.0, 0.55, 0.15), Vector2(80, 6))
	charge_bar.max_value = 1.0
	charge_bar.position = Vector2(-40, 40)
	charge_bar.size = Vector2(80, 6)
	cursor.add_child(charge_bar)
	cursor_label = _label("", 19, Color(0.9, 0.8, 1.0))
	cursor_label.position = Vector2(40, -14)
	cursor_label.size = Vector2(320, 28)
	cursor.add_child(cursor_label)

	# 알림 (화면 위쪽 1/3). 붓펜 글씨로 크게
	popup_label = _centered(_label("", 50, Color(1, 1, 1), Game.font_hand))
	popup_label.anchor_left = 0.0
	popup_label.anchor_right = 1.0
	popup_label.anchor_top = 0.3
	popup_label.anchor_bottom = 0.3
	popup_label.offset_top = -36
	popup_label.offset_bottom = 36
	hud_group.add_child(popup_label)


## 시작 화면: 경기장 위에 붙인 전단지(제목 + 규칙)와 조작법 카드, 노란 메모지(시작)
func _build_title() -> void:
	title_panel = _full_overlay(0.45)

	# 왼쪽 전단지
	var flyer := _paper(PAPER, 3)
	flyer.anchor_top = 0.5
	flyer.anchor_bottom = 0.5
	flyer.offset_left = 34
	flyer.offset_right = 34 + 610
	flyer.offset_top = -334
	flyer.offset_bottom = 334
	flyer.pivot_offset = Vector2(305, 334)
	flyer.rotation = deg_to_rad(-1.4)
	title_panel.add_child(flyer)

	var t1 := _ink("찻지피티", 92, INK, Game.font_hand)
	t1.position = Vector2(40, 6)
	flyer.add_child(t1)
	var t2 := _ink("슬롭 파괴", 150, RED, Game.font_hand)
	t2.position = Vector2(30, 62)
	flyer.add_child(t2)
	var line := Scribble.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.position = Vector2(40, 214)
	line.size = Vector2(380, 20)
	flyer.add_child(line)

	# "무엇이든 물어보세요"에 대한 대답 도장
	var stamp := StampBox.new()
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.position = Vector2(400, 58)
	stamp.size = Vector2(176, 74)
	stamp.pivot_offset = stamp.size * 0.5
	stamp.rotation = deg_to_rad(11)
	flyer.add_child(stamp)
	var stamp_text := _ink("안 물어봤음", 46, Color(0.82, 0.2, 0.16, 0.9), Game.font_hand)
	stamp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stamp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stamp.add_child(stamp_text)

	var rules := VBoxContainer.new()
	rules.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rules.position = Vector2(36, 248)
	rules.size = Vector2(540, 0)
	rules.add_theme_constant_override("separation", 13)
	flyer.add_child(rules)
	for i in RULES.size():
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 12)
		var num := _ink(str(i + 1), 40, RED, Game.font_hand)
		num.custom_minimum_size = Vector2(22, 0)
		num.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		row.add_child(num)
		var text := _ink(Game.keep_words(RULES[i]), 22, INK)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(500, 0)
		text.add_theme_constant_override("line_spacing", 1)
		row.add_child(text)
		rules.add_child(row)

	# 오른쪽 조작법 카드
	var card := _paper(CARD_PAPER, 9)
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -34 - 530
	card.offset_right = -34
	card.offset_top = -330
	card.offset_bottom = 74 if Hand.web else 262
	card.pivot_offset = Vector2(265, 300)
	card.rotation = deg_to_rad(1.3)
	title_panel.add_child(card)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.position = Vector2(30, 14)
	col.size = Vector2(470, 0)
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)
	col.add_child(_ink("조작법", 56, INK, Game.font_hand))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 8)
	for k in KEYS_SHORT:
		grid.add_child(_key_row(k[0], k[1], 120))
	col.add_child(grid)
	for k in KEYS_LONG:
		col.add_child(_key_row(k[0], k[1], 300))

	if Hand.web:
		var note := _ink("웹캠 손동작은 PC판(Godot)에서만 된다", 18, INK_SOFT)
		col.add_child(note)
	else:
		var head := HBoxContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_theme_constant_override("separation", 14)
		head.add_child(_ink("손동작", 44, INK, Game.font_hand))
		title_hand_note = _ink("H를 누르면 웹캠이 켜진다", 18, INK_SOFT)
		title_hand_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(title_hand_note)
		col.add_child(head)
		var g2 := GridContainer.new()
		g2.columns = 2
		g2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g2.add_theme_constant_override("h_separation", 18)
		g2.add_theme_constant_override("v_separation", 6)
		for g in GESTURES:
			g2.add_child(_key_row(g[0], g[1], 70, true))
		col.add_child(g2)

	# 노란 메모지: 시작
	start_note = _paper(NOTE_YELLOW, 5, false)
	start_note.anchor_left = 1.0
	start_note.anchor_right = 1.0
	start_note.anchor_top = 1.0
	start_note.anchor_bottom = 1.0
	start_note.offset_left = -330
	start_note.offset_right = -70
	start_note.offset_top = -104
	start_note.offset_bottom = -26
	start_note.pivot_offset = Vector2(130, 39)
	start_note.rotation = deg_to_rad(-3.0)
	title_panel.add_child(start_note)
	start_label = _ink("클릭해서 시작", 56, INK, Game.font_hand)
	start_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	start_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	start_note.add_child(start_label)


func _build_pause() -> void:
	pause_panel = _full_overlay(0.6)
	var col := _centered_column(pause_panel)
	col.add_child(_centered(_label("잠깐 멈춤", 96, CREAM, Game.font_hand)))
	pause_label = _centered(_label("클릭하면 계속 (Esc나 P도 됨)", 26, Color(1, 1, 0.7)))
	col.add_child(pause_label)


func _build_upgrade() -> void:
	upgrade_panel = _full_overlay(0.8)
	card_style = _paper_box(PAPER, Color(0, 0, 0, 0), 0)
	card_hi_style = _paper_box(CARD_PAPER, RED, 4)
	var col := _centered_column(upgrade_panel)
	col.add_theme_constant_override("separation", 12)
	upgrade_title = _centered(_label("", 84, CREAM, Game.font_hand))
	col.add_child(upgrade_title)
	upgrade_sub = _centered(_label("", 24, Color(0.92, 0.9, 1.0)))
	col.add_child(upgrade_sub)
	col.add_child(_label(" ", 8))
	card_row = HBoxContainer.new()
	card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	card_row.add_theme_constant_override("separation", 30)
	card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(card_row)
	col.add_child(_label(" ", 8))
	upgrade_footer = _centered(_label("", 22, Color(1, 1, 0.7)))
	col.add_child(upgrade_footer)


## 카드 한 장. 컨테이너는 자식의 회전을 풀어 버려서, 빈 Control(받침)에 올려 살짝 기울인다.
func _make_card(i: int, u: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(CARD_SIZE)
	card.size = Vector2(CARD_SIZE)
	card.pivot_offset = Vector2(CARD_SIZE) * 0.5
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", card_style)
	card.rotation = deg_to_rad([-2.0, 1.2, 2.4][i % 3])
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	v.add_child(_ink(str(i + 1), 46, RED, Game.font_hand))
	var prompt := _ink(Game.keep_words("\"%s\"" % u["prompt"]), 27, INK)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.custom_minimum_size = Vector2(276, 0)
	v.add_child(prompt)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(spacer)
	var effect := _ink(Game.keep_words(str(u["effect"])), 21, GREEN_INK)
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.custom_minimum_size = Vector2(276, 0)
	v.add_child(effect)
	var have := Game.up(u["id"])
	v.add_child(_ink("지금 %d / 최대 %d" % [have, int(u["max"])], 16, INK_SOFT))
	card.gui_input.connect(_on_card_input.bind(i))
	card.mouse_entered.connect(func(): card_hover = i)
	card.mouse_exited.connect(func():
		if card_hover == i:
			card_hover = -1)
	return card


func _build_result() -> void:
	result_panel = _full_overlay(0.7)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_panel.add_child(center)
	var card := PanelContainer.new()
	var sb := _paper_box(PAPER, Color(0, 0, 0, 0), 0)
	sb.content_margin_left = 44
	sb.content_margin_right = 44
	sb.content_margin_top = 22
	sb.content_margin_bottom = 30
	card.add_theme_stylebox_override("panel", sb)
	card.rotation = deg_to_rad(-0.8)
	center.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	card.add_child(col)
	result_title = _centered(_ink("", 84, RED, Game.font_hand))
	col.add_child(result_title)
	result_grid = GridContainer.new()
	result_grid.columns = 2
	result_grid.add_theme_constant_override("h_separation", 40)
	result_grid.add_theme_constant_override("v_separation", 4)
	col.add_child(result_grid)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	col.add_child(buttons)
	copy_button = _button("결과 복사")
	copy_button.pressed.connect(_on_copy_pressed)
	buttons.add_child(copy_button)
	var retry := _button("다시 하기")
	retry.pressed.connect(_on_retry_pressed)
	buttons.add_child(retry)
	result_hint = _centered(_ink("", 19, INK_SOFT))
	col.add_child(result_hint)


## 종이 위 까만 버튼 (마우스를 올리면 빨강)
func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(190, 56)
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 26)
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = RED if st == "hover" or st == "pressed" else INK
		sb.set_corner_radius_all(6)
		if st == "focus":
			sb.bg_color = Color(0, 0, 0, 0)
			sb.border_color = RED
			sb.set_border_width_all(3)
		b.add_theme_stylebox_override(st, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, CARD_PAPER)
	return b


# --- 매 프레임 ---

func _process(delta: float) -> void:
	t += delta
	var hand_on: bool = Hand.online()
	var hand_active: bool = Hand.is_active()

	var boss = Game.boss
	if boss != null and is_instance_valid(boss):
		boss_bar.max_value = boss.max_hp
		boss_bar.value = boss.hp
		boss_name.text = "%s   %d / %d" % [Game.version_name(), ceili(boss.hp), int(boss.max_hp)]
	_update_level(delta)
	mana_bar.value = Game.mana
	gauge_bar.value = Game.gauge
	var regen_key := "엄지 아래" if hand_on else "R"
	if Game.gauge >= Game.GAUGE_MAX:
		gauge_label.text = "Regenerate 준비 완료! (%s)" % regen_key
		gauge_label.modulate.a = 0.6 + 0.4 * sin(t * 8.0)
	else:
		gauge_label.text = "Regenerate (%s)" % regen_key
		gauge_label.modulate.a = 1.0
	score_label.text = "%d점" % Game.score
	stat_label.text = "박살 %d장     구한 작품 %d점" % [Game.slop_destroyed, Game.rescued]
	combo_pop = maxf(0.0, combo_pop - delta * 5.0)
	combo_label.scale = Vector2.ONE * (1.0 + 0.35 * combo_pop)
	combo_label.pivot_offset = combo_label.size * Vector2(1.0, 0.5)
	if Game.combo < 3:
		combo_label.modulate.a = maxf(0.0, combo_label.modulate.a - delta * 3.0)

	_update_cursor(hand_active)
	_update_hand_status(hand_on, hand_active)
	if Game.state == Game.State.UPGRADE:
		_update_cards(hand_active)

	popup_time = maxf(0.0, popup_time - delta)
	popup_label.modulate.a = clampf(popup_time, 0.0, 1.0)
	subtitle_time = maxf(0.0, subtitle_time - delta)
	subtitle.modulate.a = clampf(subtitle_time, 0.0, 1.0)
	hurt = maxf(0.0, hurt - delta * 2.5)
	hurt_rect.color = Color(1, 0, 0, hurt * 0.35)
	start_note.scale = Vector2.ONE * (1.0 + 0.035 * sin(t * 4.0))
	upgrade_footer.modulate.a = 0.7 + 0.3 * sin(t * 4.0)
	start_label.text = "클릭이나 엄지 위로 시작" if hand_on else "클릭해서 시작"
	start_label.add_theme_font_size_override("font_size", 40 if hand_on else 56)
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
	var col := Color(0.55, 0.85, 0.6).lerp(Color(1.0, 0.75, 0.3), clampf(lv / 0.6, 0.0, 1.0))
	if lv > 0.6:
		col = Color(1.0, 0.75, 0.3).lerp(Color(1.0, 0.2, 0.2), clampf((lv - 0.6) / 0.4, 0.0, 1.0))
	if lv >= 1.0:
		col = col.lerp(Color(1, 1, 1), 0.5 + 0.5 * sin(t * 18.0))
	level_fill.bg_color = col
	if Game.bury_time > 0.0 and lv >= 1.0:
		level_label.text = "파묻히는 중!  %.1f초" % maxf(0.0, Game.BURY_TIME - Game.bury_time)
		level_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
	else:
		level_label.text = "슬롭 수위 %d%%" % roundi(lv * 100.0)
		level_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.9) if lv < 0.85 else Color(1.0, 0.45, 0.4))
	var murk := clampf((lv - 0.7) / 0.3, 0.0, 1.0) * 0.28
	if Game.bury_time > 0.0:
		murk += Game.bury_time / Game.BURY_TIME * 0.35
	bury_rect.color.a = murk if Game.state == Game.State.PLAYING else 0.0


func _on_combo_changed(combo: int) -> void:
	if combo >= 3:
		combo_label.text = "%d 연쇄\nx%.1f" % [combo, Game.combo_mult()]
		combo_label.modulate.a = 1.0
		combo_pop = 1.0


func _update_hand_status(hand_on: bool, hand_active: bool) -> void:
	if Hand.web:
		return
	hand_status.visible = Game.state != Game.State.TITLE
	if title_hand_note != null:
		if not Hand.listening:
			title_hand_note.text = "포트 %d이 사용 중이라 손 인식을 못 켬" % Hand.PORT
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
		cards[i].scale = Vector2.ONE * (1.06 if hi else 1.0)
		cards[i].pivot_offset = cards[i].size * 0.5
		cards[i].z_index = 1 if hi else 0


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
	for c in cards:
		c.queue_free()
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
	upgrade_title.text = "%s 격파!" % Game.version_name()
	upgrade_sub.text = "%s(으)로 업데이트되기 전에, 마법에 넣을 프롬프트를 한 장 고르자" % Game.version_name(Game.version + 1)


func _on_card_input(event: InputEvent, i: int) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		Game.choose_upgrade(i)
		get_viewport().set_input_as_handled()


func _on_state_changed(state: int) -> void:
	title_panel.visible = state == Game.State.TITLE
	pause_panel.visible = state == Game.State.PAUSED
	upgrade_panel.visible = state == Game.State.UPGRADE
	result_panel.visible = state == Game.State.RESULT
	hud_group.visible = state == Game.State.PLAYING or state == Game.State.PAUSED
	_refresh_upgrade_list()
	if state == Game.State.RESULT:
		_fill_result()


func _result_row(name: String, value: String, warn := false) -> void:
	result_grid.add_child(_ink(name, 24, INK_SOFT))
	var v := _ink(value, 26, RED if warn else INK)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	result_grid.add_child(v)


func _fill_result() -> void:
	result_title.text = "찻지피티 전 버전 격파!" if Game.victory else "슬롭에 파묻혔다"
	for c in result_grid.get_children():
		c.queue_free()
	var reached := Game.version_name(Game.LAST_VERSION) if Game.victory else Game.version_name()
	_result_row("점수", "%d점" % Game.score)
	_result_row("어디까지", "%s, %s" % [reached, Game.play_time_text()])
	_result_row("박살 낸 슬롭", "%d장" % Game.slop_destroyed)
	_result_row("구한 사람 작품", "%d점" % Game.rescued)
	_result_row("들킨 가짜 사진", "%d장" % Game.disguised_caught)
	_result_row("한 방에 최대", "%d장" % Game.biggest_blast)
	_result_row("최대 연쇄", "%d" % Game.best_combo)
	_result_row("반사 / 장외", "%d회 / %d장" % [Game.reflects, Game.ring_outs])
	if Game.human_destroyed > 0 or Game.fakes_archived > 0:
		_result_row("실수", "진짜 부숨 %d, 가짜 보관 %d" % [Game.human_destroyed, Game.fakes_archived], true)
	copy_button.text = "결과 복사"
	result_hint.text = "엄지 위를 하면 다시 시작" if Hand.online() else ""


func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(Game.result_text())
	copy_button.text = "복사됨!"


func _on_retry_pressed() -> void:
	get_tree().reload_current_scene()
