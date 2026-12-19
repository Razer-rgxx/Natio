class_name PopupAd
extends UiBody
## 바탕화면에 뜨는 창. 광고창이 띄우는 광고 팝업 말고도 시계 알람마다 여러 종류가 뜬다 (kind).
## 공중에 둥둥 떠서 시야를 가리고, 던진 숫자와 총알을 막아 버린다. 집으면 그때부터 중력을 받는다.
## 부수면(창 겹치기, 내려찍기에 깔림, 베기, 광고창에 던지기, 앱) 그 창의 부품이 떨어진다 (part.gd).
## X나 체크박스로 얌전히 닫으면 부품이 안 나온다. 휴지통에 넣어도 안 나온다.
## 그림은 window_art.gd. 종류마다 하는 짓:
##   ad        광고: X는 가짜일 때가 많다(누르면 하나 더 뜸). 진짜 닫기는 "오늘 하루 보지 않기". 부서지면 광고 수익이 날아가 광고창이 깎인다
##   install   설치 중: 다 차면 광고를 하나 더 깔고 닫힌다
##   error     경고: 몇 초마다 "!"를 쏜다 (맞는 조합 없이 빌드해도 뜬다)
##   mixer     볼륨 믹서
##   explorer  새 폴더: 크고 무겁다
##   notify    알림 센터: 몇 초마다 알림 카드가 화면 끝에서 내 키 높이로 미끄러져 온다 (뛰어넘거나 막는다)
##   cookie    쿠키 동의: 마우스를 졸졸 따라온다. "모두 허용"을 누르면 닫히긴 하는데 맞춤 광고가 두 개 뜬다. "거부"는 도망간다
##   hang      응답 없음: 아주 무겁고 굼뜨게 끌린다. 끌면 잔상이 남는다. X는 두 번 눌러야 닫힌다. 그 무게로 다른 창을 찍기 좋다
##   battery   배터리 부족: 떠 있는 동안 화면이 어두워진다
##   antivirus 백신 검사: 몇 초마다 초록 줄이 화면을 훑으며 바닥에 둔 부품·앱·노란 숫자를 "치료"(삭제)한다
##   webcam    카메라 켜짐: 나를 따라 찍다가 찰칵. 사이에 창이나 체력바가 없으면 맞는다
##   wifi      연결 끊김: 떠 있는 동안 앱을 빌드할 수 없다
##   taskmgr   작업 관리자 (튼튼): 세 번 쳐야 부서진다. 몇 초마다 쥐고 있는 검이나 만든 앱을 강제 종료한다. 희귀 부품(강제 종료)
##   registry  레지스트리 편집기 (튼튼): 네 번. 몇 초마다 값을 고친다 (중력, 광고창 체력, 팝업). 희귀 부품(레지스트리 키)
##   jackpot   진짜 당첨 (알람 이벤트): 마우스를 피해 도망간다. 잡으면 부품이 쏟아진다. 금방 사라진다

