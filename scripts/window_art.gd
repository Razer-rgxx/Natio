extends RefCounted
## 창 종류별 본문 그림 (popup_ad.gd의 _draw가 부른다). 좌표는 창 한가운데 기준.
## screen_layer는 화면 기준 좌표로 그리는 것들 (백신 줄, 카메라 조준, 강제 종료 선).

const INK := Color(0.05, 0.04, 0.09)
const BODY := Color(0.12, 0.09, 0.18)


static func body(w: PopupAd) -> void:
	match w.kind:
		"ad": _ad(w)
		"install": _install(w)
		"error": _error(w)
		"mixer": _mixer(w)
		"explorer": _explorer(w)
		"taskmgr": _taskmgr(w)
		"notify": _notify(w)
		"cookie": _cookie(w)
		"hang": _hang(w)
		"battery": _battery(w)
		"antivirus": _antivirus(w)
		"webcam": _webcam(w)
		"wifi": _wifi(w)
		"registry": _registry(w)
		"jackpot": _jackpot(w)


## 화면 기준 (부른 쪽이 창 변환을 되돌려 놓는다)
static func screen_layer(w: PopupAd) -> void:
	if w.scan_x >= 0.0:
		var x := roundf(w.scan_x)
		var fy: float = Game.floor_y
		w.draw_rect(Rect2(x - 6.0, 0, 12, fy), Color(Part.TEAL, 0.12))
		w.draw_rect(Rect2(x - 2.0, 0, 4, fy), Color(Part.TEAL, 0.45))
		w.draw_rect(Rect2(x, 0, 1, fy), Game.TEXT)
		var y := 0.0
		while y < fy:
			if int(y / 6.0 + Game.now * 20.0) % 3 == 0:
				w.draw_rect(Rect2(x - 8.0, y, 3, 2), Part.TEAL)
			y += 6.0
	if w.kind == "webcam" and w.cam_track > 0.0 and is_instance_valid(Game.player):
		var p: Vector2 = Game.player.global_position.round()
		var k: float = w.cam_track / PopupAd.CAM_TRACK
		var half := Vector2(13, 17) + Vector2(10, 10) * k
		var on := int(Game.now * 8.0) % 2 == 0 or w.cam_track < 0.5
		var col := Game.RED if on else Color(Game.RED, 0.5)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var c := p + Vector2(half.x * sx, half.y * sy)
				w.draw_rect(Rect2(c - Vector2(0 if sx < 0 else 5, 0 if sy < 0 else 1), Vector2(6, 2)), col)
				w.draw_rect(Rect2(c - Vector2(0 if sx < 0 else 1, 0 if sy < 0 else 5), Vector2(2, 6)), col)
		Px.text_outline(w, p + Vector2(-half.x, -half.y - 14.0), "얼굴 인식 중", 10, Game.RED, Game.font_small, Vector2(1, 1))
	if w.beam_t > 0.0 and w.beam_to != null:
		var from := w.global_position
		var to: Vector2 = w.beam_to
		var n := int(from.distance_to(to) / 5.0)
		for i in n:
			if i % 2 == 0:
				w.draw_rect(Rect2(from.lerp(to, float(i) / n).round() - Vector2(1, 1), Vector2(2, 2)), Color(Game.RED, w.beam_t / 0.35))


static func _top(w: PopupAd) -> float:
	return -w.size.y * 0.5 + 15.0


static func _button(w: PopupAd, r: Rect2, label: String, col: Color, txt := Game.BG) -> void:
	Px.notched(w, r, 1.0, col)
	w.draw_rect(Rect2(r.position + Vector2(1, r.size.y - 2), Vector2(r.size.x - 2, 1)), Color(0, 0, 0, 0.3))
	Px.text_center(w, r.get_center() + Vector2(0, -1), label, 10, txt, Game.font_small)


# --- 원래 있던 창 ---

