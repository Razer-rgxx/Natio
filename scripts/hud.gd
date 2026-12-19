extends CanvasLayer
## 화면 위에 덮는 창들: 진짜 멈춤, 결과, 광고창 자막, 맞았을 때 빨간 번쩍.
## 게임 중 HUD(체력바, 광고 체력바, 음량, 광폭화 타이머)는 전부 world 안의 물리 물체라서 여기 없다.
## 시작 화면도 world 안의 물체(제목 글자, 시작 창)다. 규칙 설명은 없고, 조작은 처음 한 번 그 자리에 그림으로 뜬다.
## 조작 목록은 다른 게임들처럼 멈춤 화면에 있다.

const KEYS := [
	["A D", "이동"],
	["W  Space", "점프"],
	["Shift", "대시 (숫자·글자 걷어차기)"],
	["좌클릭", "잡기, 놓으면 던지기"],
	["더블클릭", "앱 실행 (실행형 앱)"],
	["우클릭", "글자 뜯기, 든 것 돌리기"],
	["Esc", "일시정지 창"],
	["Enter", "시작"],
]

var root: Control
var flash: ColorRect
var sub_box: PanelContainer
var sub_label: Label
var sub_time := 0.0
var pause_panel: Control
var result_panel: Control
var result_title: Label
var result_record: Label
var result_grid: GridContainer
var result_dex: Label
var t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color(1, 0.1, 0.1, 0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash)

	_build_sub()
	_build_pause()
	_build_result()

	Game.said.connect(_on_said)
	Game.state_changed.connect(_on_state)
	Game.hurt_flash.connect(func(): flash.color.a = 0.28)
	Game.paused_changed.connect(func(on): pause_panel.visible = on)
	_on_state(Game.state)


# --- 만들기 ---

func _overlay(alpha: float) -> ColorRect:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.02, 0.06, alpha)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(bg)
	return bg


func _center(parent: Control) -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


func _build_sub() -> void:
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.anchor_left = 0.0
	c.anchor_right = 1.0
	c.offset_top = 44
	c.offset_bottom = 64
	root.add_child(c)
	sub_box = Px.window(c, Px.style(Game.PINK, 1, 2, Color(0.08, 0.06, 0.12, 0.95), 4))
	sub_label = Px.label("", 10, Game.TEXT, Game.font_small)
	sub_box.add_child(sub_label)
	sub_box.visible = false


func _build_pause() -> void:
	pause_panel = _overlay(0.55)
	var w := Px.window(_center(pause_panel), Px.style(Game.LINE, 2, 3, Game.BG, 12))
	var v := Px.vbox(w, 8)
	Px.heading(v, "진짜 멈춤")
	var kv := Px.vbox(v, 4)
	for k in KEYS:
		kv.add_child(Px.key_row(k[0], k[1], 120))
	var b := Px.button("계속하기")
	b.pressed.connect(func():
		Sfx.play("click")
		Game.real_pause(false))
	v.add_child(b)
	pause_panel.visible = false


func _build_result() -> void:
	result_panel = _overlay(0.6)
	var w := Px.window(_center(result_panel), Px.style(Game.LINE, 2, 3, Game.BG, 12))
	w.custom_minimum_size = Vector2(300, 0)
	var v := Px.vbox(w, 6)
	result_title = Px.label("", 24, Game.GREEN, Game.font_bold, 2)
	v.add_child(result_title)
	result_record = Px.label("", 12, Game.TEXT, Game.font)
	v.add_child(result_record)
	var rule := ColorRect.new()
	rule.color = Color(Game.LINE, 0.35)
	rule.custom_minimum_size = Vector2(0, 1)
	v.add_child(rule)
	result_grid = GridContainer.new()
	result_grid.columns = 2
	result_grid.add_theme_constant_override("h_separation", 16)
	result_grid.add_theme_constant_override("v_separation", 2)
	result_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(result_grid)
	result_dex = Px.label("", 10, Game.ACCENT, Game.font_small)
	v.add_child(result_dex)
	var row := Px.hbox(v, 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var again := Px.button("다시 하기")
	again.pressed.connect(func():
		Sfx.play("click")
		Game.start_run())
	row.add_child(again)
	var home := Px.button("처음으로")
	home.pressed.connect(func():
		Sfx.play("click")
		Game.go_title())
	row.add_child(home)


# --- 바뀔 때 ---

func _on_state(s: int) -> void:
	result_panel.visible = s == Game.State.RESULT
	if s == Game.State.TITLE:
		sub_box.visible = false
	if s == Game.State.RESULT:
		_fill_result()


func _fill_result() -> void:
	if Game.won:
		result_title.text = "광고 닫음!"
		result_title.add_theme_color_override("font_color", Game.GREEN)
		result_record.text = "%s 만에 닫았다" % Game.time_text(Game.play_time) + ("  새 기록!" if Game.new_best else "")
	else:
		result_title.text = "GAME OVER"
		result_title.add_theme_color_override("font_color", Game.RED)
		result_record.text = "%s 버팀. 광고 체력 %d 남음" % [Game.time_text(Game.play_time), Game.boss_hp]
	for c in result_grid.get_children():
		c.queue_free()
	var s: Dictionary = Game.stats
	var rows := [
		["광고에 넣은 데미지", str(s.dealt)],
		["바닥 닿기 전에 잡은 숫자", "%d개" % s.caught],
		["광고창에 맞힌 숫자", "%d개" % s.hits],
		["체력바·창으로 막음", "%d번" % s.blocks],
		["뜯은 글자", "%d개" % s.ripped],
		["다시 붙인 체력", str(s.reattached)],
		["X 눌러서 닫음", "%d번" % s.closes],
		["부순 창", "%d개 (최고 %d연속)" % [s.crushed, s.best_combo]],
		["만든 앱", "%d개" % s.builds],
		["OVER 부수고 부활", "%d번" % Game.revives],
	]
	for r in rows:
		result_grid.add_child(Px.label(r[0], 10, Game.DIM, Game.font_small))
		result_grid.add_child(Px.label(r[1], 10, Game.TEXT, Game.font_small))
	# 앱 도감: 이번에 처음 찾은 것 + 지금까지 몇 개
	var dex := "앱 도감 %d/%d" % [Game.dex.size(), Recipes.LIST.size()]
	if not Game.found_now.is_empty():
		var names := PackedStringArray()
		for id in Game.found_now:
			names.append(Recipes.by_id(id).get("name", id))
		dex = "새로 찾은 앱: %s\n%s" % [", ".join(names), dex]
	result_dex.text = dex


func _on_said(text: String) -> void:
	if Game.state == Game.State.TITLE:
		return
	sub_label.text = text
	sub_box.visible = true
	sub_time = 2.6


func _process(delta: float) -> void:
	t += delta
	flash.color.a = move_toward(flash.color.a, 0.0, delta * 1.2)
	if sub_time > 0.0:
		sub_time -= delta
		if sub_time <= 0.0:
			sub_box.visible = false
