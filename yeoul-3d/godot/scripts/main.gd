extends Node3D
## 여울초 졸업 스윙: 게임 진행 (배지 · 졸업장 · 기록) + 화면(HUD · 메뉴) + 설정

const START_POS := Vector3(30, 0.5, 22)
const START_YAW := 0.6
const BADGES := [
	{"n": 1, "p": Vector3(-3.2, 2.9, 35.4), "where": "운동장 골대"},
	{"n": 2, "p": Vector3(12.2, 6.3, -7.3), "where": "현관 지붕 위"},
	{"n": 3, "p": Vector3(5.3, 15.3, -8.2), "where": "본관 시계 앞"},
	{"n": 4, "p": Vector3(40.0, 23.4, -20.5), "where": "흰 건물 옥상"},
	{"n": 5, "p": Vector3(-12.8, 23.6, 10.6), "where": "주황 타워 꼭대기"},
	{"n": 6, "p": Vector3(-17.0, 22.5, 25.0), "where": "노란 원통 위"},
]
const DIPLOMA := {"p": Vector3(2.0, 26.0, -11.8), "where": "노란 계단탑 꼭대기"}
const NAVY := Color("#1b3f86")
const YELLOW := Color("#f2c418")
const CREAM := Color("#fff6e8")
const INK := Color("#17233d")
const BRICK := Color("#b2502b")

enum S { TITLE, PLAY, PAUSE, END }
var state := S.TITLE
var world: SchoolWorld
var player: Player
var title_cam: Camera3D
var items: Array = []
var got := [false, false, false, false, false, false]
var free_mode := false
var t := 0.0
var best := 0.0
var cfg := ConfigFile.new()
var quality := -1
var fps_acc := 0.0
var fps_n := 0
var title_time := 0.0
var font: FontFile
var sfx := {}

# 화면 요소
var ui: CanvasLayer
var post: ColorRect
var hud: Control
var lbl_time: Label
var slots: Array = []
var guide_panel: PanelContainer
var guide_arrow: Control
var guide_txt: Label
var guide_sub: Label
var toast: PanelContainer
var toast_lbl: Label
var toast_t := 0.0
var cross: Control
var keys_panel: PanelContainer
var menu_title: Control
var menu_pause: Control
var menu_end: Control
var rec_now: Label
var rec_best: Label
var btn_start: Button
var opt_quality: OptionButton
var sl_sens: HSlider
var confetti: CPUParticles2D


func _ready() -> void:
	_input_map()
	_load_cfg()
	font = load("res://assets/fonts/NanumGothicEB.ttf")
	world = SchoolWorld.new()
	add_child(world)
	player = Player.new()
	add_child(player)
	player.respawn(START_POS, START_YAW)
	player.sens = cfg.get_value("ctl", "sens", 0.0025)
	player.invert_y = cfg.get_value("ctl", "invert", false)
	player.hard_landing.connect(func(_s): pass)
	title_cam = Camera3D.new()
	title_cam.fov = 50
	add_child(title_cam)
	title_cam.current = true
	_spawn_items()
	for n in ["coin", "allbadges", "fanfare", "click"]:
		var a := AudioStreamPlayer.new()
		a.stream = load("res://assets/sfx/%s.wav" % n)
		add_child(a)
		sfx[n] = a
	_build_ui()
	world.apply_quality(quality if quality >= 0 else (0 if world.is_web else 2))
	opt_quality.select(world.quality)
	_show_menu(menu_title)
	if OS.get_cmdline_user_args().size() > 0:
		var at = load("res://scripts/autotest.gd").new()
		at.main = self
		add_child(at)


# ------------------------------------------------------------------ 입력 · 설정
func _key(action: String, keys: Array, mouse := -1, pad := -1, axis := -1) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.25)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	if mouse >= 0:
		var m := InputEventMouseButton.new()
		m.button_index = mouse
		InputMap.action_add_event(action, m)
	if pad >= 0:
		var j := InputEventJoypadButton.new()
		j.button_index = pad
		InputMap.action_add_event(action, j)
	if axis >= 0:
		var ja := InputEventJoypadMotion.new()
		ja.axis = axis
		ja.axis_value = 1.0
		InputMap.action_add_event(action, ja)


