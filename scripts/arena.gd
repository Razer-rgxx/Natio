class_name Arena
extends Node2D
## 경기장 = 컴퓨터 바탕화면: 배경(벽지·격자·바탕화면 아이콘), 바닥(작업 표시줄), 벽, 천장.
## HUD 자리 표시도 여기서 그린다: 왼쪽 위 "HP" 글자와 체력 숫자, 체력바를 떼어 갔을 때 남는 점선 빈자리.
## 무거운 게 떨어지면 작업 표시줄이 살짝 눌리고, 떠 있는 창들은 바닥에 그림자를 떨어뜨린다.
## 시계 알람(30초마다) 때는 작업 표시줄이 "업데이트 설치 중"으로 부풀어 올라 바닥을 밀어 올린다.
## 휴지통 아이콘에 광고 팝업을 던져 넣으면 지워진다.

const BAR_H := 24.0
const UPDATE_LIFT := 30.0       # 업데이트 때 바닥이 올라오는 높이
const UPDATE_TIME := 7.0
const TRASH_POS := Vector2(22, 108)
const ICONS := [
	["pc", Vector2(22, 58), "내 PC"],
	["trash", TRASH_POS, "휴지통"],
	["folder", Vector2(606, 66), "새 폴더 (3)"],
	["doc", Vector2(606, 114), "진짜최종\n(2).hwp"],
]

var floor_body: AnimatableBody2D
var trash_area: Area2D
var trash_count := 0
var trash_flash := 0.0
var lift := 0.0
var update_t := 0.0


func _ready() -> void:
	z_index = -10
	floor_body = AnimatableBody2D.new()
	floor_body.sync_to_physics = true
	floor_body.position = Vector2(Game.W * 0.5, Game.floor_y + 30.0)
	_wall_shape(floor_body, Vector2(Game.W + 80, 60))
	floor_body.add_to_group("floor")
	add_child(floor_body)
	_wall(Rect2(-40, -60, 40, Game.H + 120))                   # 왼쪽 벽
	_wall(Rect2(Game.W, -60, 40, Game.H + 120))                # 오른쪽 벽
	_wall(Rect2(-40, -40, Game.W + 80, 40))                    # 천장
	trash_area = Area2D.new()
	trash_area.collision_layer = 0
	trash_area.collision_mask = Game.L_SOLID
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(36, 40)
	cs.shape = rs
	trash_area.add_child(cs)
	trash_area.position = TRASH_POS
	add_child(trash_area)


func _wall_shape(b: PhysicsBody2D, sz: Vector2) -> void:
	b.collision_layer = Game.L_WORLD
	b.collision_mask = 0
	var cs := CollisionShape2D.new()
	var s := RectangleShape2D.new()
	s.size = sz
	cs.shape = s
	b.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.1
	b.physics_material_override = pm


func _wall(r: Rect2) -> void:
	var b := StaticBody2D.new()
	_wall_shape(b, r.size)
	b.position = r.get_center()
	add_child(b)


## 시계 알람: 작업 표시줄이 부풀어 오른다
func start_update() -> void:
	update_t = UPDATE_TIME
	Sfx.play("drop", -6.0, 0.55)


func _physics_process(delta: float) -> void:
	update_t = maxf(0.0, update_t - delta)
	var target := UPDATE_LIFT if update_t > 0.0 else 0.0
	lift = move_toward(lift, target, (40.0 if target > lift else 28.0) * delta)
	Game.floor_y = Game.FLOOR_Y - roundf(lift)
	floor_body.position.y = Game.floor_y + 30.0
	trash_flash = maxf(0.0, trash_flash - delta)
	# 휴지통: 손댄 팝업(떠 있지 않은 것)이 아이콘 위에 오면 지워진다
	for b in trash_area.get_overlapping_bodies():
		if b is PopupAd and not b.held and not b.floating and not b.is_queued_for_deletion() \
				and b.global_position.distance_to(TRASH_POS) < 80.0:
			b.trash(TRASH_POS)
			trash_count += 1
			trash_flash = 0.5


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
const TABS_END := 398.0     # 여기부터는 "앱 만들기" 칸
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
	# 늘어나는 창들: 광고 팝업, 그 밖의 창, 작업 관리자 (강제 종료 직전엔 빨갛게)
	var ads := 0
	var others := 0
	var tm = null
	for p in get_tree().get_nodes_in_group("popup"):
		if p.kind == "ad":
			ads += 1
		elif PopupAd.ELITES.has(p.kind) and tm == null:
			tm = p
		else:
			others += 1
	var pf := popup_flash > 0.0 and blink
	if ads > 0:
		x = _tab(x, fy, "광고 팝업 ×%d" % ads, TAB_BG, Game.PINK, Game.PINK, 1.0, Game.PINK if pf else none)
	if others > 0 and x < TABS_END - 60.0:
		x = _tab(x, fy, "창 ×%d" % others, TAB_BG, Game.TEXT, Game.LINE, 1.0, Game.LINE if pf else none)
	if tm != null and x < TABS_END - 60.0:
		var hot: bool = (tm.atk_t < 0.9 or tm.reg_edit != "") and blink
		var tname: String = "작업 관리자" if tm.kind == "taskmgr" else "레지스트리"
		x = _tab(x, fy, tname, Color(0.35, 0.1, 0.12) if hot else TAB_BG, Game.TEXT, Game.RED, float(tm.hp) / tm.max_hp, Game.RED if hot else none)
	if Game.main and is_instance_valid(Game.main.pause_win) and x < TABS_END - 60.0:
		x = _tab(x, fy, "일시정지", TAB_BG, Game.TEXT, Game.LINE, 1.0, none)
	if Game.state == Game.State.TITLE:
		_tab(x, fy, Game.TITLE, TAB_BG, Game.TEXT, Game.ACCENT, 1.0, none)


