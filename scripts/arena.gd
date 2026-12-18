extends Node2D
## 경기장: 배경 격자, 바닥(작업 표시줄), 벽, 천장.
## HUD 자리 표시도 여기서 그린다: 왼쪽 위 "HP" 글자와 체력 숫자, 체력바를 떼어 갔을 때 남는 점선 빈자리.

const BAR_H := 24.0


func _ready() -> void:
	z_index = -10
	_wall(Rect2(-40, Game.FLOOR_Y, Game.W + 80, 60), true)     # 바닥
	_wall(Rect2(-40, -60, 40, Game.H + 120))                   # 왼쪽 벽
	_wall(Rect2(Game.W, -60, 40, Game.H + 120))                # 오른쪽 벽
	_wall(Rect2(-40, -40, Game.W + 80, 40))                    # 천장


func _wall(r: Rect2, is_floor := false) -> void:
	var b := StaticBody2D.new()
	b.collision_layer = Game.L_WORLD
	b.collision_mask = 0
	var cs := CollisionShape2D.new()
	var s := RectangleShape2D.new()
	s.size = r.size
	cs.shape = s
	b.add_child(cs)
	b.position = r.get_center()
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.1
	b.physics_material_override = pm
	if is_floor:
		b.add_to_group("floor")
	add_child(b)


var last_hp := Game.HP_MAX
var chop_flash := 0.0
var last_popups := 0
var popup_flash := 0.0


func _process(delta: float) -> void:
	if Game.hp < last_hp:
		chop_flash = 0.35
	last_hp = Game.hp
	chop_flash = maxf(0.0, chop_flash - delta)
	var pc := get_tree().get_nodes_in_group("popup").size()
	if pc > last_popups:
		popup_flash = 0.6
	last_popups = pc
	popup_flash = maxf(0.0, popup_flash - delta)
	queue_redraw()


const TAB_BG := Color(0.2, 0.17, 0.28)
const TAB_OFF := Color(0.13, 0.11, 0.19)


## 탭 하나. ratio = 밑줄 길이(남은 체력 비율), border = 깜빡이는 테두리 색 (투명이면 없음)
func _tab(x: float, fy: float, label: String, bg: Color, txt: Color, line: Color, ratio: float, border: Color, strike := false) -> float:
	var w := maxf(Px.text_size(label, 10, Game.font_small).x + 12.0, 60.0)
	var r := Rect2(x, fy + 5, w, 15)
	if border.a > 0.0:
		Px.notched(self, r.grow(1.0), 1.0, border)
	Px.notched(self, r, 1.0, bg)
	draw_rect(Rect2(r.position.x + 1, r.end.y - 2, r.size.x - 2, 1), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(r.position.x + 1, r.end.y - 2, (r.size.x - 2) * clampf(ratio, 0.0, 1.0), 1), line)
	Px.text(self, r.position + Vector2(6, 1), label, 10, txt, Game.font_small)
	if strike:
		draw_rect(Rect2(r.position.x + 4, r.get_center().y, r.size.x - 8, 1), txt)
	return x + w + 4.0


func _draw_tabs(fy: float) -> void:
	var blink := int(Game.now * 8.0) % 2 == 0
	var none := Color(0, 0, 0, 0)
	var x := 6.0
	# 광고.exe
	var b = Game.boss
	if is_instance_valid(b):
		var ratio := float(Game.boss_hp) / Game.BOSS_HP
		if Game.boss_hp <= 0 or b.state == Boss.DEAD:
			x = _tab(x, fy, "광고.exe", TAB_OFF, Game.DIM, Game.DIM, 0.0, none, true)
		elif b.state == Boss.CLOSED:
			x = _tab(x, fy, "광고.exe", TAB_OFF, Game.DIM, Color(Game.PINK, 0.4), ratio, none)
		elif b.state == Boss.STUN:
			x = _tab(x, fy, "광고.exe (응답 없음)", Color(0.55, 0.55, 0.6), Game.BG, Game.ACCENT, ratio, Game.ACCENT if blink else none)
		elif b.enraged > 0.0:
			x = _tab(x, fy, "광고.exe", Color(0.35, 0.1, 0.12) if blink else TAB_BG, Game.RED, Game.RED, ratio, Game.RED)
		else:
			var warn: bool = b._tell_k() > 0.0
			x = _tab(x, fy, "광고.exe", TAB_BG, Game.TEXT, Game.PINK, ratio, Game.RED if warn and blink else none)
	# 체력바.exe
	var hb = Game.hp_bar
	if is_instance_valid(hb):
		var hr := float(Game.hp) / Game.HP_MAX
		var bg := TAB_BG
		var txt := Game.TEXT
		var line := Game.GREEN if Game.hp > 30 else (Game.RED if blink else Color(Game.RED, 0.4))
		var border := none
		var label := "체력바.exe"
		if Game.state == Game.State.DYING:
			bg = Color(0.4, 0.38, 0.44)
			txt = Game.BG
			label = "체력바.exe (응답 없음)"
		elif chop_flash > 0.0:
			bg = Color(0.45, 0.12, 0.12)
			border = Game.RED
		elif not hb.docked:
			border = Game.ACCENT if blink else Color(Game.ACCENT, 0.4)
			label = "체력바.exe (이동 중)"
		x = _tab(x, fy, label, bg, txt, line, hr, border)
	# 늘어나는 창들
	var pc := get_tree().get_nodes_in_group("popup").size()
	if pc > 0:
		x = _tab(x, fy, "광고 팝업 ×%d" % pc, TAB_BG, Game.PINK, Game.PINK, 1.0, Game.PINK if popup_flash > 0.0 and blink else none)
	if Game.main and is_instance_valid(Game.main.pause_win):
		x = _tab(x, fy, "일시정지", TAB_BG, Game.TEXT, Game.LINE, 1.0, none)
	if Game.state == Game.State.TITLE:
		_tab(x, fy, Game.TITLE, TAB_BG, Game.TEXT, Game.ACCENT, 1.0, none)


