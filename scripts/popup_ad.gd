class_name PopupAd
extends UiBody
## 광고창이 띄우는 작은 팝업 (시계 알람으로도 뜬다). 공중에 둥둥 떠서 시야를 가리고, 던진 숫자와 총알을 막아 버린다.
## X는 가짜일 때가 많다: 누르면 팝업이 하나 더 생긴다. 진짜로 닫히는 건 아래 "오늘 하루 보지 않기".
## 집어서 방패로 쓰거나 광고창에 던지면 들어간다. 한 번 잡으면 그때부터는 중력을 받는다.
## 창 겹치기: 다른 창(체력바, 팝업, 일시정지 창 ...)으로 세게 찍으면 박살 나고, 광고 수익이 날아가서 광고창이 깎인다.
## 박살 나면 분홍 제목 띠 한 토막이 떨어진다 (ad_strip.gd: 사람한테 갖다 대면 3초짜리 검).
## 휴지통 아이콘에 던져 넣어도 지워진다(같이 깎인다). 광고창 내려찍기에 깔려도 박살 난다.

const SZ := Vector2(112, 52)
const TEXTS := ["무료 쿠폰 도착", "님 당첨!!", "지금 클릭", "1+1 마감 임박", "앱에서 보기", "알림 허용 ▶", "회원님만 특가", "오늘만 이 가격"]
const X_RECT := Rect2(41, -25, 13, 11)
const SKIP_RECT := Rect2(-52, 12, 104, 11)   # □ 오늘 하루 보지 않기
const MAX_POPUPS := 6

var msg := ""
var bob := 0.0
var floating := true
var open_k := 0.0
var fake_x := true
var checked := 0.0
var crushed := false


func _ready() -> void:
	setup(SZ, Game.L_SOLID, 1.2, 0.2)
	add_to_group("popup")
	gravity_scale = 0.0
	linear_damp = 3.0
	angular_damp = 4.0
	boss_damage = 20
	boss_stagger = 20.0
	priority = 1
	z_index = 7
	color_main = Game.PINK
	msg = TEXTS.pick_random()
	bob = randf() * TAU
	fake_x = randf() < 0.65
	if not floating:
		_fall()


func _physics_process(delta: float) -> void:
	super(delta)
	open_k = minf(1.0, open_k + delta * 4.5)
	if checked > 0.0:
		checked -= delta
		if checked <= 0.0:
			close()
			return
	if floating and not held:
		bob += delta
		linear_velocity.y += sin(bob * 2.0) * 6.0 * delta * 10.0
		angular_velocity = -rotation * 3.0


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
	crush("광고 박살")
	# 팝업으로 팝업을 찍으면 둘 다 깨진다
	if b is PopupAd and not b.crushed:
		b.crush("")


## 박살 (창 겹치기, 내려찍기에 깔림). 광고 수익이 날아가서 광고창이 깎인다.
## 분홍 제목 띠가 한 토막 떨어진다: 사람한테 갖다 대면 잠깐 검이 된다 (조각 검으로 벤 팝업은 산산조각이라 안 남는다)
func crush(label: String, drop_strip := true) -> void:
	if crushed:
		return
	crushed = true
	Game.stats.crushed += 1
	_revenue_hit(label)
	Game.hitstop(0.05, 0.05)
	if Game.fx:
		Game.fx.shake(3.0, Vector2.DOWN)
	if drop_strip and Game.main:
		var s := AdStrip.new()
		s.position = to_global(Vector2(0, -SZ.y * 0.5 + 7.0))
		s.rotation = rotation
		s.linear_velocity = Vector2(randf_range(-60, 60), -170)
		s.angular_velocity = randf_range(-6, 6)
		Game.main.spawn.call_deferred(s)
	shatter(18)


## 휴지통에 들어갔다
func trash(bin: Vector2) -> void:
	if crushed:
		return
	crushed = true
	Game.stats.trashed += 1
	_revenue_hit("휴지통으로 이동")
	Sfx.play("crunch", -4.0, 1.2)
	if Game.fx:
		Game.fx.burst(bin, Game.PINK, 10, 90.0)
	queue_free()


func _revenue_hit(label: String) -> void:
	var b = Game.boss
	if label != "" and Game.fx:
		Game.fx.float_text(global_position + Vector2(0, -22), label, Game.PINK)
	if is_instance_valid(b) and b.is_open():
		b.take_hit(Game.CRUSH_DMG, global_position, 8.0)


func is_button_at(point: Vector2) -> bool:
	var lp := to_local(point)
	return X_RECT.grow(3.0).has_point(lp) or SKIP_RECT.has_point(lp)


func press(point: Vector2, button: int) -> int:
	var lp := to_local(point)
	if button == MOUSE_BUTTON_LEFT and SKIP_RECT.has_point(lp):
		if checked <= 0.0:
			checked = 0.18   # 체크 표시가 잠깐 보이고 닫힌다
			Sfx.play("click")
		return 1
	if button == MOUSE_BUTTON_LEFT and X_RECT.grow(3.0).has_point(lp):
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
		Game.fx.float_text(to_global(X_RECT.get_center()) + Vector2(0, -8), "ㅋ", Game.PINK)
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
		Game.fx.burst(global_position, Game.PINK, 6, 90.0)
		Game.fx.debris(global_position, Game.PINK, 8, 120.0)
	queue_free()


func _after_boss_hit(_boss) -> void:
	shatter(16)


func _draw() -> void:
	if open_k < 1.0:
		var k := Px.pop_scale(open_k)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var r := rect()
	Px.frame(self, r, Game.LINE, Color(0.12, 0.09, 0.18, 0.97), 2.0, shadow_off(4.0))
	var tb := Rect2(r.position + Vector2(2, 2), Vector2(SZ.x - 4.0, 11))
	draw_rect(tb, Game.PINK)
	Px.text(self, tb.position + Vector2(3, 0), "광고", 10, Game.BG, Game.font_small)
	Px.notched(self, X_RECT, 1.0, Game.LINE)
	Px.text_center(self, X_RECT.get_center() + Vector2(0, -1), "×", 10, Game.BG, Game.font_small)
	var blink := int(Game.now * 4.0 + bob) % 2 == 0
	Px.text_center(self, Vector2(0, -3), msg, 10, Game.ACCENT if blink else Game.TEXT, Game.font_small)
	# 진짜 닫기는 여기 (작고 흐리게)
	var box := Rect2(SKIP_RECT.position + Vector2(2, 2), Vector2(7, 7))
	draw_rect(box, Game.DIM)
	draw_rect(box.grow(-1.0), Color(0.12, 0.09, 0.18))
	if checked > 0.0:
		draw_rect(Rect2(box.position + Vector2(2, 2), Vector2(3, 3)), Game.ACCENT)
	Px.text(self, SKIP_RECT.position + Vector2(12, 0), "오늘 하루 보지 않기", 10, Game.DIM, Game.font_small)
	if open_k < 1.0:
		draw_set_transform(Vector2.ZERO)