static func _ad(w: PopupAd) -> void:
	var blink := int(Game.now * 4.0 + w.bob) % 2 == 0
	Px.text_center(w, Vector2(0, -3), w.msg, 10, Game.ACCENT if blink else Game.TEXT, Game.font_small)
	# 진짜 닫기는 여기 (작고 흐리게)
	var box := Rect2(PopupAd.SKIP_RECT.position + Vector2(2, 2), Vector2(7, 7))
	w.draw_rect(box, Game.DIM)
	w.draw_rect(box.grow(-1.0), BODY)
	if w.checked > 0.0:
		w.draw_rect(Rect2(box.position + Vector2(2, 2), Vector2(3, 3)), Game.ACCENT)
	Px.text(w, PopupAd.SKIP_RECT.position + Vector2(12, 0), "오늘 하루 보지 않기", 10, Game.DIM, Game.font_small)


static func _install(w: PopupAd) -> void:
	var pct := clampi(int(w.t / PopupAd.INSTALL_TIME * 100.0), 0, 99)
	Part.draw_art(w, "ring", Vector2(-40, -4), false, Game.now)
	Px.text(w, Vector2(-30, -11), "설치 중... %d%%" % pct, 10, Game.TEXT, Game.font_small)
	var bar := Rect2(-30, 2, 78, 5)
	w.draw_rect(bar, Color(0, 0, 0, 0.5))
	w.draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2((bar.size.x - 2) * pct / 100.0, 3)), Game.BLUE)
	Part.draw_art(w, "check", Vector2(-44, 15), true)
	Px.text(w, Vector2(-36, 9), "제휴 앱도 설치", 10, Game.DIM, Game.font_small)


static func _error(w: PopupAd) -> void:
	Part.draw_art(w, "warn", Vector2(-32, 0))
	Px.text(w, Vector2(-20, -10), w.msg, 10, Game.TEXT, Game.font_small)
	var hot := w.shot_t < 0.8 and int(Game.now * 10.0) % 2 == 0
	_button(w, Rect2(4, 6, 36, 12), "확인", Game.RED if hot else Game.LINE)


static func _mixer(w: PopupAd) -> void:
	var rows := [["광고.exe", 1.0], ["방문자", 0.18]]
	for i in rows.size():
		var y := -8.0 + i * 16.0
		Px.text(w, Vector2(-48, y - 6.0), rows[i][0], 10, Game.DIM, Game.font_small)
		var tr := Rect2(6, y, 38, 3)
		w.draw_rect(tr, Color(0.25, 0.22, 0.32))
		var k: float = rows[i][1]
		w.draw_rect(Rect2(tr.position, Vector2(tr.size.x * k, 3)), Game.GREEN if i == 1 else Game.RED)
		w.draw_rect(Rect2(tr.position + Vector2(tr.size.x * k - 2.0, -2), Vector2(4, 7)), Game.LINE)


static func _explorer(w: PopupAd) -> void:
	# 폴더 세 개 + 이름, 아래 줄은 스크롤해야 보이는 척 반쯤
	var names := ["새 폴더", "진짜", "최종"]
	for i in 3:
		var c := Vector2(-42 + i * 34, -9)
		Part.draw_art(w, "folder", c)
		Px.text_center(w, c + Vector2(0, 11), names[i], 10, Color(Game.TEXT, 0.6), Game.font_small)
		Part.draw_art(w, "folder", c + Vector2(0, 26))
	w.draw_rect(Rect2(-w.size.x * 0.5 + 2.0, w.size.y * 0.5 - 6.0, w.size.x - 18.0, 4.0), BODY)
	Part.draw_art(w, "scroll", Vector2(w.size.x * 0.5 - 7.0, 6), true)


