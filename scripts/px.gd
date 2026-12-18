class_name Px
extends RefCounted
## 픽셀 창 그리기 도구. 예전 화면 스타일을 그대로 가져왔다:
## 모서리가 한 칸씩 깎인 창, 오른쪽 아래로 떨어지는 딱딱한 그림자, 칸으로 나뉜 막대, 갈무리 글꼴.
## 게임 속 물체는 frame()/text()로 직접 그리고, 시작·결과 화면 같은 창은 PixelFrame 스타일박스를 쓴다.
##
## 화면 크기는 640x360 (창에서는 2배, 3배로 키워 보여 준다). 글자 크기는
##   갈무리11 (Game.font, font_bold): 12의 배수
##   갈무리9  (Game.font_small)     : 10의 배수
## 로만 써야 픽셀이 고르게 나온다.

const SHADOW := Color(0, 0, 0, 0.72)
const SHADOW_SOFT := Color(0, 0, 0, 0.22)     # 딱딱한 그림자 뒤로 한 번 더 넓게 깔리는 옅은 그림자
const BEVEL_HI := Color(1, 1, 1, 0.16)        # 창 안쪽 위·왼쪽 밝은 줄
const BEVEL_LO := Color(0, 0, 0, 0.38)        # 창 안쪽 아래·오른쪽 어두운 줄


## 각진 창 (Control용). 테두리 → 안쪽 바탕, 그림자는 오른쪽 아래.
class PixelFrame extends StyleBox:
	var bg := Color(0.06, 0.05, 0.1, 0.95)
	var line := Color(0.9, 0.86, 0.78)
	var width := 2
	var shadow := 3

	func _draw(ci: RID, r: Rect2) -> void:
		if shadow > 0:
			if width >= 2:
				_notched(ci, Rect2(r.position + Vector2(shadow, shadow) * 1.8, r.size), width + 1, SHADOW_SOFT)
			_notched(ci, Rect2(r.position + Vector2(shadow, shadow), r.size), width, SHADOW)
		if width > 0:
			_notched(ci, r, width, line)
		var inner := r.grow(-width)
		_notched(ci, inner, maxf(width * 0.5, 1.0), bg)
		if width >= 2 and inner.size.x > 8 and inner.size.y > 8:
			RenderingServer.canvas_item_add_rect(ci, Rect2(inner.position.x + 1, inner.position.y, inner.size.x - 2, 1), BEVEL_HI)
			RenderingServer.canvas_item_add_rect(ci, Rect2(inner.position.x, inner.position.y + 1, 1, inner.size.y - 2), BEVEL_HI)
			RenderingServer.canvas_item_add_rect(ci, Rect2(inner.position.x + 1, inner.end.y - 1, inner.size.x - 2, 1), BEVEL_LO)
			RenderingServer.canvas_item_add_rect(ci, Rect2(inner.end.x - 1, inner.position.y + 1, 1, inner.size.y - 2), BEVEL_LO)

	func _notched(ci: RID, r: Rect2, n: float, c: Color) -> void:
		RenderingServer.canvas_item_add_rect(ci, Rect2(r.position.x + n, r.position.y, r.size.x - 2.0 * n, r.size.y), c)
		RenderingServer.canvas_item_add_rect(ci, Rect2(r.position.x, r.position.y + n, r.size.x, r.size.y - 2.0 * n), c)


## 칸으로 나뉜 막대
class SegBar extends Control:
	var value := 0.0          # 0~1
	var segments := 10
	var seg_w := 6
	var gap := 1
	var fill := Color(1, 1, 1)
	var empty := Color(1, 1, 1, 0.1)

	func setup(n: int, w: int, h: int, c: Color) -> void:
		segments = n
		seg_w = w
		fill = c
		custom_minimum_size = Vector2(2 + n * w + (n - 1) * gap, h)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.75))
		var lit := value * segments
		for i in segments:
			var on := float(i) + 0.5 < lit
			draw_rect(Rect2(1 + i * (seg_w + gap), 1, seg_w, size.y - 2), fill if on else empty)


# --- 게임 속 물체 그리기 ---

## 모서리가 n칸 깎인 사각형
static func notched(ci: CanvasItem, r: Rect2, n: float, c: Color) -> void:
	ci.draw_rect(Rect2(r.position.x + n, r.position.y, r.size.x - 2.0 * n, r.size.y), c)
	ci.draw_rect(Rect2(r.position.x, r.position.y + n, r.size.x, r.size.y - 2.0 * n), c)


