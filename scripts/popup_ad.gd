class_name PopupAd
extends UiBody
## 바탕화면에 뜨는 창. 광고창이 띄우는 광고 팝업 말고도 시계 알람마다 여러 종류가 뜬다 (kind).
## 공중에 둥둥 떠서 시야를 가리고, 던진 숫자와 총알을 막아 버린다. 집으면 그때부터 중력을 받는다.
## 부수면(창 겹치기, 내려찍기에 깔림, 베기, 광고창에 던지기, 앱) 그 창의 부품이 떨어진다 (part.gd).
## X나 체크박스로 얌전히 닫으면 부품이 안 나온다. 휴지통에 넣어도 안 나온다.
##   ad        광고: X는 가짜일 때가 많다(누르면 하나 더 뜸). 진짜 닫기는 "오늘 하루 보지 않기". 부서지면 광고 수익이 날아가 광고창이 깎인다
##   install   설치 중: 다 차면 광고를 하나 더 깔고 닫힌다
##   error     경고: 몇 초마다 "!"를 쏜다 (맞는 조합 없이 빌드해도 뜬다)
##   mixer     볼륨 믹서
##   explorer  새 폴더: 크고 무겁다
##   taskmgr   작업 관리자: 세 번 쳐야 부서진다. 몇 초마다 쥐고 있는 검이나 만든 앱을 강제 종료한다. 희귀 부품(강제 종료)이 나온다

const SZ := Vector2(112, 52)     # 광고 크기 (다른 창은 KINDS 크기)
const TEXTS := ["무료 쿠폰 도착", "님 당첨!!", "지금 클릭", "1+1 마감 임박", "앱에서 보기", "알림 허용 ▶", "회원님만 특가", "오늘만 이 가격"]
const X_RECT := Rect2(41, -25, 13, 11)       # 광고 크기 기준 (x_rect()가 창 크기에 맞춘다)
const SKIP_RECT := Rect2(-52, 12, 104, 11)   # □ 오늘 하루 보지 않기
const MAX_POPUPS := 6
const KINDS := {
	"ad": {"title": "광고", "size": Vector2(112, 52), "parts": ["strip", "x"]},
	"install": {"title": "설치 중", "size": Vector2(112, 52), "parts": ["ring", "check"]},
	"error": {"title": "경고", "size": Vector2(100, 48), "parts": ["warn", "x"]},
	"mixer": {"title": "볼륨 믹서", "size": Vector2(104, 54), "parts": ["slider", "x"]},
	"explorer": {"title": "새 폴더 (4)", "size": Vector2(116, 60), "parts": ["folder", "scroll"]},
	"taskmgr": {"title": "작업 관리자", "size": Vector2(128, 72), "parts": ["kill", "x"]},
}
const COMMON := ["ad", "install", "error", "mixer", "explorer"]
const INSTALL_TIME := 20.0
const ERROR_SHOT := 4.5
const TASKMGR_HP := 3
const TASKMGR_EVERY := 7.0
const ERR_TEXTS := ["알 수 없는 오류", "응답하지 않음", "0x0000999", "메모리 부족"]

var kind := "ad"
var msg := ""
var bob := 0.0
var floating := true
var open_k := 0.0
var fake_x := true
var checked := 0.0
var crushed := false
var hp := 1
var hurt_cd := 0.0
var hurt_flash := 0.0
var t := 0.0                 # 뜬 뒤 지난 시간
var shot_t := ERROR_SHOT
var atk_t := TASKMGR_EVERY
var beam_to = null           # 작업 관리자가 강제 종료한 곳 (잠깐 빨간 선)
var beam_t := 0.0


func _ready() -> void:
	var info: Dictionary = KINDS.get(kind, KINDS["ad"])
	var sz: Vector2 = info["size"]
	setup(sz, Game.L_SOLID, 1.6 if kind == "explorer" or kind == "taskmgr" else 1.2, 0.2)
	add_to_group("popup")
	gravity_scale = 0.0
	linear_damp = 3.0
	angular_damp = 4.0
	boss_damage = 20
	boss_stagger = 20.0
	priority = 1
	z_index = 7
	color_main = title_color()
	hp = TASKMGR_HP if kind == "taskmgr" else 1
	if msg == "":
		msg = TEXTS.pick_random() if kind == "ad" else ERR_TEXTS.pick_random()
	bob = randf() * TAU
	fake_x = kind == "ad" and randf() < 0.65
	shot_t = ERROR_SHOT * randf_range(0.6, 1.0)
	if not floating:
		_fall()


