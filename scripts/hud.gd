extends CanvasLayer
## 화면 UI: 보스 버전/체력, 슬롭 수위/마나/Regenerate, 연쇄, 조준점(손 커서), 손 인식 상태,
## 시작/일시정지/프롬프트 카드(업그레이드)/결과 화면.

const HINT_MOUSE := "좌클릭 번개  ·  꾹 눌렀다 떼기 불덩이  ·  E 한 무더기 잡기(떼면 던지기)  ·  사진 들고 우클릭 보관  ·  우클릭 방어막  ·  Q AI 판별  ·  R Regenerate  ·  Shift 대시"
const HINT_HAND := "검지 번개  ·  주먹 불덩이(펴면 발사)  ·  락앤롤 잡기(풀면 던지기)  ·  사진 들고 엄지 위 보관  ·  손바닥 방어막  ·  브이 AI 판별  ·  엄지 아래 Regenerate"

const CARD_BG := Color(0.13, 0.09, 0.21, 0.97)
const CARD_BORDER := Color(0.55, 0.42, 0.85)
const CARD_HI_BG := Color(0.22, 0.15, 0.33, 0.98)
const CARD_HI_BORDER := Color(1.0, 0.85, 0.4)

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
var popup_label: Label
var hint_label: Label
var hand_status: Label
var upgrades_label: Label
var cursor: Cursor
var cursor_label: Label
var charge_bar: ProgressBar
var hurt_rect: ColorRect
var hud_group: Control
var title_panel: Control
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
var result_body: Label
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

	# 손 인식 상태는 어느 화면에서나 보이게 맨 위에
	hand_status = _label("", 17, Color(0.8, 0.85, 1.0))
	hand_status.anchor_left = 1.0
	hand_status.anchor_right = 1.0
	hand_status.offset_left = -520
	hand_status.offset_right = -18
	hand_status.offset_top = 14
	hand_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(hand_status)

	Game.popup.connect(_on_popup)
	Game.boss_said.connect(_on_boss_said)
	Game.state_changed.connect(_on_state_changed)
	Game.player_hurt.connect(_on_player_hurt)
	Game.upgrade_offered.connect(_on_upgrade_offered)
	Game.combo_changed.connect(_on_combo_changed)
	_on_state_changed(Game.state)


# --- 만들기 ---

func _label(text: String, size: int, color := Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, int(size / 6.0)))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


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