func _draw() -> void:
	var fy0 := Game.floor_y
	# 벽지: 위는 어둡고 바닥 쪽으로 갈수록 보랏빛이 돈다
	for i in 18:
		var y0 := i * 20.0
		var k := float(i) / 17.0
		draw_rect(Rect2(0, y0, Game.W, 20), Color(0.035 + 0.05 * k, 0.03 + 0.04 * k, 0.07 + 0.07 * k))
	# 모서리가 어두운 모니터 테두리 (비네트)
	for i in 6:
		var a := 0.07 * (6 - i)
		var d := i * 6.0
		draw_rect(Rect2(d, d, Game.W - d * 2.0, 6), Color(0, 0, 0, a))
		draw_rect(Rect2(d, d + 6, 6, Game.H - d * 2.0 - 6), Color(0, 0, 0, a))
		draw_rect(Rect2(Game.W - d - 6, d + 6, 6, Game.H - d * 2.0 - 6), Color(0, 0, 0, a))
	# 바닥 쪽이 은은하게 밝다 (사람이 서 있는 곳으로 눈이 간다)
	for i in 12:
		var h := 6.0
		var a := 0.006 * (i + 1)
		draw_rect(Rect2(0, fy0 - (12 - i) * h, Game.W, h), Color(0.6, 0.55, 0.85, a))
	# 배경 점 격자: 위는 흐리고 바닥으로 갈수록 진하다
	for y in range(8, int(fy0), 16):
		var k := float(y) / Game.FLOOR_Y
		var dot := Color(1, 1, 1, 0.025 + 0.07 * k * k)
		for x in range(8, int(Game.W), 16):
			draw_rect(Rect2(x, y, 1, 1), dot)
	# 바탕화면 아이콘
	for ic in ICONS:
		_icon(ic[1], ic[0], ic[2])
	# 사람 발밑 빛
	if is_instance_valid(Game.player):
		var px: float = Game.player.global_position.x
		for i in 4:
			var w := 44.0 - i * 10.0
			draw_rect(Rect2(px - w * 0.5, fy0 - 1.0 - i, w, 1.0), Color(0.75, 0.75, 1.0, 0.07 + i * 0.03))
	# 작업 표시줄 (바닥). 무거운 게 떨어지면 몇 픽셀 눌렸다 올라온다
	var fy := fy0 + roundf(Game.floor_bump)
	draw_rect(Rect2(0, fy, Game.W, Game.H - fy), Color(0.12, 0.1, 0.18))
	draw_rect(Rect2(0, fy, Game.W, 2), Game.LINE)
	draw_rect(Rect2(0, fy + 2, Game.W, 1), Color(1, 1, 1, 0.12))
	draw_rect(Rect2(0, fy + 3, Game.W, 1), Color(0, 0, 0, 0.3))
	if is_instance_valid(Game.player):
		draw_rect(Rect2(Game.player.global_position.x - 30.0, fy, 60.0, 2.0), Color(1, 1, 1, 0.35))
	# 떠 있는 것들이 바닥에 떨어뜨리는 그림자 (가까울수록 진하고 넓다)
	_draw_contact_shadows(fy)
	# 업데이트 중: 부풀어 오른 아랫부분
	if lift > 0.5:
		var pct := clampi(int((1.0 - update_t / UPDATE_TIME) * 100.0), 0, 99) if update_t > 0.0 else 100
		var uy := fy + BAR_H + 2.0
		var msg := "업데이트 설치 중 %d%% · 컴퓨터를 끄지 마세요" % pct if update_t > 0.0 else "다시 시작하는 중..."
		if uy + 12.0 < Game.H:
			Px.text(self, Vector2(10, uy), msg, 10, Game.DIM, Game.font_small)
			var bar := Rect2(Game.W - 150, uy + 3, 140, 6)
			draw_rect(bar, Color(0, 0, 0, 0.5))
			draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2((bar.size.x - 2) * pct / 100.0, 4)), Game.BLUE)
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