static func _taskmgr(w: PopupAd) -> void:
	var y0 := _top(w)
	Px.text(w, Vector2(-58, y0), "이름", 10, Game.DIM, Game.font_small)
	Px.text(w, Vector2(30, y0), "CPU", 10, Game.DIM, Game.font_small)
	var rows := [["광고.exe", "99%"], ["체력바.exe", "1%"], ["방문자.exe", "12%"]]
	var sel := int(Game.now * 1.5) % rows.size()
	for i in rows.size():
		var y := y0 + 11.0 + i * 10.0
		if i == sel:
			w.draw_rect(Rect2(-60, y + 1.0, w.size.x - 8.0, 10), Color(Game.BLUE, 0.35))
		Px.text(w, Vector2(-58, y), rows[i][0], 10, Game.TEXT, Game.font_small)
		Px.text(w, Vector2(30, y), rows[i][1], 10, Game.RED if i == 0 else Game.TEXT, Game.font_small)
	_button(w, Rect2(2, w.size.y * 0.5 - 15.0, 58, 12), "작업 끝내기", Game.RED if w.atk_t < 0.9 else Game.LINE)
	_pips(w, Vector2(-60, w.size.y * 0.5 - 10.0))


## 튼튼한 창의 남은 내구 칸
static func _pips(w: PopupAd, at: Vector2) -> void:
	for i in w.max_hp:
		w.draw_rect(Rect2(at + Vector2(i * 7, 0), Vector2(5, 4)), Game.GREEN if i < w.hp else Color(0, 0, 0, 0.4))


# --- 새 창 ---

static func _notify(w: PopupAd) -> void:
	var shake := Vector2.ZERO
	if w.atk_t < 0.6 and int(Game.now * 20.0) % 2 == 0:
		shake = Vector2(1, 0)
	Part.draw_art(w, "bell", Vector2(-38, 2) + shake, false, Game.now)
	# 빨간 숫자 딱지
	var badge := Rect2(-33, -9, 11, 9)
	Px.notched(w, badge, 1.0, Game.RED)
	Px.text_center(w, badge.get_center() + Vector2(0, -1), str(mini(w.notif_n, 99)), 10, Game.TEXT, Game.font_small)
	var lines := ["새 알림 %d" % w.notif_n, "놓친 혜택", "지금 확인 ▶"]
	for i in lines.size():
		var y := -13.0 + i * 11.0
		w.draw_rect(Rect2(-24, y + 2.0, 74, 9), Color(1, 1, 1, 0.05 if i > 0 else 0.1))
		Px.text(w, Vector2(-21, y), lines[i], 10, Game.TEXT if i == 0 else Game.DIM, Game.font_small)


static func _cookie(w: PopupAd) -> void:
	Part.draw_art(w, "cookie", Vector2(-48, -6))
	Px.text(w, Vector2(-38, -13), "쿠키를 허용할까요?", 10, Game.TEXT, Game.font_small)
	var hot := int(Game.now * 3.0) % 2 == 0
	_button(w, w.accept_rect(), "모두 허용", Game.ACCENT if hot else Game.ACCENT.darkened(0.15))
	var rr := w.reject_rect()
	Px.text_center(w, rr.get_center() + Vector2(0, -1), "거부", 10, Game.DIM, Game.font_small)
	w.draw_rect(Rect2(rr.position.x + 2.0, rr.end.y - 2.0, rr.size.x - 4.0, 1), Color(Game.DIM, 0.6))


static func _hang(w: PopupAd) -> void:
	# 글 줄 몇 개 + 모래시계, 위에 뿌옇게
	var y0 := _top(w)
	for i in 4:
		var lw: float = [70.0, 88.0, 54.0, 80.0][i]
		w.draw_rect(Rect2(-52, y0 + 3.0 + i * 9.0, lw, 3), Color(Game.TEXT, 0.35))
	w.draw_rect(Rect2(-w.size.x * 0.5 + 2.0, y0 - 1.0, w.size.x - 4.0, w.size.y - 16.0), Color(1, 1, 1, 0.16))
	Part.draw_art(w, "hourglass", Vector2(24, 8), false, Game.now)
	Part.draw_art(w, "cursor", Vector2(34, 14), false, Game.now)