## 픽셀 창 한 장. shadow는 그림자가 떨어지는 방향 (돌아가는 물체는 화면 기준 오른쪽 아래가 되게 넘겨 준다)
## 테두리가 2칸 이상인 큰 창은 옛날 프로그램 창처럼 안쪽에 밝은/어두운 줄을 넣어 두께를 준다
static func frame(ci: CanvasItem, r: Rect2, line: Color, bg: Color, w := 2.0, shadow := Vector2(3, 3)) -> void:
	var big := w >= 2.0
	if shadow != Vector2.ZERO:
		if big:
			notched(ci, Rect2(r.position + shadow * 1.8, r.size), w + 1.0, SHADOW_SOFT)
		notched(ci, Rect2(r.position + shadow, r.size), w, SHADOW)
	if w > 0.0:
		notched(ci, r, w, line)
	var inner := r.grow(-w)
	notched(ci, inner, maxf(w * 0.5, 1.0), bg)
	if big and inner.size.x > 8.0 and inner.size.y > 8.0:
		bevel(ci, inner)


## 안쪽 테두리 한 줄: 위·왼쪽 밝게, 아래·오른쪽 어둡게
static func bevel(ci: CanvasItem, r: Rect2, hi := BEVEL_HI, lo := BEVEL_LO) -> void:
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y, r.size.x - 2, 1), hi)
	ci.draw_rect(Rect2(r.position.x, r.position.y + 1, 1, r.size.y - 2), hi)
	ci.draw_rect(Rect2(r.position.x + 1, r.end.y - 1, r.size.x - 2, 1), lo)
	ci.draw_rect(Rect2(r.end.x - 1, r.position.y + 1, 1, r.size.y - 2), lo)


## 튀어나오듯 열리는 크기 (0 → 1을 살짝 넘었다가 1). t는 0~1
static func pop_scale(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	var c1 := 2.2
	var u := t - 1.0
	return 1.0 + (c1 + 1.0) * u * u * u + c1 * u * u


static func _f(font: Font) -> Font:
	return font if font != null else Game.font


static func text_size(s: String, size: int, font: Font = null) -> Vector2:
	return _f(font).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size)


## 글자. pos = 왼쪽 위. shadow > 0 이면 오른쪽 아래로 까만 그림자
static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, color: Color, font: Font = null, shadow := Vector2.ZERO) -> void:
	var f := _f(font)
	var p := (pos + Vector2(0, f.get_ascent(size))).round()
	if shadow != Vector2.ZERO:
		ci.draw_string(f, p + shadow, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.85))
	ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func text_center(ci: CanvasItem, center: Vector2, s: String, size: int, color: Color, font: Font = null, shadow := Vector2.ZERO) -> void:
	var sz := text_size(s, size, font)
	text(ci, center - sz * 0.5, s, size, color, font, shadow)


## 까만 테두리 + 그림자 글자 (데미지 숫자, GAME OVER처럼 바탕 없이 떠 있는 글자)
static func text_outline(ci: CanvasItem, pos: Vector2, s: String, size: int, color: Color, font: Font = null, shadow := Vector2(2, 2), outline := Color(0, 0, 0)) -> void:
	var f := _f(font)
	var p := (pos + Vector2(0, f.get_ascent(size))).round()
	if shadow != Vector2.ZERO:
		ci.draw_string(f, p + shadow + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, SHADOW)
	for o in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]:
		ci.draw_string(f, p + o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline)
	ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## 점선 사각형 (UI가 떨어져 나간 빈자리)
static func dashed(ci: CanvasItem, r: Rect2, c: Color, dash := 3.0) -> void:
	var x := r.position.x
	while x < r.end.x:
		var w := minf(dash, r.end.x - x)
		ci.draw_rect(Rect2(x, r.position.y, w, 1), c)
		ci.draw_rect(Rect2(x, r.end.y - 1, w, 1), c)
		x += dash * 2.0
	var y := r.position.y
	while y < r.end.y:
		var h := minf(dash, r.end.y - y)
		ci.draw_rect(Rect2(r.position.x, y, 1, h), c)
		ci.draw_rect(Rect2(r.end.x - 1, y, 1, h), c)
		y += dash * 2.0


# --- 화면(Control) 만들기 ---

## 글자. shadow > 0 이면 그만큼 오른쪽 아래로 까만 그림자 (게임 화면 위에 바로 쓰는 글자)
static func label(s: String, size: int, color := Game.TEXT, font: Font = null, shadow := 0) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", _f(font))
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
static func wrap_label(s: String, size: int, width: float, color := Game.TEXT, font: Font = null) -> Label:
	var l := label(Game.keep_words(s), size, color, font)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l


static func style(line := Game.LINE, width := 2, shadow := 3, bg := Game.BG, margin := 9) -> PixelFrame:
	var f := PixelFrame.new()
	f.line = line
	f.width = width
	f.shadow = shadow
	f.bg = bg
	f.set_content_margin_all(margin)
	return f


