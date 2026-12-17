extends CanvasLayer
## 화면 UI: 보스 체력, 하트/마나/Regenerate 게이지, 알림, 시작/일시정지/결과 화면.

const HINT := "좌클릭 번개  ·  꾹 눌렀다 떼기 불덩이  ·  우클릭(F) 방어막=반사  ·  Q AI 판별  ·  R Regenerate  ·  Shift 대시  ·  Space 점프"

var root: Control
var boss_name: Label
var boss_bar: ProgressBar
var subtitle: Label
var hearts_label: Label
var mana_bar: ProgressBar
var gauge_bar: ProgressBar
var gauge_label: Label
var score_label: Label
var popup_label: Label
var charge_bar: ProgressBar
var hurt_rect: ColorRect
var hud_group: Control
var title_panel: Control
var start_label: Label
var pause_panel: Control
var result_panel: Control
var result_title: Label
var result_body: Label
var copy_button: Button

var subtitle_time := 0.0
var popup_time := 0.0
var hurt := 0.0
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

	hud_group = Control.new()
	hud_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_group)
	_build_hud()
	_build_title()
	_build_pause()
	_build_result()

	Game.popup.connect(_on_popup)
	Game.boss_said.connect(_on_boss_said)
	Game.state_changed.connect(_on_state_changed)
	Game.player_hurt.connect(_on_player_hurt)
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


func _build_hud() -> void:
	# 위: 보스 이름 + 체력 + 대사 자막
	var top := VBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.anchor_left = 0.5
	top.anchor_right = 0.5
	top.offset_left = -340
	top.offset_right = 340
	top.offset_top = 12
	hud_group.add_child(top)
	boss_name = _label("찻지피티", 24, Color(0.95, 0.9, 1.0))
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(boss_name)
	boss_bar = _bar(Color(0.9, 0.25, 0.45), Vector2(680, 18))
	boss_bar.max_value = Game.BOSS_MAX_HP
	top.add_child(boss_bar)
	subtitle = _label("", 22)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(subtitle)

	# 왼쪽 위: 점수
	score_label = _label("", 22, Color(1, 0.95, 0.7))
	score_label.position = Vector2(20, 14)
	hud_group.add_child(score_label)

	# 왼쪽 아래: 하트 / 마나 / Regenerate
	var bl := VBoxContainer.new()
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.anchor_top = 1.0
	bl.anchor_bottom = 1.0
	bl.offset_left = 20
	bl.offset_right = 360
	bl.offset_top = -170
	bl.offset_bottom = -44
	bl.alignment = BoxContainer.ALIGNMENT_END
	bl.add_theme_constant_override("separation", 6)
	hud_group.add_child(bl)
	hearts_label = _label("", 34, Color(1, 0.35, 0.45))
	bl.add_child(hearts_label)
	bl.add_child(_label("마나", 18, Color(0.7, 0.85, 1.0)))
	mana_bar = _bar(Color(0.3, 0.6, 1.0), Vector2(320, 14))
	mana_bar.max_value = Game.MAX_MANA
	bl.add_child(mana_bar)
	gauge_label = _label("Regenerate [R]", 18, Color(0.6, 1.0, 0.75))
	bl.add_child(gauge_label)
	gauge_bar = _bar(Color(0.35, 0.95, 0.6), Vector2(320, 14))
	gauge_bar.max_value = Game.GAUGE_MAX
	bl.add_child(gauge_bar)

	# 아래 가운데: 조작 안내
	var hint := _label(HINT, 16, Color(1, 1, 1, 0.75))
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -34
	hint.offset_bottom = -8
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_group.add_child(hint)

	# 가운데: 조준점 + 충전 바
	var cross := Control.new()
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.anchor_left = 0.5
	cross.anchor_right = 0.5
	cross.anchor_top = 0.5
	cross.anchor_bottom = 0.5
	hud_group.add_child(cross)
	for r in [Rect2(-1, -11, 2, 7), Rect2(-1, 4, 2, 7), Rect2(-11, -1, 7, 2), Rect2(4, -1, 7, 2), Rect2(-1, -1, 2, 2)]:
		var c := ColorRect.new()
		c.color = Color(1, 1, 1, 0.9)
		c.position = r.position
		c.size = r.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cross.add_child(c)
	charge_bar = _bar(Color(1.0, 0.55, 0.15), Vector2(80, 6))
	charge_bar.max_value = 1.0
	charge_bar.position = Vector2(-40, 18)
	charge_bar.size = Vector2(80, 6)
	cross.add_child(charge_bar)

	# 알림 (화면 위쪽 1/3)
	popup_label = _label("", 34)
	popup_label.anchor_left = 0.0
	popup_label.anchor_right = 1.0
	popup_label.anchor_top = 0.3
	popup_label.anchor_bottom = 0.3
	popup_label.offset_top = -26
	popup_label.offset_bottom = 26
	popup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_group.add_child(popup_label)