static func _battery(w: PopupAd) -> void:
	var pct: float = w.battery
	var r := Rect2(-46, -9, 30, 16)
	Px.notched(w, r.grow(1.0), 1.0, INK)
	Px.notched(w, r, 1.0, Game.LINE)
	w.draw_rect(r.grow(-2.0), INK)
	w.draw_rect(Rect2(r.end.x, r.position.y + 5.0, 3, 6), Game.LINE)
	var low := int(Game.now * 3.0) % 2 == 0
	var fill := maxf(2.0, (r.size.x - 6.0) * pct / 100.0 * 4.0)
	w.draw_rect(Rect2(r.position + Vector2(3, 3), Vector2(minf(fill, r.size.x - 6.0), r.size.y - 6.0)), Game.RED if low else Game.RED.darkened(0.3))
	Px.text(w, Vector2(-8, -13), "배터리 %d%%" % ceili(pct), 10, Game.TEXT, Game.font_small)
	Px.text(w, Vector2(-8, -2), "화면 어둡게", 10, Game.DIM, Game.font_small)
	Part.draw_art(w, "plug", Vector2(-31, 16), true)
	Px.text(w, Vector2(-8, 9), "충전기 연결", 10, Color(1.0, 0.55, 0.25), Game.font_small)


static func _antivirus(w: PopupAd) -> void:
	Part.draw_art(w, "shield", Vector2(-44, -1))
	var scanning: bool = w.scan_x >= 0.0
	Px.text(w, Vector2(-30, -13), "검사 중!!" if scanning else "실시간 검사", 10, Part.TEAL if scanning else Game.TEXT, Game.font_small)
	var bar := Rect2(-30, 0, 80, 5)
	w.draw_rect(bar, Color(0, 0, 0, 0.5))
	var k := (w.scan_x / Game.W) if scanning else 1.0 - w.scan_t / PopupAd.SCAN_EVERY
	w.draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2((bar.size.x - 2.0) * clampf(k, 0.0, 1.0), 3)), Part.TEAL)
	Px.text(w, Vector2(-30, 6), "위협: 부품·앱", 10, Game.RED if scanning else Game.DIM, Game.font_small)


static func _webcam(w: PopupAd) -> void:
	var feed := Rect2(-46, -16, 92, 34)
	w.draw_rect(feed, Color(0.05, 0.06, 0.1))
	for y in range(int(feed.position.y), int(feed.end.y), 3):
		w.draw_rect(Rect2(feed.position.x, y, feed.size.x, 1), Color(1, 1, 1, 0.04))
	# 화면 속 내 얼굴 (선택 박스 머리 + 청록 눈)
	var c := Vector2(0, 0)
	var head := Rect2(c + Vector2(-8, -9), Vector2(16, 13))
	Px.dashed(w, head, Color(0.66, 0.68, 0.92), 2.0)
	var blink := int(Game.now * 2.0) % 5 != 0
	if blink:
		w.draw_rect(Rect2(c + Vector2(-4, -4), Vector2(2, 3)), Color(0.35, 0.95, 1.0))
		w.draw_rect(Rect2(c + Vector2(2, -4), Vector2(2, 3)), Color(0.35, 0.95, 1.0))
	w.draw_rect(Rect2(c + Vector2(-10, 5), Vector2(20, 12)), Color(0.26, 0.28, 0.4))
	if w.cam_track > 0.0:
		Px.dashed(w, head.grow(4.0), Game.RED, 2.0)
	var rec := int(Game.now * 2.0) % 2 == 0
	if rec:
		w.draw_rect(Rect2(feed.position + Vector2(4, 4), Vector2(4, 4)), Game.RED)
	Px.text(w, feed.position + Vector2(11, 0), "REC", 10, Game.RED, Game.font_small)
	Px.text(w, Vector2(-46, 18), "얼굴 인식 중" if w.cam_track > 0.0 else "카메라 켜짐", 10, Game.RED if w.cam_track > 0.0 else Game.DIM, Game.font_small)


