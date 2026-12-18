class_name PopupAd
extends UiBody
## 광고창이 띄우는 작은 팝업 (시계 알람으로도 뜬다). 공중에 둥둥 떠서 시야를 가리고, 던진 숫자와 총알을 막아 버린다.
## X는 가짜일 때가 많다: 누르면 팝업이 하나 더 생긴다. 진짜로 닫히는 건 아래 "오늘 하루 보지 않기".
## 집어서 방패로 쓰거나 광고창에 던지면 들어간다. 한 번 잡으면 그때부터는 중력을 받는다.

const SZ := Vector2(112, 52)
const TEXTS := ["무료 쿠폰 도착", "님 당첨!!", "지금 클릭", "1+1 마감 임박", "앱에서 보기", "알림 허용 ▶", "회원님만 특가", "오늘만 이 가격"]
const X_RECT := Rect2(43, -24, 10, 9)
const SKIP_RECT := Rect2(-52, 12, 104, 11)   # □ 오늘 하루 보지 않기
const MAX_POPUPS := 6

var msg := ""
var bob := 0.0
var floating := true
var open_k := 0.0
var fake_x := true
var checked := 0.0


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


func _physics_process(delta: float) -> void:
	super(delta)
	open_k = minf(1.0, open_k + delta * 6.0)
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
		floating = false
		gravity_scale = 0.8
		linear_damp = 0.1
		angular_damp = 1.0


func is_button_at(point: Vector2) -> bool:
	var lp := to_local(point)
	return X_RECT.grow(2.0).has_point(lp) or SKIP_RECT.has_point(lp)


func press(point: Vector2, button: int) -> int:
	var lp := to_local(point)
	if button == MOUSE_BUTTON_LEFT and SKIP_RECT.has_point(lp):
		if checked <= 0.0:
			checked = 0.18   # 체크 표시가 잠깐 보이고 닫힌다
			Sfx.play("click")
		return 1
	if button == MOUSE_BUTTON_LEFT and X_RECT.grow(2.0).has_point(lp):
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
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(open_k, open_k))
	var r := rect()
	Px.frame(self, r, Game.LINE, Color(0.12, 0.09, 0.18, 0.97), 2.0, shadow_off(3.0))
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