func _build_title() -> void:
	title_panel = _full_overlay(0.78)
	var col := _centered_column(title_panel)
	var title := _label("찻지피티 슬롭 파괴", 64, Color(0.85, 0.7, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := _label("거대 챗봇이 쏟아내는 AI 슬롭을 마법으로 박살내세요", 24)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	col.add_child(_label(" ", 10))
	var rules := [
		"· 노골적인 슬롭 (손가락 6개 손, 뭉개진 포스터, 장황한 말풍선, 낚시 썸네일): 보이는 대로 부수기",
		"· 위장 슬롭: 사람 글·사진처럼 생겼지만 AI 말투. 글을 읽거나 Q(AI 판별)로 확인",
		"· 사람이 만든 진짜를 부수면 하트 -1",
		"· 살려 둔 슬롭은 찻지피티가 학습 데이터로 회수해서 체력을 회복합니다",
		"· 말풍선 탄은 방어막으로 반사! 막 올린 순간에 막으면 퍼펙트 반사",
	]
	for line in rules:
		col.add_child(_label(line, 20, Color(0.92, 0.92, 0.98)))
	col.add_child(_label(" ", 10))
	var hint := _label(HINT, 18, Color(0.75, 0.85, 1.0))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)
	col.add_child(_label(" ", 10))
	start_label = _label("클릭해서 시작", 36, Color(1, 1, 0.6))
	start_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(start_label)


func _build_pause() -> void:
	pause_panel = _full_overlay(0.6)
	var col := _centered_column(pause_panel)
	var l := _label("일시정지", 56)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	var l2 := _label("클릭해서 계속  ·  Esc / P", 26, Color(1, 1, 0.6))
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l2)


func _build_result() -> void:
	result_panel = _full_overlay(0.7)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_panel.add_child(center)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.2, 0.96)
	sb.border_color = Color(0.7, 0.5, 1.0)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(16)
	sb.set_content_margin_all(28)
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	card.add_child(col)
	result_title = _label("", 44, Color(1, 0.9, 0.5))
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(result_title)
	result_body = _label("", 26)
	result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	if Game.boss != null and is_instance_valid(Game.boss):
		var hp: float = Game.boss.hp
		boss_bar.value = hp
		boss_name.text = "찻지피티   %d / %d" % [ceili(hp), int(Game.BOSS_MAX_HP)]
	hearts_label.text = "♥".repeat(maxi(0, Game.hearts)) + "♡".repeat(maxi(0, Game.MAX_HEARTS - Game.hearts))
	mana_bar.value = Game.mana
	gauge_bar.value = Game.gauge
	if Game.gauge >= Game.GAUGE_MAX:
		gauge_label.text = "Regenerate 준비 완료! [R]"
		gauge_label.modulate.a = 0.6 + 0.4 * sin(t * 8.0)
	else:
		gauge_label.text = "Regenerate [R]"
		gauge_label.modulate.a = 1.0
	score_label.text = "점수 %d   ·   슬롭 %d개 박살" % [Game.score, Game.slop_destroyed]

	var charge := 0.0
	if Game.player != null and is_instance_valid(Game.player) and Game.player.caster != null:
		if Game.player.caster.charging:
			charge = Game.player.caster.charge
	charge_bar.visible = charge > 0.0
	charge_bar.value = charge

	popup_time = maxf(0.0, popup_time - delta)
	popup_label.modulate.a = clampf(popup_time, 0.0, 1.0)
	subtitle_time = maxf(0.0, subtitle_time - delta)
	subtitle.modulate.a = clampf(subtitle_time, 0.0, 1.0)
	hurt = maxf(0.0, hurt - delta * 2.5)
	hurt_rect.color = Color(1, 0, 0, hurt * 0.35)
	start_label.modulate.a = 0.55 + 0.45 * sin(t * 4.0)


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


func _on_state_changed(state: int) -> void:
	title_panel.visible = state == Game.State.TITLE
	pause_panel.visible = state == Game.State.PAUSED
	result_panel.visible = state == Game.State.RESULT
	hud_group.visible = state == Game.State.PLAYING or state == Game.State.PAUSED
	if state == Game.State.RESULT:
		_fill_result()


func _fill_result() -> void:
	if Game.victory:
		result_title.text = "찻지피티 격파!"
	else:
		result_title.text = "슬롭에 파묻혔습니다..."
	var body := "오늘 슬롭 %d개 박살냄\n" % Game.slop_destroyed
	body += "위장 슬롭 적발 %d개  ·  반사 %d회\n" % [Game.disguised_caught, Game.reflects]
	body += "실수로 부순 사람 작품 %d개\n" % Game.human_destroyed
	body += "시간 %s  ·  점수 %d" % [Game.play_time_text(), Game.score]
	result_body.text = body
	copy_button.text = "결과 복사"


func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(Game.result_text())
	copy_button.text = "복사됨!"


func _on_retry_pressed() -> void:
	get_tree().reload_current_scene()