const Art := preload("res://scripts/window_art.gd")
const SZ := Vector2(112, 52)     # 광고 크기 (다른 창은 KINDS 크기)
const TEXTS := ["무료 쿠폰 도착", "님 당첨!!", "지금 클릭", "1+1 마감 임박", "앱에서 보기", "알림 허용 ▶", "회원님만 특가", "오늘만 이 가격"]
const SKIP_RECT := Rect2(-52, 12, 104, 11)   # □ 오늘 하루 보지 않기
const MAX_POPUPS := 6
const KINDS := {
	"ad": {"title": "광고", "size": Vector2(112, 52), "parts": ["strip", "x"]},
	"install": {"title": "설치 중", "size": Vector2(112, 52), "parts": ["ring", "check"]},
	"error": {"title": "경고", "size": Vector2(100, 48), "parts": ["warn", "x"]},
	"mixer": {"title": "볼륨 믹서", "size": Vector2(104, 54), "parts": ["slider", "x"]},
	"explorer": {"title": "새 폴더 (4)", "size": Vector2(116, 60), "parts": ["folder", "scroll"]},
	"notify": {"title": "알림 센터", "size": Vector2(108, 56), "parts": ["bell", "x"]},
	"cookie": {"title": "쿠키 동의", "size": Vector2(124, 54), "parts": ["cookie", "cursor"]},
	"hang": {"title": "메모 (응답 없음)", "size": Vector2(118, 58), "parts": ["hourglass", "cursor"]},
	"battery": {"title": "배터리 부족", "size": Vector2(104, 50), "parts": ["battery", "plug"]},
	"antivirus": {"title": "백신 검사", "size": Vector2(116, 56), "parts": ["shield", "check"]},
	"webcam": {"title": "카메라 켜짐", "size": Vector2(100, 62), "parts": ["camera", "x"]},
	"wifi": {"title": "연결 끊김", "size": Vector2(104, 52), "parts": ["wifi", "ring"]},
	"taskmgr": {"title": "작업 관리자", "size": Vector2(128, 72), "parts": ["kill", "x"], "hp": 3},
	"registry": {"title": "레지스트리 편집기", "size": Vector2(136, 76), "parts": ["key", "folder"], "hp": 4},
	"jackpot": {"title": "진짜 당첨", "size": Vector2(100, 48), "parts": []},
}
const TIER1 := ["ad", "install", "error", "mixer", "explorer", "notify", "cookie", "hang"]
const TIER2 := ["battery", "antivirus", "webcam", "wifi"]
const ELITES := ["taskmgr", "registry"]
const INSTALL_TIME := 20.0
const ERROR_SHOT := 4.5
const TASKMGR_EVERY := 7.0
const NOTIFY_EVERY := 5.5
const SCAN_EVERY := 9.0
const SCAN_SPEED := 420.0     # 백신 초록 줄이 화면을 훑는 빠르기
const CAM_EVERY := 7.0
const CAM_TRACK := 2.2
const CAM_DMG := 10
const REG_EVERY := 8.0
const REG_EDITS := ["gravity", "boss_hp", "popups"]
const JACKPOT_TIME := 9.0
const FLING_SPEED := 560.0    # 전체 선택으로 광고창에 날아가는 빠르기
const ERR_TEXTS := ["알 수 없는 오류", "응답하지 않음", "0x0000999", "메모리 부족"]
const REJECT_SPOTS := [Vector2(34, 6), Vector2(-48, 15), Vector2(40, -14)]

var kind := "ad"
var msg := ""
var bob := 0.0
var floating := true
var open_k := 0.0
var fake_x := true
var checked := 0.0
var crushed := false
var hp := 1
var max_hp := 1
var hurt_cd := 0.0
var hurt_flash := 0.0
var t := 0.0                 # 뜬 뒤 지난 시간
var shot_t := ERROR_SHOT
var atk_t := TASKMGR_EVERY   # 작업 관리자·레지스트리·알림 센터 다음 행동까지
var beam_to = null           # 작업 관리자가 강제 종료한 곳 (잠깐 빨간 선)
var beam_t := 0.0
var selected_t := 0.0        # 전체 선택(Ctrl+A)으로 파랗게 선택됨
var scan_t := 5.0            # 백신: 다음 검사까지
var scan_x := -1.0           # 백신: 지금 훑는 줄 x (음수면 안 훑는 중)
var cam_t := CAM_EVERY * 0.6
var cam_track := 0.0         # 카메라: 따라 찍는 중 남은 시간
var ghosts: Array = []       # 응답 없음: 끌 때 남는 잔상 [위치, 각도, 남은 시간]
var ghost_cd := 0.0
var x_clicks := 0
var reg_edit := ""           # 레지스트리: 곧 고칠 값
var notif_n := 3
var battery := 15.0
var reject_i := 0
var reject_cd := 0.0


func _ready() -> void:
	var info: Dictionary = KINDS.get(kind, KINDS["ad"])
	var sz: Vector2 = info["size"]
	setup(sz, Game.L_SOLID, _mass(), 0.2)
	add_to_group("popup")
	gravity_scale = 0.0
	linear_damp = 3.0
	angular_damp = 4.0
	boss_damage = 30 if kind == "hang" else 20
	boss_stagger = 20.0
	priority = 1
	z_index = 7
	color_main = title_color()
	hp = int(info.get("hp", 1))
	max_hp = hp
	if kind == "hang":
		hold_speed = 280.0
	if msg == "":
		msg = TEXTS.pick_random() if kind == "ad" else ERR_TEXTS.pick_random()
	bob = randf() * TAU
	fake_x = kind == "ad" and randf() < 0.65
	shot_t = ERROR_SHOT * randf_range(0.6, 1.0)
	match kind:
		"notify": atk_t = NOTIFY_EVERY * randf_range(0.5, 0.8)
		"registry": atk_t = REG_EVERY * 0.75
	if not floating:
		_fall()


func _mass() -> float:
	match kind:
		"hang": return 3.0
		"registry": return 2.0
		"explorer", "taskmgr": return 1.6
	return 1.2