func title() -> String:
	return KINDS.get(kind, KINDS["ad"])["title"]


func title_color() -> Color:
	match kind:
		"install": return Game.BLUE
		"error": return Game.RED
		"mixer": return Game.GREEN
		"explorer": return Game.ACCENT
		"taskmgr": return Game.LINE
	return Game.PINK


func x_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 15.0, -size.y * 0.5 + 1.0, 13, 11)


func _physics_process(delta: float) -> void:
	super(delta)
	if is_queued_for_deletion():
		return
	t += delta
	open_k = minf(1.0, open_k + delta * 4.5)
	hurt_cd = maxf(0.0, hurt_cd - delta)
	hurt_flash = maxf(0.0, hurt_flash - delta)
	beam_t = maxf(0.0, beam_t - delta)
	if checked > 0.0:
		checked -= delta
		if checked <= 0.0:
			close()
			return
	if floating and not held:
		bob += delta
		linear_velocity.y += sin(bob * 2.0) * 6.0 * delta * 10.0
		angular_velocity = -rotation * 3.0
	if Game.state != Game.State.PLAYING or crushed or held:
		return
	match kind:
		"install":
			if t >= INSTALL_TIME:
				_install_done()
		"error":
			shot_t -= delta
			if shot_t <= 0.0:
				shot_t = ERROR_SHOT
				_shoot()
		"taskmgr":
			atk_t -= delta
			if atk_t <= 0.0:
				atk_t = TASKMGR_EVERY
				_force_quit()


func _on_grab() -> void:
	if floating:
		_fall()


## 둥둥 뜨기를 그만두고 떨어지는 보통 물체가 된다
func _fall() -> void:
	floating = false
	gravity_scale = 0.8
	linear_damp = 0.1
	angular_damp = 1.0


## 창 겹치기: 손에 든 것이나 던진 것이 세게 와서 박으면 박살
func _on_body_entered(b: Node) -> void:
	if crushed or not is_instance_valid(b) or not (b is UiBody) or b.is_queued_for_deletion():
		return
	var heavy_enough: bool = b.mass >= 0.9 or (b is DmgNumber and b.heavy())
	if not heavy_enough or not (b.held or b.is_armed()):
		return
	var rel: float = (b.prev_vel - prev_vel).length()
	if rel < Game.CRUSH_SPEED:
		return
	crush("광고 박살" if kind == "ad" else title() + " 박살")
	# 창으로 창을 찍으면 둘 다 깨진다
	if b is PopupAd and not b.crushed:
		b.crush("")


## 박살 (창 겹치기, 내려찍기에 깔림, 베기, 앱). 그 창의 부품이 떨어진다.
## 광고는 광고 수익이 날아가서 광고창이 깎인다. 작업 관리자는 세 번 쳐야 부서진다 (force면 한 번에)
## drop = false면 부품 하나만 (조각 검으로 벤 반토막)
func crush(label: String, drop := true, force := false) -> void:
	if crushed:
		return
	if hp > 1 and not force:
		if hurt_cd > 0.0:
			return
		hp -= 1
		hurt_cd = 0.3
		hurt_flash = 0.25
		Sfx.play("clang", -4.0, 1.2)
		Game.hitstop(0.03, 0.05)
		if Game.fx:
			Game.fx.float_text(global_position + Vector2(0, -size.y * 0.5 - 6.0), "%d/%d" % [hp, TASKMGR_HP], Game.LINE)
			Game.fx.debris(global_position, Game.LINE, 5, 120.0)
		return
	crushed = true
	Game.stats.crushed += 1
	_revenue_hit(label)
	Game.hitstop(0.05, 0.05)
	if Game.fx:
		Game.fx.shake(3.0, Vector2.DOWN)
	_drop_parts(-1 if drop else 1)
	shatter(18)