func _stick(action: String, axis: int, value: float, keys: Array) -> void:
	_key(action, keys)
	var j := InputEventJoypadMotion.new()
	j.axis = axis
	j.axis_value = value
	InputMap.action_add_event(action, j)


func _input_map() -> void:
	_stick("move_forward", JOY_AXIS_LEFT_Y, -1.0, [KEY_W, KEY_UP])
	_stick("move_back", JOY_AXIS_LEFT_Y, 1.0, [KEY_S, KEY_DOWN])
	_stick("move_left", JOY_AXIS_LEFT_X, -1.0, [KEY_A, KEY_LEFT])
	_stick("move_right", JOY_AXIS_LEFT_X, 1.0, [KEY_D, KEY_RIGHT])
	_key("jump", [KEY_SPACE], -1, JOY_BUTTON_A)
	_key("swing", [KEY_K], MOUSE_BUTTON_LEFT, JOY_BUTTON_RIGHT_SHOULDER, JOY_AXIS_TRIGGER_RIGHT)
	_key("zip", [KEY_E, KEY_Q], MOUSE_BUTTON_RIGHT, JOY_BUTTON_LEFT_SHOULDER, JOY_AXIS_TRIGGER_LEFT)
	_key("sprint", [KEY_SHIFT], -1, JOY_BUTTON_LEFT_STICK)
	_key("dive", [KEY_C, KEY_CTRL], -1, JOY_BUTTON_B)
	_key("reset", [KEY_R], -1, JOY_BUTTON_BACK)
	_key("pause", [KEY_ESCAPE, KEY_P], -1, JOY_BUTTON_START)
	_key("help", [KEY_H, KEY_F1])


func _load_cfg() -> void:
	cfg.load("user://yeoul_swing.cfg")
	best = cfg.get_value("rec", "best", 0.0)
	quality = cfg.get_value("gfx", "quality", -1)


func _save_cfg() -> void:
	cfg.set_value("rec", "best", best)
	cfg.set_value("gfx", "quality", world.quality)
	cfg.set_value("ctl", "sens", player.sens)
	cfg.set_value("ctl", "invert", player.invert_y)
	cfg.save("user://yeoul_swing.cfg")


# ------------------------------------------------------------------ 배지 · 졸업장
func _gold() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.77, 0.22)
	m.metallic = 1.0
	m.roughness = 0.22
	m.emission_enabled = true
	m.emission = Color(0.55, 0.36, 0.05)
	m.emission_energy_multiplier = 0.7
	return m