func title() -> String:
	return KINDS.get(kind, KINDS["ad"])["title"]


func is_elite() -> bool:
	return ELITES.has(kind)


func title_color() -> Color:
	match kind:
		"install": return Game.BLUE
		"error": return Game.RED
		"mixer": return Game.GREEN
		"explorer": return Game.ACCENT
		"taskmgr": return Game.LINE
		"notify": return Color(0.72, 0.6, 1.0)
		"cookie": return Part.BROWN
		"hang": return Color(0.7, 0.7, 0.76)
		"battery": return Color(1.0, 0.55, 0.25)
		"antivirus": return Part.TEAL
		"webcam": return Color(0.95, 0.45, 0.4)
		"wifi": return Game.DIM
		"registry": return Color(0.36, 0.42, 0.8)
		"jackpot": return Game.ACCENT if int(Game.now * 6.0) % 2 == 0 else Game.TEXT
	return Game.PINK


func x_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 15.0, -size.y * 0.5 + 1.0, 13, 11)


## 쿠키 동의 "모두 허용" / "거부"
func accept_rect() -> Rect2:
	return Rect2(-40, 5, 58, 13)


func reject_rect() -> Rect2:
	return Rect2(REJECT_SPOTS[reject_i] - Vector2(11, 6), Vector2(22, 12))


func _physics_process(delta: float) -> void:
	super(delta)
	if is_queued_for_deletion():
		return
	t += delta
	open_k = minf(1.0, open_k + delta * 4.5)
	hurt_cd = maxf(0.0, hurt_cd - delta)
	hurt_flash = maxf(0.0, hurt_flash - delta)
	beam_t = maxf(0.0, beam_t - delta)
	selected_t = maxf(0.0, selected_t - delta)
	reject_cd = maxf(0.0, reject_cd - delta)
	_update_ghosts(delta)
	if checked > 0.0:
		checked -= delta
		if checked <= 0.0:
			close()
			return
	if floating and not held:
		bob += delta
		linear_velocity.y += sin(bob * 2.0) * 6.0 * delta * 10.0
		angular_velocity = -rotation * 3.0
		if Game.state == Game.State.PLAYING:
			match kind:
				"cookie": _follow_mouse(delta)
				"jackpot": _flee_mouse(delta)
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
		"notify":
			atk_t -= delta
			if atk_t <= 0.0:
				atk_t = NOTIFY_EVERY
				_toast()
		"battery":
			battery = maxf(1.0, battery - delta * 0.5)
		"antivirus":
			_update_scan(delta)
		"webcam":
			_update_cam(delta)
		"registry":
			atk_t -= delta
			if atk_t <= 0.9 and reg_edit == "":
				reg_edit = REG_EDITS.pick_random()
				Sfx.play("blip", -4.0, 0.6)
			if atk_t <= 0.0:
				atk_t = REG_EVERY
				_reg_apply()
		"jackpot":
			if t >= JACKPOT_TIME:
				_jackpot_gone()
		"cookie":
			if reject_cd <= 0.0 and is_instance_valid(Game.hand) and to_local(Game.hand.mouse).distance_to(reject_rect().get_center()) < 16.0:
				# "거부"는 도망간다
				reject_i = (reject_i + 1) % REJECT_SPOTS.size()
				reject_cd = 0.25
				Sfx.play("blip", -8.0, 1.5)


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
## 광고는 광고 수익이 날아가서 광고창이 깎인다. 튼튼한 창은 여러 번 쳐야 부서진다 (force면 한 번에)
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
			Game.fx.float_text(global_position + Vector2(0, -size.y * 0.5 - 6.0), "%d/%d" % [hp, max_hp], Game.LINE)
			Game.fx.debris(global_position, Game.LINE, 5, 120.0)
		return
	crushed = true
	Game.stats.crushed += 1
	_revenue_hit(label)
	Game.hitstop(0.05, 0.05)
	if Game.fx:
		Game.fx.shake(3.0 if mass < 2.0 else 5.0, Vector2.DOWN)
	_break_fx()
	Game.add_combo(global_position)
	_drop_parts(-1 if drop else 1)
	shatter(18)


## 깨질 때 창이 큰 조각 네 개로 쪼개져 날아간다
func _break_fx() -> void:
	if Game.fx:
		Game.fx.shards(global_position, size, global_rotation, title_color())