## 이 창의 부품을 떨어뜨린다. n = 몇 개만 (음수면 전부)
func _drop_parts(n := -1) -> void:
	if Game.main == null:
		return
	var list: Array = KINDS.get(kind, KINDS["ad"])["parts"].duplicate()
	if kind == "ad" and randf() < 0.4:
		list.append("check")
	if kind == "taskmgr":
		list.append(Part.SIZES.keys().filter(func(k): return not Part.RARE.has(k)).pick_random())
	list.shuffle()
	if n >= 0:
		list.resize(mini(n, list.size()))
	for i in list.size():
		var off := Vector2(randf_range(-size.x * 0.3, size.x * 0.3), randf_range(-size.y * 0.25, size.y * 0.1))
		var p := Part.make(list[i], to_global(off), Vector2(randf_range(-110.0, 110.0), randf_range(-260.0, -150.0)))
		Game.main.spawn.call_deferred(p)


## 휴지통에 들어갔다
func trash(bin: Vector2) -> void:
	if crushed:
		return
	crushed = true
	Game.stats.trashed += 1
	_revenue_hit("휴지통으로 이동")
	Sfx.play("crunch", -4.0, 1.2)
	if Game.fx:
		Game.fx.burst(bin, color_main, 10, 90.0)
	queue_free()


func _revenue_hit(label: String) -> void:
	var b = Game.boss
	if label != "" and Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -22), label, color_main)
	if kind == "ad" and is_instance_valid(b) and b.is_open():
		b.take_hit(Game.CRUSH_DMG, global_position, 8.0)


func is_button_at(point: Vector2) -> bool:
	var lp := to_local(point)
	return x_rect().grow(3.0).has_point(lp) or (kind == "ad" and SKIP_RECT.has_point(lp))


func press(point: Vector2, button: int) -> int:
	var lp := to_local(point)
	if button == MOUSE_BUTTON_LEFT and kind == "ad" and SKIP_RECT.has_point(lp):
		if checked <= 0.0:
			checked = 0.18   # 체크 표시가 잠깐 보이고 닫힌다
			Sfx.play("click")
		return 1
	if button == MOUSE_BUTTON_LEFT and x_rect().grow(3.0).has_point(lp):
		if fake_x:
			_fake_x()
		else:
			close()
		return 1
	var r := super(point, button)
	if r == 2:
		Sfx.play("grab")
	return r


## 가짜 X: 닫히기는커녕 하나 더 뜬다 (너무 많으면 X가 반대쪽으로 도망간다)
func _fake_x() -> void:
	if Game.fx:
		Game.fx.float_text(to_global(x_rect().get_center()) + Vector2(0, -8), "ㅋ", Game.PINK)
	if get_tree().get_nodes_in_group("popup").size() < MAX_POPUPS:
		var p := PopupAd.new()
		p.msg = msg
		p.position = global_position + Vector2(14, 12)
		Game.main.spawn(p)
		p.linear_velocity = Vector2(80, 40)
		Sfx.play("popup", -2.0, 1.3)
	else:
		Sfx.play("blip", -4.0, 1.4)
	fake_x = randf() < 0.5


func close() -> void:
	Sfx.play("close", -4.0, 1.3)
	if Game.fx:
		Game.fx.burst(global_position, color_main, 6, 90.0)
		Game.fx.debris(global_position, color_main, 8, 120.0)
	queue_free()


## 광고창에 던져 맞혔다: 부서지면서 부품이 떨어진다
func _after_boss_hit(_boss) -> void:
	if hp > 1:
		crush("")
		linear_velocity = Vector2(randf_range(-120.0, 120.0), -160.0)
		return
	crushed = true
	_drop_parts()
	shatter(16)


# --- 종류별 행동 ---

## 설치 끝: 광고를 하나 더 깔고 닫힌다
func _install_done() -> void:
	crushed = true
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -20), "설치 완료: 광고 도우미", Game.BLUE)
	Game.main.spawn_popup(global_position + Vector2(10, -10), Vector2(randf_range(-80.0, 80.0), -60.0), "ad", true)
	close()