func _draw() -> void:
	# 바닥 쪽이 은은하게 밝다 (사람이 서 있는 곳으로 눈이 간다)
	var fy0 := Game.FLOOR_Y
	for i in 12:
		var h := 6.0
		var a := 0.006 * (i + 1)
		draw_rect(Rect2(0, fy0 - (12 - i) * h, Game.W, h), Color(0.6, 0.55, 0.85, a))
	# 배경 점 격자: 위는 흐리고 바닥으로 갈수록 진하다
	for y in range(8, int(Game.FLOOR_Y), 16):
		var k := float(y) / Game.FLOOR_Y
		var dot := Color(1, 1, 1, 0.025 + 0.07 * k * k)
		for x in range(8, int(Game.W), 16):
			draw_rect(Rect2(x, y, 1, 1), dot)
	# 사람 발밑 빛
	if is_instance_valid(Game.player):
		var px: float = Game.player.global_position.x
		for i in 4:
			var w := 44.0 - i * 10.0
			draw_rect(Rect2(px - w * 0.5, Game.FLOOR_Y - 1.0 - i, w, 1.0), Color(0.75, 0.75, 1.0, 0.07 + i * 0.03))
		draw_rect(Rect2(px - 30.0, Game.FLOOR_Y, 60.0, 2.0), Color(1, 1, 1, 0.35))
	# 작업 표시줄 (바닥)
	var fy := Game.FLOOR_Y
	draw_rect(Rect2(0, fy, Game.W, BAR_H), Color(0.12, 0.1, 0.18))
	draw_rect(Rect2(0, fy, Game.W, 2), Game.LINE)
	draw_rect(Rect2(0, fy + 2, Game.W, 1), Color(1, 1, 1, 0.12))
	# 왼쪽: 열려 있는 프로그램 칸. 상태(공격 중/응답 없음/닫힘/떼어 감/잘림)가 색과 테두리로 보인다
	_draw_tabs(fy)
	# 오른쪽: 시계 = 버틴 시간
	var clock := Game.clock_text(Game.play_time)
	var cs := Px.text_size(clock, 10, Game.font_small)
	var af: float = Game.main.alarm_flash if Game.main else 0.0
	var ring := af > 0.0 and int(af * 10.0) % 2 == 0
	var cx := Game.W - 8 - cs.x + (randi_range(-1, 1) if af > 0.0 else 0)
	if ring:
		Px.notched(self, Rect2(cx - 4, fy + 5, cs.x + 8, 15), 1.0, Game.ACCENT)
	Px.text(self, Vector2(cx, fy + 7), clock, 10, Game.BG if ring else Game.TEXT, Game.font_small)
	if af > 0.0:
		Px.text(self, Vector2(Game.W - 44, fy - 12), "따르릉", 10, Game.ACCENT, Game.font_small)
	if Game.state == Game.State.TITLE:
		return
	# 왼쪽 위 HP
	Px.text(self, Vector2(6, 10), "HP", 10, Game.TEXT, Game.font_small, Vector2(1, 1))
	var bar = Game.hp_bar
	var docked: bool = is_instance_valid(bar) and bar.docked
	if not docked:
		Px.dashed(self, Rect2(HpBar.DOCK_LEFT.x, HpBar.DOCK_LEFT.y - 6, Game.hp + 6, 12), Color(Game.LINE, 0.45))
	var num := str(Game.hp)
	Px.text(self, Vector2(HpBar.DOCK_LEFT.x + Game.hp + 12, 10), num, 10, Game.GREEN if Game.hp > 40 else (Game.ACCENT if Game.hp > 20 else Game.RED), Game.font_small, Vector2(1, 1))
	# 음량 막대 빈자리
	var vs = Game.volume_slider
	if is_instance_valid(vs) and not vs.docked and vs.dock != null:
		Px.dashed(self, Rect2(vs.dock - vs.size * 0.5, vs.size), Color(Game.LINE, 0.35))
	var et = Game.enrage_timer
	if is_instance_valid(et) and not et.docked and et.dock != null:
		Px.dashed(self, Rect2(et.dock - et.size * 0.5, et.size), Color(Game.RED, 0.45))