## 이 창의 부품을 떨어뜨린다. n = 몇 개만 (음수면 전부)
func _drop_parts(n := -1) -> void:
	if Game.main == null:
		return
	var list: Array = KINDS.get(kind, KINDS["ad"])["parts"].duplicate()
	if kind == "ad" and randf() < 0.4:
		list.append("check")
	if is_elite():
		list.append(Part.random_common())
	if kind == "jackpot":
		for i in 3:
			list.append(Part.random_common())
		list.append(Part.RARE.pick_random())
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
	if x_rect().grow(3.0).has_point(lp) or (kind == "ad" and SKIP_RECT.has_point(lp)):
		return true
	return kind == "cookie" and (accept_rect().has_point(lp) or reject_rect().has_point(lp))


func press(point: Vector2, button: int) -> int:
	var lp := to_local(point)
	if button == MOUSE_BUTTON_LEFT and kind == "ad" and SKIP_RECT.has_point(lp):
		if checked <= 0.0:
			checked = 0.18   # 체크 표시가 잠깐 보이고 닫힌다
			Sfx.play("click")
		return 1
	if button == MOUSE_BUTTON_LEFT and kind == "cookie":
		if accept_rect().has_point(lp):
			_accept_cookies()
			return 1
		if reject_rect().has_point(lp):
			Sfx.play("click")
			close()
			return 1
	if button == MOUSE_BUTTON_LEFT and x_rect().grow(3.0).has_point(lp):
		if fake_x and Game.admin_t <= 0.0:
			_fake_x()
		elif kind == "hang" and x_clicks == 0:
			# 응답 없는 창은 X를 눌러도 한 번은 안 닫힌다
			x_clicks += 1
			hurt_flash = 0.2
			Sfx.play("blip", -4.0, 0.6)
			if Game.fx:
				Game.fx.float_text(to_global(x_rect().get_center()) + Vector2(0, -10), "응답 없음", Game.DIM)
		else:
			close()
		return 1
	if button == MOUSE_BUTTON_LEFT and kind == "jackpot" and not crushed:
		_jackpot_win()
		return 1
	var r := super(point, button)
	if r == 2:
		Sfx.play("grab" if kind != "hang" else "drop", 0.0, 1.0 if kind != "hang" else 0.7)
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
	_break_fx()
	Game.add_combo(global_position)
	_drop_parts()
	shatter(16)


## 전체 선택(Ctrl+A): 파랗게 선택됐다가 광고창으로 날아간다
func select_and_fling(delay: float) -> void:
	selected_t = delay + 0.3
	get_tree().create_timer(delay, false).timeout.connect(_fling_at_boss)


func _fling_at_boss() -> void:
	if crushed or held or not is_inside_tree():
		return
	var b = Game.boss
	var to: Vector2 = b.global_position if is_instance_valid(b) and b.is_open() else Vector2(global_position.x, -40.0)
	if floating:
		_fall()
	sleeping = false
	# 중력에 처지는 만큼 위를 겨눈다 (포물선). 두 번 고쳐 잡으면 충분히 맞는다
	var g: float = PhysicsServer2D.area_get_param(get_world_2d().space, PhysicsServer2D.AREA_PARAM_GRAVITY) * gravity_scale
	var aim := to
	for i in 2:
		var v := (aim - global_position).normalized() * FLING_SPEED
		var ft := absf(to.x - global_position.x) / maxf(absf(v.x), 60.0)
		aim = to - Vector2(0, 0.5 * g * ft * ft)
	linear_velocity = (aim - global_position).normalized() * FLING_SPEED
	thrown_at = Game.now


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


## 알림 센터: 화면 끝(나와 먼 쪽)에서 내 키 높이로 알림 카드가 미끄러져 온다
func _toast() -> void:
	var p = Game.player
	if not is_instance_valid(p) or open_k < 1.0:
		return
	var from_right: bool = p.global_position.x < Game.W * 0.5
	var b := Bullet.new()
	b.size = Vector2(38, 11)
	b.label = "새 알림"
	b.dmg = randi_range(6, 9)
	b.life = 5.0
	b.position = Vector2(Game.W - 24.0 if from_right else 24.0, p.global_position.y + 2.0)
	Game.main.spawn(b)
	b.linear_velocity = Vector2(-150.0 if from_right else 150.0, 0.0)
	notif_n += 1
	Sfx.play("jingle", -8.0, 1.6)