## 경고창: 사람 쪽으로 "!"
func _shoot() -> void:
	var p = Game.player
	if not is_instance_valid(p) or open_k < 1.0:
		return
	var dir: Vector2 = (p.global_position - global_position).normalized()
	var b := Bullet.new()
	b.position = global_position + dir * (size.length() * 0.5 + 9.0)   # 창 모서리 밖에서 (자기 창에 맞고 터지지 않게)
	b.dmg = randi_range(5, 8)
	Game.main.spawn(b)
	b.linear_velocity = dir * 170.0
	Sfx.play("error", -8.0, 1.4)


## 작업 관리자: 쥐고 있는 검이나 만든 앱을 강제 종료. 끝낼 게 없으면 "!" 두 발
func _force_quit() -> void:
	var p = Game.player
	if is_instance_valid(p) and p.has_method("has_blade") and p.has_blade():
		p.end_blade()
		_beam(p.global_position)
		return
	var best = null
	var bd := 1e9
	for a in get_tree().get_nodes_in_group("app"):
		if is_instance_valid(a) and not a.used and not a.is_queued_for_deletion() and a.stuck_to == null:
			var d: float = a.global_position.distance_to(global_position)
			if d < bd:
				bd = d
				best = a
	if best != null:
		_beam(best.global_position)
		best.force_quit()
		return
	_shoot()
	get_tree().create_timer(0.25, false).timeout.connect(_shoot_again)


func _shoot_again() -> void:
	if not crushed and is_inside_tree():
		_shoot()


func _beam(to: Vector2) -> void:
	beam_to = to
	beam_t = 0.35
	Sfx.play("error", -4.0, 0.8)
	if Game.fx:
		Game.fx.float_text(to + Vector2(0, -26), "강제 종료", Game.RED)


# --- 그리기 ---

func _draw() -> void:
	if beam_t > 0.0 and beam_to != null:
		var to := to_local(beam_to)
		var n := int(to.length() / 5.0)
		for i in n:
			if i % 2 == 0:
				draw_rect(Rect2((to * float(i) / n).round() - Vector2(1, 1), Vector2(2, 2)), Color(Game.RED, beam_t / 0.35))
	if open_k < 1.0:
		var k := Px.pop_scale(open_k)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var r := rect()
	var line := Game.LINE if hurt_flash <= 0.0 else Game.RED
	Px.frame(self, r, line, Color(0.12, 0.09, 0.18, 0.97), 2.0, shadow_off(4.0))
	var tb := Rect2(r.position + Vector2(2, 2), Vector2(size.x - 4.0, 11))
	var tc := title_color()
	if kind == "taskmgr" and atk_t < 0.9 and int(Game.now * 10.0) % 2 == 0:
		tc = Game.RED
	draw_rect(tb, tc)
	Px.text(self, tb.position + Vector2(3, 0), title(), 10, Game.BG, Game.font_small)
	var xr := x_rect()
	Px.notched(self, xr, 1.0, Game.LINE)
	Px.text_center(self, xr.get_center() + Vector2(0, -1), "×", 10, Game.BG, Game.font_small)
	match kind:
		"ad": _draw_ad()
		"install": _draw_install()
		"error": _draw_error()
		"mixer": _draw_mixer()
		"explorer": _draw_explorer()
		"taskmgr": _draw_taskmgr()
	if open_k < 1.0:
		draw_set_transform(Vector2.ZERO)


func _draw_ad() -> void:
	var blink := int(Game.now * 4.0 + bob) % 2 == 0
	Px.text_center(self, Vector2(0, -3), msg, 10, Game.ACCENT if blink else Game.TEXT, Game.font_small)
	# 진짜 닫기는 여기 (작고 흐리게)
	var box := Rect2(SKIP_RECT.position + Vector2(2, 2), Vector2(7, 7))
	draw_rect(box, Game.DIM)
	draw_rect(box.grow(-1.0), Color(0.12, 0.09, 0.18))
	if checked > 0.0:
		draw_rect(Rect2(box.position + Vector2(2, 2), Vector2(3, 3)), Game.ACCENT)
	Px.text(self, SKIP_RECT.position + Vector2(12, 0), "오늘 하루 보지 않기", 10, Game.DIM, Game.font_small)


