class_name DmgNumber
extends UiBody
## 데미지 숫자.
##   빨강(PENDING) = 아직 안 들어간 내 데미지. 바닥에 닿으면 그만큼 체력이 깎인다.
##   노랑(MINE)    = 잡거나 차서 내 것이 된 숫자. 광고창에 던지면 그 숫자만큼 들어간다.
## 세 자리부터는 무거워서 통째로 안 들리고, 누른 자리의 글자 하나만 뜯긴다 (우클릭은 언제나 뜯기).
## 두 자리 이상 숫자가 광고창에 맞으면 글자별로 쪼개져 튀어나온다 (다시 잡아 던질 수 있다).

enum { PENDING, MINE }

var text := "0"
var state := PENDING
var big := false
var fsize := 12


static func make(txt: String, st: int, is_big := false) -> DmgNumber:
	var n := DmgNumber.new()
	n.text = txt
	n.state = st
	n.big = is_big
	return n


func _ready() -> void:
	fsize = 24 if big else 12
	setup(_calc_size(), Game.L_SMALL, 0.35, 0.3)
	z_index = 6 if big else 5
	priority = 3
	_apply_state()


func value() -> int:
	return text.to_int()


func heavy() -> bool:
	return text.length() >= 3


func _calc_size() -> Vector2:
	var s := Px.text_size(text, fsize, Game.font_bold)
	return Vector2(s.x + 4.0, fsize + 2.0)


func _apply_state() -> void:
	mass = 0.3 * text.length() * (2.5 if big else 1.0)
	boss_damage = value()
	boss_stagger = minf(6.0 + value() * 0.5, 40.0)
	if state == PENDING:
		gravity_scale = 0.1 if big else 0.35
		linear_damp = 0.6 if big else 0.25
		color_main = Game.RED
		if not is_in_group("pending"):
			add_to_group("pending")
		if is_in_group("mine"):
			remove_from_group("mine")
	else:
		gravity_scale = 0.6
		linear_damp = 0.05
		color_main = Game.ACCENT
		if is_in_group("pending"):
			remove_from_group("pending")
		if not is_in_group("mine"):
			add_to_group("mine")
		if life < 0.0:
			life = 9.0
	hold_speed = 1100.0 if text.length() <= 1 else (650.0 if big else 950.0)


## 잡거나 차서 내 것이 됨
func claim() -> void:
	if state != PENDING:
		return
	state = MINE
	Game.stats.caught += 1
	_apply_state()


func press(point: Vector2, button: int) -> int:
	if button == MOUSE_BUTTON_RIGHT:
		return 1 if rip(point) else 0
	if button == MOUSE_BUTTON_LEFT:
		if heavy():
			rip(point)
			return 1
		var was_pending := state == PENDING
		claim()
		grab(point)
		Sfx.play("catch" if was_pending else "grab")
		return 2
	return 0


func _on_grab() -> void:
	life = -1.0
	visible = true
	if state == MINE:
		Game.show_hint("throw", self, "aim", Vector2.ZERO, func(): return Game.stats.hits > 0, func(): return held)


func _on_release() -> void:
	if state == MINE:
		life = 9.0


## 누른 자리의 글자 하나를 뜯어낸다. 뜯긴 글자는 노란 숫자(내 것)가 된다
func rip(point: Vector2) -> bool:
	if text.length() < 2:
		return false
	var idx := _char_at(to_local(point).x)
	var ch := text[idx]
	var gpos := to_global(_char_center(idx))
	text = text.substr(0, idx) + text.substr(idx + 1)
	set_size(_calc_size())
	_apply_state()
	var d := DmgNumber.make(ch, MINE, big)
	d.position = gpos
	Game.main.spawn(d)
	d.linear_velocity = Vector2((gpos.x - global_position.x) * 4.0 + randf_range(-40.0, 40.0), -170.0)
	Game.stats.ripped += 1
	Sfx.play("rip")
	if Game.fx:
		Game.fx.burst(gpos, Game.ACCENT, 5, 70.0)
	return true


func _char_left(i: int) -> float:
	return -size.x * 0.5 + 2.0 + Px.text_size(text.substr(0, i), fsize, Game.font_bold).x


func _char_at(lx: float) -> int:
	for i in text.length():
		if lx < _char_left(i + 1):
			return i
	return text.length() - 1


func _char_center(i: int) -> Vector2:
	return Vector2((_char_left(i) + _char_left(i + 1)) * 0.5, 0.0)


func kick(dir: Vector2) -> void:
	claim()
	sleeping = false
	linear_velocity = dir * 380.0
	thrown_at = Game.now


func _on_body_entered(b: Node) -> void:
	if not is_instance_valid(b) or not is_inside_tree():
		return
	if state == PENDING and b.is_in_group("floor"):
		_land()


## 빨간 숫자가 바닥에 닿음 = 체력이 깎인다
func _land() -> void:
	remove_from_group("pending")
	if Game.fx:
		Game.fx.burst(global_position, Game.RED, 10, 110.0)
	Game.damage_player(value(), global_position)
	queue_free()


func hit_boss(boss) -> void:
	if state != MINE or not is_armed():
		return
	disarm()
	boss.take_hit(value(), global_position, boss_stagger)
	Game.stats.hits += 1
	_split(boss)


## 광고창에 맞으면 글자별로 쪼개진다 (한 글자면 부서진다)
func _split(boss) -> void:
	if text.length() < 2:
		shatter(8)
		return
	var away: Vector2 = (global_position - boss.global_position).normalized()
	for i in text.length():
		var d := DmgNumber.make(text[i], MINE, false)
		d.position = to_global(_char_center(i))
		Game.main.spawn(d)
		d.linear_velocity = away * 120.0 + Vector2(randf_range(-90.0, 90.0), randf_range(-240.0, -150.0))
	Sfx.play("split")
	if Game.fx:
		Game.fx.burst(global_position, Game.ACCENT, 8, 120.0)
	queue_free()


func _draw() -> void:
	var col := Game.RED if state == PENDING else Game.ACCENT
	if state == PENDING and int(Game.now * 10.0) % 2 == 0:
		col = Color(1.0, 0.62, 0.55)
	var tl := Vector2(-size.x * 0.5 + 2.0, -size.y * 0.5)
	Px.text_outline(self, tl, text, fsize, col, Game.font_bold, shadow_off(1.0 if fsize <= 12 else 2.0))
	if big and heavy():
		# 무거운 숫자: 글자 사이 금 (여기를 뜯는다)
		for i in range(1, text.length()):
			var x := _char_left(i)
			draw_rect(Rect2(x - 1.0, -size.y * 0.5 + 3.0, 1, size.y - 6.0), Color(0, 0, 0, 0.7))