## 백신: 몇 초마다 초록 줄이 왼쪽에서 오른쪽으로 화면을 훑는다
func _update_scan(delta: float) -> void:
	if scan_x < 0.0:
		scan_t -= delta
		if scan_t <= 0.0:
			scan_x = 0.0
			Sfx.play("blip", -4.0, 0.8)
			if Game.fx:
				Game.fx.float_text(global_position + Vector2(0, -size.y * 0.5 - 8.0), "검사 시작", Part.TEAL)
		return
	var x0 := scan_x
	scan_x += SCAN_SPEED * delta
	for g in ["part", "app", "ad_strip", "mine"]:
		for o in get_tree().get_nodes_in_group(g):
			if not is_instance_valid(o) or o.is_queued_for_deletion() or o.get("held") or o.get("docked"):
				continue
			if g == "app" and (o.get("deployed") or o.get("stuck_to") != null):
				continue
			var ox: float = o.global_position.x
			if ox >= x0 - 2.0 and ox < scan_x + 2.0:
				if Game.fx:
					Game.fx.float_text(o.global_position + Vector2(0, -12), "치료됨", Part.TEAL)
					Game.fx.burst(o.global_position, Part.TEAL, 6, 70.0)
				Sfx.play("pop", -8.0, 1.3)
				o.queue_free()
	if scan_x > Game.W + 4.0:
		scan_x = -1.0
		scan_t = SCAN_EVERY


## 카메라: 따라 찍다가 찰칵. 사이에 막는 게 없으면 맞는다
func _update_cam(delta: float) -> void:
	if cam_track > 0.0:
		cam_track -= delta
		if cam_track <= 0.0:
			_cam_snap()
		return
	cam_t -= delta
	if cam_t <= 0.0 and open_k >= 1.0:
		cam_t = CAM_EVERY
		cam_track = CAM_TRACK
		Sfx.play("blip", -6.0, 1.2)


func _cam_snap() -> void:
	var p = Game.player
	if not is_instance_valid(p):
		return
	Sfx.play("click", 0.0, 0.7)
	var q := PhysicsRayQueryParameters2D.create(global_position, p.global_position, Game.L_SOLID, [get_rid()])
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		if Game.fx:
			Game.fx.flash(Color(1, 1, 1), 0.25)
			Game.fx.float_text(p.global_position + Vector2(0, -30), "찰칵", Game.TEXT)
		p.hurt(CAM_DMG, global_position)
	elif Game.fx:
		Game.fx.float_text(hit.position + Vector2(0, -10), "가려짐", Game.DIM)
		Game.fx.burst(hit.position, Game.TEXT, 8, 90.0)


## 레지스트리: 값을 하나 고친다
func _reg_apply() -> void:
	var e := reg_edit
	reg_edit = ""
	hurt_flash = 0.15
	Sfx.play("error", -4.0, 0.7)
	match e:
		"gravity":
			if Game.events:
				Game.events.low_gravity(5.0)
			if Game.fx:
				Game.fx.float_text(global_position + Vector2(0, -size.y * 0.5 - 8.0), "중력 = 0.1", Game.BLUE)
		"boss_hp":
			var b = Game.boss
			if is_instance_valid(b) and b.is_open():
				b.heal(40)
			if Game.fx:
				Game.fx.float_text(global_position + Vector2(0, -size.y * 0.5 - 8.0), "광고 체력 +40", Game.RED)
		"popups":
			for i in 2:
				Game.main.spawn_popup(global_position + Vector2(randf_range(-40.0, 40.0), 0), Vector2(randf_range(-140.0, 140.0), -120.0), "ad")
			if Game.fx:
				Game.fx.float_text(global_position + Vector2(0, -size.y * 0.5 - 8.0), "팝업 = 허용", Game.PINK)


## 쿠키 동의: 마우스를 졸졸 따라온다 (마우스가 창 위에 있으면 멈춤)
func _follow_mouse(_delta: float) -> void:
	if not is_instance_valid(Game.hand):
		return
	var m: Vector2 = Game.hand.mouse
	if rect().grow(6.0).has_point(to_local(m)):
		linear_velocity = linear_velocity.lerp(Vector2.ZERO, 0.2)
		return
	var target := Vector2(clampf(m.x, size.x * 0.5, Game.W - size.x * 0.5), clampf(m.y - 52.0, 40.0, Game.floor_y - 60.0))
	var want := (target - global_position).limit_length(1.0) * 70.0
	if (target - global_position).length() > 8.0:
		want = (target - global_position).normalized() * 70.0
	linear_velocity = linear_velocity.lerp(want, 0.06)