func _draw_install() -> void:
	var pct := clampi(int(t / INSTALL_TIME * 100.0), 0, 99)
	Part.draw_art(self, "ring", Vector2(-40, -4), false, Game.now)
	Px.text(self, Vector2(-30, -11), "설치 중... %d%%" % pct, 10, Game.TEXT, Game.font_small)
	var bar := Rect2(-30, 2, 78, 5)
	draw_rect(bar, Color(0, 0, 0, 0.5))
	draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2((bar.size.x - 2) * pct / 100.0, 3)), Game.BLUE)
	Part.draw_art(self, "check", Vector2(-44, 15), true)
	Px.text(self, Vector2(-36, 9), "제휴 앱도 설치", 10, Game.DIM, Game.font_small)


func _draw_error() -> void:
	Part.draw_art(self, "warn", Vector2(-32, 0))
	Px.text(self, Vector2(-20, -10), msg, 10, Game.TEXT, Game.font_small)
	var btn := Rect2(4, 6, 36, 12)
	var hot := shot_t < 0.8 and int(Game.now * 10.0) % 2 == 0
	Px.notched(self, btn, 1.0, Game.RED if hot else Game.LINE)
	Px.text_center(self, btn.get_center() + Vector2(0, -1), "확인", 10, Game.BG, Game.font_small)


func _draw_mixer() -> void:
	var rows := [["광고.exe", 1.0], ["방문자", 0.18]]
	for i in rows.size():
		var y := -8.0 + i * 16.0
		Px.text(self, Vector2(-48, y - 6.0), rows[i][0], 10, Game.DIM, Game.font_small)
		var tr := Rect2(6, y, 38, 3)
		draw_rect(tr, Color(0.25, 0.22, 0.32))
		var k: float = rows[i][1]
		draw_rect(Rect2(tr.position, Vector2(tr.size.x * k, 3)), Game.GREEN if i == 1 else Game.RED)
		draw_rect(Rect2(tr.position + Vector2(tr.size.x * k - 2.0, -2), Vector2(4, 7)), Game.LINE)


func _draw_explorer() -> void:
	# 폴더 세 개 + 이름, 아래 줄은 스크롤해야 보이는 척 반쯤
	var names := ["새 폴더", "진짜", "최종"]
	for i in 3:
		var c := Vector2(-42 + i * 34, -9)
		Part.draw_art(self, "folder", c)
		Px.text_center(self, c + Vector2(0, 11), names[i], 10, Color(Game.TEXT, 0.6), Game.font_small)
		Part.draw_art(self, "folder", c + Vector2(0, 26))
	draw_rect(Rect2(-size.x * 0.5 + 2.0, size.y * 0.5 - 6.0, size.x - 18.0, 4.0), Color(0.12, 0.09, 0.18))
	Part.draw_art(self, "scroll", Vector2(size.x * 0.5 - 7.0, 6), true)


func _draw_taskmgr() -> void:
	var y0 := -size.y * 0.5 + 15.0
	Px.text(self, Vector2(-58, y0), "이름", 10, Game.DIM, Game.font_small)
	Px.text(self, Vector2(30, y0), "CPU", 10, Game.DIM, Game.font_small)
	var rows := [["광고.exe", "99%"], ["체력바.exe", "1%"], ["방문자.exe", "12%"]]
	var sel := int(Game.now * 1.5) % rows.size()
	for i in rows.size():
		var y := y0 + 11.0 + i * 10.0
		if i == sel:
			draw_rect(Rect2(-60, y + 1.0, size.x - 8.0, 10), Color(Game.BLUE, 0.35))
		Px.text(self, Vector2(-58, y), rows[i][0], 10, Game.TEXT, Game.font_small)
		Px.text(self, Vector2(30, y), rows[i][1], 10, Game.RED if i == 0 else Game.TEXT, Game.font_small)
	var btn := Rect2(2, size.y * 0.5 - 15.0, 58, 12)
	Px.notched(self, btn, 1.0, Game.RED if atk_t < 0.9 else Game.LINE)
	Px.text_center(self, btn.get_center() + Vector2(0, -1), "작업 끝내기", 10, Game.BG, Game.font_small)
	# 남은 내구 (세 칸)
	for i in TASKMGR_HP:
		draw_rect(Rect2(-60 + i * 7, size.y * 0.5 - 10.0, 5, 4), Game.GREEN if i < hp else Color(0, 0, 0, 0.4))