static func _wifi(w: PopupAd) -> void:
	var c := Vector2(-34, 10)
	var lit := int(Game.now * 3.0) % 4
	for i in 3:
		var rad := 6.0 + i * 6.0
		var n := int(rad * 1.6)
		for j in n + 1:
			var a := lerpf(-PI * 0.75, -PI * 0.25, float(j) / n)
			var p := (c + Vector2.from_angle(a) * rad).round()
			w.draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), Game.BLUE if i < lit else Color(Game.DIM, 0.35))
	w.draw_rect(Rect2(c - Vector2(1, 2), Vector2(3, 3)), Game.BLUE)
	# 끊김 ×
	for k in 5:
		w.draw_rect(Rect2(c + Vector2(6 + k, -2 + k), Vector2(1, 1)), Game.RED)
		w.draw_rect(Rect2(c + Vector2(10 - k, -2 + k), Vector2(1, 1)), Game.RED)
	Px.text(w, Vector2(-14, -13), "연결 끊김", 10, Game.TEXT, Game.font_small)
	var dots := ".".repeat(1 + int(Game.now * 3.0) % 3)
	Px.text(w, Vector2(-14, -2), "재연결 중" + dots, 10, Game.DIM, Game.font_small)
	Px.text(w, Vector2(-14, 9), "빌드 안 됨", 10, Game.RED, Game.font_small)


static func _registry(w: PopupAd) -> void:
	var y0 := _top(w)
	# 왼쪽: 키 나무
	w.draw_rect(Rect2(-66, y0, 1, w.size.y - 24.0), Color(Game.LINE, 0.15))
	var tree := ["HKEY_광고", " ├ 설정", " └ 광고.exe"]
	for i in tree.size():
		Px.text(w, Vector2(-63, y0 + i * 10.0), tree[i], 10, Game.TEXT if i == 2 else Game.DIM, Game.font_small)
	w.draw_rect(Rect2(0, y0, 1, w.size.y - 24.0), Color(Game.LINE, 0.2))
	# 오른쪽: 값 (곧 고칠 값이 빨갛게 깜빡인다)
	var rows := [["boss_hp", "체력  999"], ["gravity", "중력  1.0"], ["popups", "팝업  차단"]]
	var blink := int(Game.now * 10.0) % 2 == 0
	for i in rows.size():
		var y := y0 + i * 11.0
		var hot: bool = w.reg_edit == rows[i][0]
		if hot:
			w.draw_rect(Rect2(2, y + 1.0, 62, 10), Color(Game.RED, 0.45 if blink else 0.2))
		Px.text(w, Vector2(5, y), rows[i][1], 10, Game.TEXT if hot else Game.DIM, Game.font_small)
	Part.draw_art(w, "key", Vector2(-48, w.size.y * 0.5 - 16.0), false, Game.now)
	_pips(w, Vector2(-63, w.size.y * 0.5 - 8.0))


static func _jackpot(w: PopupAd) -> void:
	var blink := int(Game.now * 6.0) % 2 == 0
	Px.text_center(w, Vector2(0, -3), "진짜 당첨!!", 10, Game.ACCENT if blink else Game.TEXT, Game.font_small)
	Px.text_center(w, Vector2(0, 8), "(이번엔 진짜)", 10, Game.DIM, Game.font_small)
	var k := 1.0 - clampf(w.t / PopupAd.JACKPOT_TIME, 0.0, 1.0)
	w.draw_rect(Rect2(-44, 17, 88, 3), Color(0, 0, 0, 0.5))
	w.draw_rect(Rect2(-44, 17, 88.0 * k, 3), Game.ACCENT)
	# 반짝이
	for i in 4:
		var a := Game.now * 2.0 + i * TAU / 4.0
		var p := (Vector2(cos(a) * (w.size.x * 0.5 + 4.0), sin(a) * (w.size.y * 0.5 + 4.0))).round()
		w.draw_rect(Rect2(p + Vector2(-1, 0), Vector2(3, 1)), Game.ACCENT)
		w.draw_rect(Rect2(p + Vector2(0, -1), Vector2(1, 3)), Game.ACCENT)