## 바닥 그림자: 바닥에서 가까울수록 진하고 넓게
func _draw_contact_shadows(fy: float) -> void:
	for b in get_tree().get_nodes_in_group("ui_body"):
		if not is_instance_valid(b) or b.docked or not b.visible:
			continue
		var rot: float = b.global_rotation
		var c := absf(cos(rot))
		var sn := absf(sin(rot))
		var hw: float = (c * b.size.x + sn * b.size.y) * 0.5
		var hh: float = (c * b.size.y + sn * b.size.x) * 0.5
		_shadow(b.global_position.x, b.global_position.y + hh, hw, fy)
	var boss = Game.boss
	if is_instance_valid(boss) and boss.is_open():
		_shadow(boss.global_position.x, boss.global_position.y + Boss.SIZE.y * 0.5, Boss.SIZE.x * 0.5, fy)
	if is_instance_valid(Game.player):
		var p: Vector2 = Game.player.global_position
		_shadow(p.x, p.y + Player.SIZE.y * 0.5, Player.SIZE.x * 0.5 + 2.0, fy)


func _shadow(x: float, bottom: float, hw: float, fy: float) -> void:
	var d := fy - bottom
	if d < -6.0 or d > 230.0:
		return
	var k := 1.0 - clampf(d / 230.0, 0.0, 1.0)
	var w := roundf(hw * 2.0 * (0.5 + 0.5 * k))
	var a := 0.55 * k * k
	draw_rect(Rect2(roundf(x - w * 0.5), fy, w, 2), Color(0, 0, 0, a))
	draw_rect(Rect2(roundf(x - w * 0.35), fy - 1, roundf(w * 0.7), 1), Color(0, 0, 0, a * 0.5))


## 바탕화면 아이콘 (흐리게, 배경 일부). 휴지통은 뭘 먹으면 뚜껑이 열리고 종이가 삐져나온다
func _icon(c: Vector2, kind: String, label: String) -> void:
	var a := 0.5
	var o := c.round() - Vector2(8, 8)
	var ln := Color(Game.LINE, a)
	match kind:
		"pc":
			draw_rect(Rect2(o + Vector2(1, 1), Vector2(14, 10)), ln)
			draw_rect(Rect2(o + Vector2(2, 2), Vector2(12, 8)), Color(Game.BLUE, a * 0.8))
			draw_rect(Rect2(o + Vector2(6, 11), Vector2(4, 2)), ln)
			draw_rect(Rect2(o + Vector2(4, 13), Vector2(8, 2)), ln)
		"trash":
			if trash_flash > 0.0 or trash_count > 0:
				a = 0.75 if trash_flash > 0.0 else 0.6
				ln = Color(Game.LINE, a)
			var full := trash_count > 0
			var lid_y := -1.0 if full else 2.0
			if trash_flash > 0.0 and int(trash_flash * 12.0) % 2 == 0:
				lid_y -= 2.0
			draw_rect(Rect2(o + Vector2(2, lid_y), Vector2(12, 2)), ln)
			draw_rect(Rect2(o + Vector2(6, lid_y - 1.0), Vector2(4, 1)), ln)
			if full:
				for i in mini(trash_count, 3):
					draw_rect(Rect2(o + Vector2(4 + i * 3, 1 - (i % 2)), Vector2(3, 4)), Color(Game.PINK, a))
			draw_rect(Rect2(o + Vector2(3, 4), Vector2(10, 11)), Color(Game.LINE, a * 0.8))
			for i in 3:
				draw_rect(Rect2(o + Vector2(5 + i * 3, 6), Vector2(1, 7)), Color(0, 0, 0, 0.35))
		"folder":
			draw_rect(Rect2(o + Vector2(1, 3), Vector2(6, 2)), Color(Game.ACCENT, a))
			draw_rect(Rect2(o + Vector2(1, 5), Vector2(14, 9)), Color(Game.ACCENT, a * 0.85))
			draw_rect(Rect2(o + Vector2(1, 5), Vector2(14, 1)), Color(1, 1, 1, 0.15))
		"doc":
			draw_rect(Rect2(o + Vector2(3, 1), Vector2(10, 14)), ln)
			draw_rect(Rect2(o + Vector2(10, 1), Vector2(3, 3)), Color(0, 0, 0, 0.35))
			for i in 4:
				draw_rect(Rect2(o + Vector2(5, 5 + i * 2), Vector2(6, 1)), Color(Game.BLUE, a))
	var lines := label.split("\n")
	for i in lines.size():
		Px.text_center(self, c + Vector2(0, 15 + i * 11), lines[i], 10, Color(Game.TEXT, a + 0.15), Game.font_small, Vector2(1, 1))