func _beam(col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.35
	cm.bottom_radius = 0.35
	cm.height = 70
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col : source_color;
uniform float gain = 0.55;
varying float vy;
void vertex(){ vy = clamp(0.5 - VERTEX.y / 70.0, 0.0, 1.0); }
void fragment(){
	float d = length(VERTEX);
	float edge = pow(abs(dot(NORMAL, VIEW)), 2.5);
	ALBEDO = col * pow(vy, 3.0) * gain * edge * smoothstep(5.0, 26.0, d);
}"""
	sm.shader = sh
	sm.set_shader_parameter("col", col)
	sm.set_shader_parameter("gain", 0.3 if OS.has_feature("web") else 0.55)
	mi.material_override = sm
	mi.position.y = 36
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _label3d(text: String, size: int, y: float, z: float, back: bool) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = NAVY
	l.outline_size = 0
	l.double_sided = false
	l.position = Vector3(0, y, z)
	if back:
		l.rotation.y = PI
	return l


func _spawn_items() -> void:
	for b in BADGES:
		var root := Node3D.new()
		root.position = b.p
		var spin := Node3D.new()
		root.add_child(spin)
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.85
		cm.bottom_radius = 0.85
		cm.height = 0.14
		cm.radial_segments = 48
		disc.mesh = cm
		disc.rotation.x = PI / 2
		disc.material_override = _gold()
		spin.add_child(disc)
		var rim := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.78
		tm.outer_radius = 0.92
		rim.mesh = tm
		rim.rotation.x = PI / 2
		rim.material_override = _gold()
		spin.add_child(rim)
		for bk in [false, true]:
			var zz := -0.075 if bk else 0.075
			spin.add_child(_label3d(str(b.n), 150, 0.12, zz, bk))
			spin.add_child(_label3d("학년", 44, -0.42, zz, bk))
		for s in [-1, 1]:
			var rb := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.28, 0.95, 0.03)
			rb.mesh = bm
			var rm := StandardMaterial3D.new()
			rm.albedo_color = NAVY if s < 0 else Color("#d63426")
			rb.material_override = rm
			rb.position = Vector3(0.2 * s, 1.18, -0.02)
			rb.rotation.z = -0.32 * s
			spin.add_child(rb)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.8, 0.35)
		light.light_energy = 1.6
		light.omni_range = 5.0
		root.add_child(light)
		root.add_child(_beam(Color(1.0, 0.75, 0.15)))
		add_child(root)
		items.append({"n": b.n, "where": b.where, "root": root, "spin": spin, "dip": false, "pop": 0.0})
	var d := Node3D.new()
	d.position = DIPLOMA.p
	var sp := Node3D.new()
	d.add_child(sp)
	var paper := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 0.36
	pc.bottom_radius = 0.36
	pc.height = 2.0
	paper.mesh = pc
	paper.rotation.z = PI / 2
	var pm := StandardMaterial3D.new()
	pm.albedo_color = CREAM
	pm.emission_enabled = true
	pm.emission = Color(0.25, 0.22, 0.15)
	paper.material_override = pm
	sp.add_child(paper)
	var rib := MeshInstance3D.new()
	var rt := TorusMesh.new()
	rt.inner_radius = 0.36
	rt.outer_radius = 0.46
	rib.mesh = rt
	rib.rotation.z = PI / 2
	var rm2 := StandardMaterial3D.new()
	rm2.albedo_color = Color("#d63426")
	rib.material_override = rm2
	sp.add_child(rib)
	var dl := Label3D.new()
	dl.text = "졸업장"
	dl.font = font
	dl.font_size = 64
	dl.pixel_size = 0.006
	dl.modulate = NAVY
	dl.outline_modulate = CREAM
	dl.outline_size = 12
	dl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	dl.position.y = 1.0
	d.add_child(dl)
	var l2 := OmniLight3D.new()
	l2.light_energy = 2.0
	l2.omni_range = 6.0
	d.add_child(l2)
	d.add_child(_beam(Color(1, 1, 1)))
	add_child(d)
	items.append({"n": 0, "where": DIPLOMA.where, "root": d, "spin": sp, "dip": true, "pop": 0.0})
	_sync_items()


func _sync_items() -> void:
	for it in items:
		var show: bool = (_all() and state == S.PLAY and not free_mode) if it.dip else not got[it.n - 1]
		it.root.visible = show
		it.pop = 0.0
		it.spin.scale = Vector3.ONE


func _all() -> bool:
	return not got.has(false)


func _check_items(dt: float) -> void:
	var c := player.global_position + Vector3.UP * 0.9
	for it in items:
		if it.pop > 0.0:
			it.pop -= dt
			var k: float = 1.0 + (0.45 - it.pop) * 4.0
			it.spin.scale = Vector3.ONE * maxf(0.01, k * it.pop / 0.45)
			if it.pop <= 0.0:
				it.root.visible = false
			continue
		if not it.root.visible or state != S.PLAY:
			continue
		if c.distance_to(it.root.position) > (2.9 if it.dip else 2.5):
			continue
		it.pop = 0.45
		if it.dip:
			_finish()
			continue
		got[it.n - 1] = true
		_update_slots()
		var cnt := got.count(true)
		if cnt == 6:
			sfx.allbadges.play()
			_toast("배지 6개 완성! 노란 계단탑 꼭대기의 졸업장을 받으세요")
			items[6].root.visible = true
		else:
			sfx.coin.play()
			_toast("%d학년 배지 획득!  (%d/6)" % [it.n, cnt])


# ------------------------------------------------------------------ 진행
func _new_game() -> void:
	got = [false, false, false, false, false, false]
	t = 0.0
	free_mode = false
	state = S.PLAY
	player.respawn(START_POS, START_YAW)
	_sync_items()
	_update_slots()
	_begin_play()


func _begin_play() -> void:
	state = S.PLAY
	player.enabled = true
	player.camera.current = true
	_show_menu(null)
	hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false


func _pause() -> void:
	if state != S.PLAY:
		return
	state = S.PAUSE
	player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_menu(menu_pause)


func _finish() -> void:
	state = S.END
	sfx.fanfare.play()
	if best <= 0.0 or t < best:
		best = t
	_save_cfg()
	rec_now.text = _fmt(t)
	rec_best.text = _fmt(best)
	_update_slots()
	player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(0.8).timeout
	_show_menu(menu_end)
	confetti.restart()
	confetti.emitting = true


func _fmt(x: float) -> String:
	var m := int(x / 60.0)
	return "%d:%04.1f" % [m, x - m * 60.0]


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause"):
		if state == S.PLAY:
			_pause()
		elif state == S.PAUSE:
			_begin_play()
	elif e.is_action_pressed("reset") and state == S.PLAY:
		player.respawn(START_POS, START_YAW)
	elif e.is_action_pressed("help"):
		keys_panel.visible = not keys_panel.visible
	elif e is InputEventMouseButton and e.pressed and state == S.PLAY and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(dt: float) -> void:
	match state:
		S.TITLE:
			title_time += dt
			var a := sin(title_time * 0.11) * 0.35 + 0.72
			title_cam.global_position = Vector3(8 + sin(a) * 78, 30, 6 + cos(a) * 78)
			title_cam.look_at(Vector3(6, 8, 2))
			_auto_quality(dt)
		S.PLAY:
			if not free_mode:
				t += dt
	_check_items(dt)
	for it in items:
		if it.root.visible and it.pop <= 0.0:
			it.spin.rotation.y += dt * (1.2 if it.dip else 2.2)
			it.spin.position.y = sin(Time.get_ticks_msec() / 500.0 + it.root.position.x) * 0.18
	lbl_time.text = _fmt(t)
	_update_guide()
	toast_t -= dt
	toast.modulate.a = clampf(toast_t / 0.4, 0.0, 1.0)
	toast.visible = toast_t > 0.0
	var sp := player.velocity.length() if state == S.PLAY else 0.0
	(post.material as ShaderMaterial).set_shader_parameter("amount", clampf((sp - 14.0) / 34.0, 0.0, 1.0))
	cross.visible = state == S.PLAY


func _auto_quality(dt: float) -> void:
	# 처음 켰을 때만: 제목 화면에서 3초 재 보고 느리면 한 단계씩 낮춘다
	if quality >= 0 or world.is_web or title_time < 1.0:
		return
	fps_acc += dt
	fps_n += 1
	if fps_acc > 2.5:
		var fps := fps_n / fps_acc
		fps_acc = 0.0
		fps_n = 0
		if fps < 40.0 and world.quality > 0:
			world.apply_quality(world.quality - 1)
			opt_quality.select(world.quality)
		elif title_time > 9.0:
			quality = world.quality
			_save_cfg()


func _update_guide() -> void:
	if state != S.PLAY or free_mode:
		guide_panel.visible = false
		return
	var best_it = null
	var bd := 1e9
	var c := player.global_position + Vector3.UP * 0.9
	for it in items:
		if not it.root.visible or it.pop > 0.0:
			continue
		var d := c.distance_to(it.root.position)
		if d < bd:
			bd = d
			best_it = it
	if best_it == null:
		guide_panel.visible = false
		return
	guide_panel.visible = true
	var dp: Vector3 = best_it.root.position - player.global_position
	var y := player.yaw
	var fx := -sin(y)
	var fz := -cos(y)
	var rx := cos(y)
	var rz := -sin(y)
	guide_arrow.rotation = atan2(dp.x * rx + dp.z * rz, dp.x * fx + dp.z * fz)
	guide_txt.text = "졸업장" if best_it.dip else "%d학년 배지" % best_it.n
	var up: float = best_it.root.position.y - c.y
	guide_sub.text = "%s · %dm%s" % [best_it.where, roundi(bd), " · 위쪽" if up > 4.0 else ""]


# ------------------------------------------------------------------ 화면 만들기
func _box(bg: Color, border := NAVY, radius := 14, bw := 3, shadow := true) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	if shadow:
		s.shadow_color = Color(NAVY, 0.35)
		s.shadow_size = 0
		s.shadow_offset = Vector2(0, 4)
	return s


func _label(text: String, size: int, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(text: String, primary := true) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_font_size_override("font_size", 22 if primary else 18)
	for st in ["normal", "hover", "pressed", "focus"]:
		var bg := YELLOW if primary else Color.WHITE
		if st == "hover":
			bg = bg.lightened(0.12)
		if st == "pressed":
			bg = bg.darkened(0.08)
		var sb := _box(bg, NAVY, 14, 3)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		if st == "focus":
			sb.bg_color = Color(0, 0, 0, 0)
			sb.border_color = INK
		b.add_theme_stylebox_override(st, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, NAVY)
	b.pressed.connect(func(): sfx.click.play())
	return b


func _build_ui() -> void:
	var post_layer := CanvasLayer.new()
	post_layer.layer = 0
	add_child(post_layer)
	post = ColorRect.new()
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://scripts/speed.gdshader")
	post.material = sm
	post_layer.add_child(post)

	ui = CanvasLayer.new()
	ui.layer = 5
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 18
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	ui.add_child(root)

	# --- HUD
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	root.add_child(hud)
	var tp := PanelContainer.new()
	tp.add_theme_stylebox_override("panel", _box(Color(CREAM, 0.94)))
	tp.position = Vector2(16, 16)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.add_child(_label("여울초 졸업 스윙", 14, NAVY))
	lbl_time = _label("0:00.0", 30)
	tv.add_child(lbl_time)
	tp.add_child(tv)
	hud.add_child(tp)

	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", _box(Color(CREAM, 0.94)))
	sp.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	sp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	sp.position = Vector2(-16, 16)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 6)
	for i in 7:
		var pc := PanelContainer.new()
		pc.custom_minimum_size = Vector2(56 if i == 6 else 36, 36)
		var l := _label(str(i + 1) if i < 6 else "졸업", 16 if i < 6 else 14, NAVY)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pc.add_child(l)
		sh.add_child(pc)
		slots.append(pc)
	sp.add_child(sh)
	hud.add_child(sp)
	_update_slots()

	guide_panel = PanelContainer.new()
	guide_panel.add_theme_stylebox_override("panel", _box(Color(CREAM, 0.94)))
	guide_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	guide_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	guide_panel.position = Vector2(0, 16)
	var gh := HBoxContainer.new()
	gh.add_theme_constant_override("separation", 10)
	var arr_bg := Panel.new()
	arr_bg.custom_minimum_size = Vector2(38, 38)
	var ab := _box(NAVY, NAVY, 19, 0, false)
	arr_bg.add_theme_stylebox_override("panel", ab)
	guide_arrow = Control.new()
	guide_arrow.custom_minimum_size = Vector2(38, 38)
	guide_arrow.pivot_offset = Vector2(19, 19)
	guide_arrow.draw.connect(func():
		guide_arrow.draw_colored_polygon(PackedVector2Array([Vector2(19, 6), Vector2(30, 24), Vector2(22, 24), Vector2(22, 32), Vector2(16, 32), Vector2(16, 24), Vector2(8, 24)]), YELLOW))
	arr_bg.add_child(guide_arrow)
	gh.add_child(arr_bg)
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", -2)
	guide_txt = _label("1학년 배지", 18)
	guide_sub = _label("", 13, Color("#4a5672"))
	gv.add_child(guide_txt)
	gv.add_child(guide_sub)
	gh.add_child(gv)
	guide_panel.add_child(gh)
	hud.add_child(guide_panel)

	toast = PanelContainer.new()
	toast.add_theme_stylebox_override("panel", _box(YELLOW))
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.position = Vector2(0, 150)
	toast_lbl = _label("", 22, NAVY)
	toast.add_child(toast_lbl)
	toast.visible = false
	hud.add_child(toast)

	cross = Control.new()
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.draw.connect(func():
		cross.draw_arc(Vector2.ZERO, 9, 0, TAU, 32, Color(0, 0, 0, 0.45), 4.0, true)
		cross.draw_arc(Vector2.ZERO, 9, 0, TAU, 32, Color(1, 1, 1, 0.95), 2.0, true)
		cross.draw_circle(Vector2.ZERO, 2.2, Color.WHITE))
	hud.add_child(cross)

	keys_panel = PanelContainer.new()
	keys_panel.add_theme_stylebox_override("panel", _box(Color(CREAM, 0.92)))
	keys_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	keys_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	keys_panel.position = Vector2(16, -16)
	keys_panel.add_child(_label("WASD 이동 · Shift 전력질주(벽 달리기) · Space 점프\n왼쪽 클릭 누르고 있기 = 스윙 · 오른쪽 클릭/E = 당기기 (도착 순간 Space = 런치)\nC 다이브 · R 처음 자리 · Esc 메뉴 · H 이 도움말 숨기기", 14))
	hud.add_child(keys_panel)

	# --- 메뉴들
	menu_title = _menu_title()
	root.add_child(menu_title)
	menu_pause = _menu_pause()
	root.add_child(menu_pause)
	menu_end = _menu_end()
	root.add_child(menu_end)


func _card(width := 620) -> Array:
	var wrap := CenterContainer.new()
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.09, 0.14, 0.24, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(dim)
	holder.add_child(wrap)
	var card := PanelContainer.new()
	var st := _box(CREAM, NAVY, 22, 4)
	st.shadow_size = 0
	st.shadow_offset = Vector2(0, 8)
	st.content_margin_left = 30
	st.content_margin_right = 30
	st.content_margin_top = 24
	st.content_margin_bottom = 26
	card.add_theme_stylebox_override("panel", st)
	card.custom_minimum_size = Vector2(width, 0)
	wrap.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	holder.visible = false
	return [holder, v]


func _settings_row(v: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_label("그래픽", 16))
	opt_quality = OptionButton.new()
	for q in ["낮음 (빠름)", "중간", "높음 (실사)"]:
		opt_quality.add_item(q)
	opt_quality.custom_minimum_size = Vector2(170, 44)
	opt_quality.select(world.quality if world else 2)
	opt_quality.item_selected.connect(func(i):
		world.apply_quality(i)
		quality = i
		_save_cfg())
	row.add_child(opt_quality)
	row.add_child(_label("   마우스 감도", 16))
	sl_sens = HSlider.new()
	sl_sens.min_value = 0.0008
	sl_sens.max_value = 0.006
	sl_sens.step = 0.0001
	sl_sens.value = player.sens
	sl_sens.custom_minimum_size = Vector2(160, 44)
	sl_sens.value_changed.connect(func(x):
		player.sens = x
		_save_cfg())
	row.add_child(sl_sens)
	v.add_child(row)


func _menu_title() -> Control:
	var r := _card(660)
	var v: VBoxContainer = r[1]
	v.add_child(_label("전주여울초등학교 졸업 기념 게임", 15, BRICK))
	var h := HBoxContainer.new()
	h.add_child(_label("여울초 ", 52, NAVY))
	h.add_child(_label("졸업 스윙", 52, BRICK))
	v.add_child(h)
	var d := _label("거미줄을 쏘아 학교 위를 날아다니며 곳곳에 숨은 1~6학년 배지를 모으고,\n노란 계단탑 꼭대기에서 졸업장을 받으세요.", 17, Color("#33405c"))
	v.add_child(d)
	var ctl := _label("왼쪽 클릭 누르고 있기 = 스윙 (놓으면 날아감)  ·  오른쪽 클릭 = 당기기\nShift = 전력질주 · 벽으로 달리면 벽을 타고 올라감  ·  C = 다이브\n게임패드: RT 스윙 · LT 당기기 · A 점프", 15, Color("#33405c"))
	v.add_child(ctl)
	_settings_row(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	btn_start = _button("시작하기")
	btn_start.pressed.connect(_new_game)
	row.add_child(btn_start)
	if not world.is_web:
		var q := _button("끝내기", false)
		q.pressed.connect(func(): get_tree().quit())
		row.add_child(q)
	if best > 0.0:
		row.add_child(_label("   최고 기록 " + _fmt(best), 16, BRICK))
	v.add_child(row)
	return r[0]


func _menu_pause() -> Control:
	var r := _card(560)
	var v: VBoxContainer = r[1]
	v.add_child(_label("잠깐 멈춤", 36, NAVY))
	_settings_row_pause(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var c := _button("계속하기")
	c.pressed.connect(_begin_play)
	row.add_child(c)
	var n := _button("처음부터", false)
	n.pressed.connect(_new_game)
	row.add_child(n)
	if not world.is_web:
		var q := _button("끝내기", false)
		q.pressed.connect(func(): get_tree().quit())
		row.add_child(q)
	v.add_child(row)
	return r[0]


func _settings_row_pause(v: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_label("그래픽", 16))
	var o := OptionButton.new()
	for q in ["낮음 (빠름)", "중간", "높음 (실사)"]:
		o.add_item(q)
	o.custom_minimum_size = Vector2(170, 44)
	o.item_selected.connect(func(i):
		world.apply_quality(i)
		quality = i
		opt_quality.select(i)
		_save_cfg())
	menu_pause_quality = o
	row.add_child(o)
	var inv := CheckBox.new()
	inv.text = "상하 반전"
	inv.button_pressed = player.invert_y
	inv.toggled.connect(func(x):
		player.invert_y = x
		_save_cfg())
	row.add_child(inv)
	if not world.is_web:
		var fs := CheckBox.new()
		fs.text = "전체 화면"
		fs.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		fs.toggled.connect(func(x):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if x else DisplayServer.WINDOW_MODE_MAXIMIZED))
		row.add_child(fs)
	v.add_child(row)


var menu_pause_quality: OptionButton


func _menu_end() -> Control:
	var r := _card(600)
	var v: VBoxContainer = r[1]
	v.add_child(_label("6년 동안 정말 수고했어요", 15, BRICK))
	v.add_child(_label("졸업을 축하합니다!", 50, NAVY))
	v.add_child(_label("전주여울초등학교의 모든 배지를 모으고 졸업장을 받았어요.", 17, Color("#33405c")))
	var rec := HBoxContainer.new()
	rec.add_theme_constant_override("separation", 14)
	for k in 2:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(Color.WHITE, Color(NAVY, 0.3), 12, 2, false))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pv := VBoxContainer.new()
		pv.add_child(_label("이번 기록" if k == 0 else "최고 기록", 14, BRICK))
		var l := _label("0:00.0", 34)
		pv.add_child(l)
		if k == 0:
			rec_now = l
		else:
			rec_best = l
		p.add_child(pv)
		rec.add_child(p)
	v.add_child(rec)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var a := _button("다시 하기")
	a.pressed.connect(_new_game)
	row.add_child(a)
	var f := _button("계속 날아다니기", false)
	f.pressed.connect(func():
		free_mode = true
		_sync_items()
		_update_slots()
		_begin_play())
	row.add_child(f)
	v.add_child(row)
	confetti = CPUParticles2D.new()
	confetti.amount = 220
	confetti.lifetime = 5.0
	confetti.one_shot = true
	confetti.explosiveness = 0.85
	confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	confetti.emission_rect_extents = Vector2(900, 10)
	confetti.position = Vector2(640, -30)
	confetti.direction = Vector2(0, 1)
	confetti.spread = 30
	confetti.gravity = Vector2(0, 260)
	confetti.initial_velocity_min = 60
	confetti.initial_velocity_max = 220
	confetti.angular_velocity_min = -300
	confetti.angular_velocity_max = 300
	confetti.scale_amount_min = 6
	confetti.scale_amount_max = 11
	var grad := Gradient.new()
	grad.colors = PackedColorArray([YELLOW, NAVY, Color("#e8441e"), Color("#4b8a38"), Color.WHITE])
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	confetti.color_initial_ramp = grad
	confetti.emitting = false
	r[0].add_child(confetti)
	return r[0]


func _show_menu(m: Control) -> void:
	for x in [menu_title, menu_pause, menu_end]:
		x.visible = x == m
	if m == menu_pause:
		menu_pause_quality.select(world.quality)
	if m:
		hud.visible = m != menu_title
		var b := m.find_children("*", "Button", true, false)
		if b.size() > 0:
			(b[0] as Button).grab_focus.call_deferred()


func _update_slots() -> void:
	for i in slots.size():
		var on: bool = (got[i] if i < 6 else (state == S.END or free_mode))
		var st := _box(YELLOW if on else Color(1, 1, 1, 0), NAVY if on else Color(NAVY, 0.45), 18 if i < 6 else 10, 2, false)
		st.content_margin_left = 0
		st.content_margin_right = 0
		st.content_margin_top = 0
		st.content_margin_bottom = 0
		if i == 6 and on:
			st.bg_color = Color.WHITE
		slots[i].add_theme_stylebox_override("panel", st)


func _toast(msg: String) -> void:
	toast_lbl.text = msg
	toast_t = 2.6