static func window(parent: Control, st: StyleBox = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", st if st != null else style())
	parent.add_child(p)
	return p


static func vbox(parent: Control, sep := 4) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v


static func hbox(parent: Control, sep := 5) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h


## 창 제목: 노란 글씨 + 아래 가는 줄
static func heading(parent: Control, s: String, color := Game.ACCENT) -> void:
	parent.add_child(label(s, 12, color, Game.font_bold))
	var rule := ColorRect.new()
	rule.color = Color(Game.LINE, 0.35)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)


## 키 이름표: 각진 노란 테두리 안에 글자
static func key(s: String) -> PanelContainer:
	var f := style(Game.ACCENT, 1, 0, Color(0, 0, 0, 0.5), 0)
	f.content_margin_left = 4
	f.content_margin_right = 4
	f.content_margin_top = 1
	f.content_margin_bottom = 1
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.add_theme_stylebox_override("panel", f)
	p.add_child(label(s, 10, Game.ACCENT, Game.font_small))
	return p


## 키 + 설명 한 줄
static func key_row(k: String, desc: String, desc_width: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	row.add_child(key(k))
	var d := wrap_label(desc, 10, desc_width, Game.TEXT, Game.font_small)
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.custom_minimum_size.y = 14
	d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(d)
	return row


## 픽셀 창 버튼 (마우스를 올리면 노란 테두리, 누르면 노랑 바탕)
static func button(s: String) -> Button:
	var b := Button.new()
	b.text = s
	b.custom_minimum_size = Vector2(96, 26)
	b.add_theme_font_override("font", Game.font_bold)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_stylebox_override("normal", style(Game.LINE, 2, 2, Game.BG, 4))
	b.add_theme_stylebox_override("hover", style(Game.ACCENT, 2, 2, Color(0.14, 0.11, 0.2), 4))
	b.add_theme_stylebox_override("pressed", style(Game.ACCENT, 2, 0, Game.ACCENT, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Game.TEXT)
	b.add_theme_color_override("font_hover_color", Game.ACCENT)
	b.add_theme_color_override("font_pressed_color", Game.BG)
	b.add_theme_color_override("font_focus_color", Game.TEXT)
	b.mouse_default_cursor_shape = Control.CURSOR_ARROW
	return b


# --- 게임 안 안내 표시 (설명 글 대신 키·마우스 그림만) ---

const MOUSE_ART := [
	".XXXXXXX.",
	"XLLLXRRRX",
	"XLLLXRRRX",
	"XLLLXRRRX",
	"XXXXXXXXX",
	"XWWWWWWWX",
	"XWWWWWWWX",
	"XWWWWWWWX",
	"XWWWWWWWX",
	".XWWWWWX.",
	"..XXXXX..",
]


## 마우스 그림. button = "lmb" 이면 왼쪽, "rmb" 이면 오른쪽 버튼이 깜빡인다
static func mouse_icon(ci: CanvasItem, center: Vector2, button: String, on: bool) -> void:
	var o := (center - Vector2(4, 5)).floor()
	var ink := Color(0.05, 0.04, 0.08)
	var lit := Game.ACCENT if on else Game.LINE
	for y in MOUSE_ART.size():
		var row: String = MOUSE_ART[y]
		for x in row.length():
			var c := row[x]
			var col: Color
			match c:
				"X": col = ink
				"W": col = Game.LINE
				"L": col = lit if button == "lmb" else Game.LINE
				"R": col = lit if button == "rmb" else Game.LINE
				_: continue
			ci.draw_rect(Rect2(o.x + x, o.y + y, 1, 1), col)


## 키캡 여러 개를 가운데 맞춰 한 줄로
static func keycaps(ci: CanvasItem, center: Vector2, keys: Array, on: bool) -> void:
	var widths := []
	var total := 0.0
	for k in keys:
		var w := text_size(str(k), 10, Game.font_small).x + 8.0
		widths.append(w)
		total += w
	total += 3.0 * (keys.size() - 1)
	var x := (center.x - total * 0.5)
	var col := Game.ACCENT if on else Game.LINE
	for i in keys.size():
		var r := Rect2(floorf(x), floorf(center.y - 7.0), floorf(widths[i]), 13.0)
		ci.draw_rect(Rect2(r.position + Vector2(1, 2), r.size), Color(0, 0, 0, 0.6))
		notched(ci, r, 1.0, col)
		notched(ci, r.grow(-1.0), 1.0, Color(0.08, 0.06, 0.12))
		text(ci, r.position + Vector2(4, 1), str(keys[i]), 10, col, Game.font_small)
		x += widths[i] + 3.0