func _card_box(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(22)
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
	boss_name = _centered(_label("찻지피티", 24, Color(0.95, 0.9, 1.0)))
	top.add_child(boss_name)
	boss_bar = _bar(Color(0.9, 0.25, 0.45), Vector2(680, 18))
	top.add_child(boss_bar)
	subtitle = _centered(_label("", 22))
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(subtitle)

	# 왼쪽 위: 점수
	score_label = _label("", 22, Color(1, 0.95, 0.7))
	score_label.position = Vector2(20, 14)
	hud_group.add_child(score_label)

	# 오른쪽 가운데: 연쇄
	combo_label = _label("", 44, Color(1.0, 0.7, 0.25))
	combo_label.anchor_left = 1.0
	combo_label.anchor_right = 1.0
	combo_label.anchor_top = 0.42
	combo_label.anchor_bottom = 0.42
	combo_label.offset_left = -330
	combo_label.offset_right = -30
	combo_label.offset_top = -40
	combo_label.offset_bottom = 40
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_group.add_child(combo_label)

	# 왼쪽 아래: 슬롭 수위 / 마나 / Regenerate
	var bl := VBoxContainer.new()
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.anchor_top = 1.0
	bl.anchor_bottom = 1.0
	bl.offset_left = 20
	bl.offset_right = 420
	bl.offset_top = -230
	bl.offset_bottom = -52
	bl.alignment = BoxContainer.ALIGNMENT_END
	bl.add_theme_constant_override("separation", 6)
	hud_group.add_child(bl)
	level_label = _label("", 24, Color(1.0, 0.85, 0.9))
	bl.add_child(level_label)
	level_bar = _bar(Color(0.95, 0.4, 0.7), Vector2(380, 24))
	level_bar.max_value = 1.0
	level_fill = level_bar.get_theme_stylebox("fill") as StyleBoxFlat
	bl.add_child(level_bar)
	bl.add_child(_label(" ", 4))
	bl.add_child(_label("마나", 18, Color(0.7, 0.85, 1.0)))
	mana_bar = _bar(Color(0.3, 0.6, 1.0), Vector2(320, 14))
	mana_bar.max_value = Game.MAX_MANA
	bl.add_child(mana_bar)
	gauge_label = _label("Regenerate [R]", 18, Color(0.6, 1.0, 0.75))
	bl.add_child(gauge_label)
	gauge_bar = _bar(Color(0.35, 0.95, 0.6), Vector2(320, 14))
	gauge_bar.max_value = Game.GAUGE_MAX
	bl.add_child(gauge_bar)

	# 오른쪽 아래: 적용된 프롬프트
	upgrades_label = _label("", 16, Color(0.75, 1.0, 0.85, 0.9))
	upgrades_label.anchor_left = 1.0
	upgrades_label.anchor_right = 1.0
	upgrades_label.anchor_top = 1.0
	upgrades_label.anchor_bottom = 1.0
	upgrades_label.offset_left = -420
	upgrades_label.offset_right = -18
	upgrades_label.offset_top = -230
	upgrades_label.offset_bottom = -44
	upgrades_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	upgrades_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hud_group.add_child(upgrades_label)

	# 아래 가운데: 조작 안내 (손 인식이 켜지면 손동작 안내로 바뀜)
	hint_label = _centered(_label(HINT_MOUSE, 16, Color(1, 1, 1, 0.75)))
	hint_label.anchor_left = 0.0
	hint_label.anchor_right = 1.0
	hint_label.anchor_top = 1.0
	hint_label.anchor_bottom = 1.0
	hint_label.offset_top = -34
	hint_label.offset_bottom = -8
	hud_group.add_child(hint_label)

	# 조준점 + 충전 바 + 잡기 안내
	cursor = Cursor.new()
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_group.add_child(cursor)
	charge_bar = _bar(Color(1.0, 0.55, 0.15), Vector2(80, 6))
	charge_bar.max_value = 1.0
	charge_bar.position = Vector2(-40, 40)
	charge_bar.size = Vector2(80, 6)
	cursor.add_child(charge_bar)
	cursor_label = _label("", 18, Color(0.9, 0.8, 1.0))
	cursor_label.position = Vector2(40, -13)
	cursor_label.size = Vector2(320, 26)
	cursor.add_child(cursor_label)

	# 알림 (화면 위쪽 1/3)
	popup_label = _centered(_label("", 34))
	popup_label.anchor_left = 0.0
	popup_label.anchor_right = 1.0
	popup_label.anchor_top = 0.3
	popup_label.anchor_bottom = 0.3
	popup_label.offset_top = -26
	popup_label.offset_bottom = 26
	hud_group.add_child(popup_label)


func _build_title() -> void:
	title_panel = _full_overlay(0.8)
	var col := _centered_column(title_panel)
	col.add_child(_centered(_label("찻지피티 슬롭 파괴", 64, Color(0.85, 0.7, 1.0))))
	col.add_child(_centered(_label("거대 챗봇이 쏟아내는 AI 슬롭을 마법으로 박살내세요", 24)))
	col.add_child(_label(" ", 8))
	var rules := [
		"· 찻지피티가 슬롭을 쏟아붓습니다. 경기장에 쌓이면 슬롭 수위가 오르고, 100%에서 3초면 파묻혀요",
		"· 불덩이로 더미를 터뜨리고, 염력으로 한 무더기 집어 찻지피티에게 던지세요",
		"· 더미 속 흰 빛줄기는 사진. 사람이 만든 진짜는 보관함으로 구출 (+500, 주변 정화)",
		"· 가짜(AI 사진)를 보관하거나 진짜를 부수면 수위가 확 올라요. 다리 개수, 해 개수... 잘 보세요",
		"· 찻지피티를 이기면 버전업해서 돌아옵니다. 그 사이에 프롬프트 카드를 하나 고르세요",
	]
	for line in rules:
		col.add_child(_label(line, 21, Color(0.92, 0.92, 0.98)))
	col.add_child(_label(" ", 8))
	col.add_child(_centered(_label("마우스:  " + HINT_MOUSE, 16, Color(0.75, 0.85, 1.0))))
	col.add_child(_centered(_label("손동작:  " + HINT_HAND, 16, Color(1.0, 0.85, 0.65))))
	col.add_child(_label(" ", 8))
	start_label = _centered(_label("클릭해서 시작", 36, Color(1, 1, 0.6)))
	col.add_child(start_label)


func _build_pause() -> void:
	pause_panel = _full_overlay(0.6)
	var col := _centered_column(pause_panel)
	col.add_child(_centered(_label("일시정지", 56)))
	pause_label = _centered(_label("클릭해서 계속  ·  Esc / P", 26, Color(1, 1, 0.6)))
	col.add_child(pause_label)


func _build_upgrade() -> void:
	upgrade_panel = _full_overlay(0.84)
	card_style = _card_box(CARD_BG, CARD_BORDER, 2)
	card_hi_style = _card_box(CARD_HI_BG, CARD_HI_BORDER, 4)
	var col := _centered_column(upgrade_panel)
	col.add_theme_constant_override("separation", 14)
	upgrade_title = _centered(_label("", 46, Color(1, 0.9, 0.5)))
	col.add_child(upgrade_title)
	upgrade_sub = _centered(_label("", 22, Color(0.9, 0.9, 1.0)))
	col.add_child(upgrade_sub)
	col.add_child(_label(" ", 6))
	card_row = HBoxContainer.new()
	card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	card_row.add_theme_constant_override("separation", 24)
	card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(card_row)
	col.add_child(_label(" ", 6))
	upgrade_footer = _centered(_label("", 20, Color(1, 1, 0.6)))
	col.add_child(upgrade_footer)


func _make_card(i: int, u: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(330, 230)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", card_style)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	v.add_child(_label("%d   프롬프트" % (i + 1), 17, Color(0.7, 0.65, 0.9)))
	var prompt := _label("\"%s\"" % u["prompt"], 26, Color(1, 1, 1))
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.custom_minimum_size = Vector2(286, 0)
	v.add_child(prompt)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(spacer)
	var effect := _label(str(u["effect"]), 19, Color(0.6, 1.0, 0.8))
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.custom_minimum_size = Vector2(286, 0)
	v.add_child(effect)
	var have := Game.up(u["id"])
	v.add_child(_label("적용 %d / %d" % [have, int(u["max"])], 15, Color(0.75, 0.75, 0.85)))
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
	var sb := _card_box(Color(0.12, 0.08, 0.2, 0.96), Color(0.7, 0.5, 1.0), 3)
	sb.set_corner_radius_all(16)
	sb.set_content_margin_all(28)
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	card.add_child(col)
	result_title = _centered(_label("", 44, Color(1, 0.9, 0.5)))
	col.add_child(result_title)
	result_body = _centered(_label("", 25))
	col.add_child(result_body)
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
	result_hint = _centered(_label("", 18, Color(0.8, 0.85, 1.0)))
	col.add_child(result_hint)


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(180, 52)
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 24)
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
		gauge_label.text = "Regenerate 준비 완료! [%s]" % regen_key
		gauge_label.modulate.a = 0.6 + 0.4 * sin(t * 8.0)
	else:
		gauge_label.text = "Regenerate [%s]" % regen_key
		gauge_label.modulate.a = 1.0
	score_label.text = "점수 %d   ·   박살 %d장   ·   구한 작품 %d점" % [Game.score, Game.slop_destroyed, Game.rescued]
	combo_pop = maxf(0.0, combo_pop - delta * 5.0)
	combo_label.scale = Vector2.ONE * (1.0 + 0.35 * combo_pop)
	combo_label.pivot_offset = combo_label.size * Vector2(1.0, 0.5)
	if Game.combo < 3:
		combo_label.modulate.a = maxf(0.0, combo_label.modulate.a - delta * 3.0)
	hint_label.text = HINT_HAND if hand_on else HINT_MOUSE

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
	var blink := 0.55 + 0.45 * sin(t * 4.0)
	start_label.modulate.a = blink
	upgrade_footer.modulate.a = 0.7 + 0.3 * sin(t * 4.0)
	start_label.text = "클릭 또는 엄지 위로 시작" if hand_on else "클릭해서 시작"
	pause_label.text = "클릭 또는 엄지 위로 계속  ·  Esc / P" if hand_on else "클릭해서 계속  ·  Esc / P"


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
		text = "엄지 위: 보관함  ·  풀면 던지기" if by_hand else "우클릭: 보관함  ·  E 떼면 던지기"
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
	if not Hand.listening:
		hand_status.text = "손 인식 불가 (포트 %d 사용 중)" % Hand.PORT
		hand_status.modulate = Color(1, 0.6, 0.5)
	elif not hand_on:
		hand_status.text = "손 인식 꺼짐  ·  H 키로 켜기"
		hand_status.modulate = Color(1, 1, 1, 0.55)
	elif not hand_active:
		hand_status.text = "손 인식 연결됨  ·  카메라에 손을 보여주세요"
		hand_status.modulate = Color(1, 0.9, 0.6)
	else:
		hand_status.text = "손 인식 중" + ("" if Hand.gesture == "None" else "  ·  " + Hand.gesture_name())
		hand_status.modulate = Color(0.7, 1.0, 0.8)


func _update_cards(hand_active: bool) -> void:
	if Hand.online():
		upgrade_footer.text = "클릭  ·  1 2 3 키  ·  손을 카드 쪽으로 옮기고 엄지 위"
	else:
		upgrade_footer.text = "클릭하거나 1 · 2 · 3 키"
	var pick := card_hover
	if hand_active:
		pick = Game.hand_pick_index()
	for i in cards.size():
		var hi := i == pick
		cards[i].add_theme_stylebox_override("panel", card_hi_style if hi else card_style)
		cards[i].scale = Vector2.ONE * (1.04 if hi else 1.0)
		cards[i].pivot_offset = cards[i].size * 0.5


func _refresh_upgrade_list() -> void:
	var lines: Array[String] = []
	for u in Game.UPGRADES:
		var n := Game.up(u["id"])
		if n > 0:
			lines.append(str(u["effect"]) + ("  x%d" % n if n > 1 else ""))
	upgrades_label.text = ("적용된 프롬프트\n" + "\n".join(lines)) if not lines.is_empty() else ""


# --- 신호 ---

func _on_popup(text: String, color: Color) -> void:
	popup_label.text = text
	popup_label.add_theme_color_override("font_color", color)
	popup_time = 2.0


func _on_boss_said(text: String) -> void:
	subtitle.text = "찻지피티: " + text
	subtitle_time = 4.0


func _on_player_hurt() -> void:
	hurt = 1.0


func _on_upgrade_offered(choices: Array) -> void:
	for c in cards:
		c.queue_free()
	cards.clear()
	card_hover = -1
	for i in choices.size():
		var card := _make_card(i, choices[i])
		card_row.add_child(card)
		cards.append(card)
	upgrade_title.text = "%s 격파!" % Game.version_name()
	upgrade_sub.text = "%s(으)로 업데이트되기 전에, 내 마법에 넣을 프롬프트를 하나 고르세요" % Game.version_name(Game.version + 1)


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


func _fill_result() -> void:
	if Game.victory:
		result_title.text = "찻지피티 전 버전 격파!"
	else:
		result_title.text = "슬롭에 파묻혔습니다..."
	var body := "슬롭 %d장 박살  ·  사람 작품 %d점 구출\n" % [Game.slop_destroyed, Game.rescued]
	body += "가짜 사진 적발 %d장  ·  반사 %d회  ·  장외 %d장\n" % [Game.disguised_caught, Game.reflects, Game.ring_outs]
	body += "한 방 최대 %d장  ·  최대 연쇄 %d\n" % [Game.biggest_blast, Game.best_combo]
	body += "실수: 진짜를 부숨 %d  ·  가짜를 보관 %d\n" % [Game.human_destroyed, Game.fakes_archived]
	var reached := Game.version_name(Game.LAST_VERSION) if Game.victory else Game.version_name()
	body += "%s  ·  %s  ·  점수 %d" % [reached, Game.play_time_text(), Game.score]
	result_body.text = body
	copy_button.text = "결과 복사"
	result_hint.text = "엄지 위 = 다시 하기" if Hand.online() else ""


func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(Game.result_text())
	copy_button.text = "복사됨!"


func _on_retry_pressed() -> void:
	get_tree().reload_current_scene()