func _accept_cookies() -> void:
	Sfx.play("click")
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -20), "맞춤 광고 허용됨", Part.BROWN)
	for i in 2:
		Game.main.spawn_popup(global_position + Vector2(-30.0 + i * 60.0, -10.0), Vector2(randf_range(-120.0, 120.0), -140.0), "ad", true)
	close()


## 진짜 당첨: 마우스를 피해 다닌다
func _flee_mouse(delta: float) -> void:
	if not is_instance_valid(Game.hand):
		return
	var d: Vector2 = global_position - Game.hand.mouse
	if d.length() < 80.0:
		linear_velocity += d.normalized() * 900.0 * delta
	linear_velocity = linear_velocity.limit_length(240.0)
	# 화면 밖으로는 안 나간다
	var hx := size.x * 0.5
	if global_position.x < hx + 4.0:
		linear_velocity.x = absf(linear_velocity.x) + 20.0
	elif global_position.x > Game.W - hx - 4.0:
		linear_velocity.x = -absf(linear_velocity.x) - 20.0
	if global_position.y < 40.0:
		linear_velocity.y = absf(linear_velocity.y) + 20.0
	elif global_position.y > Game.floor_y - 50.0:
		linear_velocity.y = -absf(linear_velocity.y) - 20.0


func _jackpot_win() -> void:
	Sfx.play("fanfare", -2.0, 1.3)
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -26), "당첨!", Game.ACCENT, true)
		Game.fx.burst(global_position, Game.ACCENT, 24, 220.0, 3.0)
	crush("", true, true)


func _jackpot_gone() -> void:
	crushed = true
	if Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -20), "기회 종료", Game.DIM)
	close()


## 응답 없음: 끌리는 동안 지나온 자리에 창 잔상이 남는다
func _update_ghosts(delta: float) -> void:
	for g in ghosts:
		g[2] -= delta
	ghosts = ghosts.filter(func(g): return g[2] > 0.0)
	if kind != "hang":
		return
	ghost_cd -= delta
	if (held or linear_velocity.length() > 140.0) and ghost_cd <= 0.0:
		ghost_cd = 0.05
		ghosts.append([global_position, global_rotation, 1.0])
		if ghosts.size() > 12:
			ghosts.pop_front()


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
	var inv := global_transform.affine_inverse()
	# 화면 기준으로 그리는 것들 (잔상, 백신 줄, 카메라 조준, 강제 종료 선)
	if not ghosts.is_empty():
		for g in ghosts:
			draw_set_transform_matrix(inv * Transform2D(g[1], g[0]))
			var a: float = g[2] * 0.5
			Px.frame(self, rect(), Color(Game.LINE, a), Color(0.12, 0.09, 0.18, a * 0.9), 2.0, Vector2.ZERO)
			draw_rect(Rect2(rect().position + Vector2(2, 2), Vector2(size.x - 4.0, 11)), Color(title_color(), a))
	if scan_x >= 0.0 or (kind == "webcam" and cam_track > 0.0) or beam_t > 0.0:
		draw_set_transform_matrix(inv)
		Art.screen_layer(self)
	draw_set_transform(Vector2.ZERO)
	if open_k < 1.0:
		var k := Px.pop_scale(open_k)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var r := rect()
	var line := Game.LINE if hurt_flash <= 0.0 else Game.RED
	if selected_t > 0.0:
		line = Game.BLUE
	Px.frame(self, r, line, Color(0.12, 0.09, 0.18, 0.97), 2.0, shadow_off(4.0))
	var tb := Rect2(r.position + Vector2(2, 2), Vector2(size.x - 4.0, 11))
	var tc := title_color()
	var warn_soon := (kind == "taskmgr" and atk_t < 0.9) or (kind == "registry" and reg_edit != "")
	if warn_soon and int(Game.now * 10.0) % 2 == 0:
		tc = Game.RED
	draw_rect(tb, tc)
	var dark := tc.get_luminance() < 0.45
	Px.text(self, tb.position + Vector2(3, 0), title(), 10, Game.TEXT if dark else Game.BG, Game.font_small)
	var xr := x_rect()
	Px.notched(self, xr, 1.0, Game.LINE)
	Px.text_center(self, xr.get_center() + Vector2(0, -1), "×", 10, Game.BG, Game.font_small)
	Art.body(self)
	if selected_t > 0.0:
		draw_rect(r, Color(Game.BLUE, 0.25))
		Px.dashed(self, r.grow(2.0), Game.BLUE, 2.0)
	if open_k < 1.0:
		draw_set_transform(Vector2.ZERO)
