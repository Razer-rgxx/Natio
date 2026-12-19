class_name Builder
extends Node2D
## 작업 표시줄 오른쪽 "앱 만들기" 칸. 부품을 칸 위에 놓거나 칸 쪽으로 던지면 들어간다 (3칸).
## 두 개 이상 넣고 "빌드"를 누르면 조합표(recipes.gd)대로 앱이 튀어나와 그대로 손에 쥐어진다.
## 아직 못 찾은 조합은 이름 대신 "???". 맞는 조합이 없으면 부품이 도로 튀어나오고 경고창이 하나 뜬다.
## 넣어 둔 칸을 누르면 그 부품을 다시 꺼내 든다.
## "연결 끊김" 창이 떠 있으면 오프라인이라 빌드가 안 된다.

const X0 := 404.0
const SLOT := 17.0
const SLOTS := 3
const LABEL_W := 50.0
const BTN_W := 38.0
const W := LABEL_W + SLOTS * (SLOT + 3.0) + BTN_W + 6.0

var slots: Array = []        # 넣은 부품 종류
var area: Area2D
var slot_flash := [0.0, 0.0, 0.0]
var built_t := 0.0
var fail_t := 0.0


func _ready() -> void:
	z_index = -5
	area = Area2D.new()
	area.collision_layer = Game.L_POINTER
	area.collision_mask = 0
	area.monitoring = false
	area.set_meta("press_target", self)
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(W, 21)
	cs.shape = rs
	area.add_child(cs)
	add_child(area)
	area.position = tray_rect().get_center()


func _fy() -> float:
	return Game.floor_y + roundf(Game.floor_bump)


func tray_rect() -> Rect2:
	return Rect2(X0, _fy() + 3.0, W, 19.0)


func slot_rect(i: int) -> Rect2:
	return Rect2(X0 + LABEL_W + i * (SLOT + 3.0), _fy() + 4.0, SLOT, SLOT)


func build_rect() -> Rect2:
	return Rect2(X0 + LABEL_W + SLOTS * (SLOT + 3.0) + 2.0, _fy() + 5.0, BTN_W, 15.0)


## 부품이 이 안에 오면 칸에 들어간다 (작업 표시줄 바로 위 공간까지)
func drop_rect() -> Rect2:
	return Rect2(X0 - 8.0, _fy() - 44.0, W + 16.0, 70.0)


## 연결 끊김 창이 떠 있다
func offline() -> bool:
	for p in get_tree().get_nodes_in_group("popup"):
		if is_instance_valid(p) and p.kind == "wifi" and not p.crushed:
			return true
	return false


func has_room() -> bool:
	return slots.size() < SLOTS


func next_slot_center() -> Vector2:
	return slot_rect(mini(slots.size(), SLOTS - 1)).get_center()


func _physics_process(delta: float) -> void:
	area.position = tray_rect().get_center()
	for i in SLOTS:
		slot_flash[i] = maxf(0.0, slot_flash[i] - delta)
	built_t = maxf(0.0, built_t - delta)
	fail_t = maxf(0.0, fail_t - delta)


func _process(_delta: float) -> void:
	queue_redraw()


# --- 넣기 / 빼기 ---

func take(p: Part) -> bool:
	if not is_instance_valid(p) or p.is_queued_for_deletion():
		return false
	if not has_room() or Game.state != Game.State.PLAYING:
		# 꽉 찼다: 튕겨 낸다
		p.last_touch = -10.0
		p.linear_velocity = Vector2(randf_range(-90.0, 90.0), -260.0)
		if Game.fx:
			Game.fx.float_text(Vector2(tray_rect().get_center().x, _fy() - 24.0), "칸이 꽉 참", Game.DIM)
		Sfx.play("blip", -6.0, 0.7)
		fail_t = 0.3
		return false
	var i := slots.size()
	slots.append(p.kind)
	slot_flash[i] = 0.35
	Game.stats.slotted += 1
	Sfx.play("snap", -4.0, 1.35)
	if Game.fx:
		Game.fx.burst(slot_rect(i).get_center(), Part.color_of(p.kind), 6, 70.0)
	if is_instance_valid(Game.hand):
		Game.hand.let_go(p)
	p.queue_free()
	if slots.size() >= 2:
		Game.show_hint("build", self, "lmb", build_rect().get_center() + Vector2(0, -20), func(): return Game.stats.builds > 0, func(): return slots.size() >= 2)
	return true


## i번 칸 부품을 꺼낸다 (작업 표시줄 바로 위에 놓인다)
func eject(i: int) -> Part:
	if i < 0 or i >= slots.size():
		return null
	var k: String = slots[i]
	slots.remove_at(i)
	var p := Part.make(k, Vector2(slot_rect(i).get_center().x, _fy() - 8.0), Vector2(0, -60))
	p.fresh = 0.0
	Game.main.spawn(p)
	Sfx.play("pop", -6.0, 1.3)
	return p


# --- 빌드 ---

## 미리 보기 글자: 찾은 앱이면 이름, 아니면 ???
func preview() -> String:
	if slots.size() < 2:
		return ""
	var m := Recipes.find(slots)
	if m.is_empty() or not Game.dex.has(m["recipe"]["id"]):
		return "→ ???"
	return "→ " + str(m["recipe"]["name"]) + (" +" if m["power"] > 1.0 else "")


## 빌드. 만든 앱을 돌려준다 (실패면 null)
func build():
	if slots.size() < 2:
		fail_t = 0.4
		Sfx.play("blip", -4.0, 0.7)
		if Game.fx:
			Game.fx.float_text(Vector2(build_rect().get_center().x, _fy() - 20.0), "부품 두 개부터", Game.DIM)
		return null
	if offline():
		fail_t = 0.5
		Sfx.play("error", -4.0, 0.8)
		if Game.fx:
			Game.fx.float_text(Vector2(build_rect().get_center().x, _fy() - 20.0), "인터넷 연결 없음", Game.RED)
		return null
	var at := Vector2(slot_rect(1).get_center().x, _fy() - 12.0)
	var m := Recipes.find(slots)
	if m.is_empty():
		# 모르는 조합: 부품은 도로 튀어나오고, 경고창이 하나 뜬다
		for k in slots:
			var p := Part.make(k, at + Vector2(randf_range(-10.0, 10.0), 0), Vector2(randf_range(-120.0, 120.0), randf_range(-300.0, -200.0)))
			Game.main.spawn(p)
		slots.clear()
		fail_t = 0.6
		Sfx.play("error", -2.0)
		if Game.fx:
			Game.fx.float_text(at + Vector2(0, -24), "알 수 없는 앱", Game.RED)
		Game.main.spawn_popup(Vector2(at.x - 30.0, at.y - 70.0), Vector2(randf_range(-60.0, 20.0), -100.0), "error")
		Game.stats.fails += 1
		return null
	var r: Dictionary = m["recipe"]
	var power: float = m["power"]
	slots.clear()
	var item := Recipes.make(r["id"], power)
	item.position = at
	Game.main.spawn(item)
	item.linear_velocity = Vector2(0, -160)
	Game.stats.builds += 1
	built_t = 0.5
	var label := str(r["name"]) + (" +" if power > 1.0 else "")
	if Game.discover(r["id"]):
		Sfx.play("fanfare", -4.0, 1.2)
		Game.say("새 앱 발견: %s" % label)
		if Game.fx:
			Game.fx.float_text(at + Vector2(0, -40), "새 앱!", Game.ACCENT, true)
			Game.fx.float_text(at + Vector2(0, -22), label, Game.TEXT)
	else:
		Sfx.play("ready", -2.0, 1.1)
		if Game.fx:
			Game.fx.float_text(at + Vector2(0, -24), label, Game.TEXT)
	if Game.fx:
		Game.fx.burst(at, Game.ACCENT, 12, 150.0)
	return item


# --- 손 ---

func is_button_at(point: Vector2) -> bool:
	if build_rect().grow(1.0).has_point(point):
		return true
	for i in slots.size():
		if slot_rect(i).has_point(point):
			return true
	return false


func press(point: Vector2, button: int) -> int:
	if button != MOUSE_BUTTON_LEFT or Game.state != Game.State.PLAYING:
		return 1
	if build_rect().grow(1.0).has_point(point):
		var item = build()
		if item != null and is_instance_valid(Game.hand):
			Game.hand.hold(item, item.global_position)
		return 1
	for i in slots.size():
		if slot_rect(i).has_point(point):
			var p := eject(i)
			if p != null and is_instance_valid(Game.hand):
				Game.hand.hold(p, p.global_position)
			return 1
	return 1


# --- 그리기 ---

func _draw() -> void:
	var fy := _fy()
	var tr := tray_rect()
	var blink := int(Game.now * 6.0) % 2 == 0
	var h = Game.hand.holding if is_instance_valid(Game.hand) else null
	var carrying: bool = h != null and is_instance_valid(h) and h is Part
	var ink := Color(0.05, 0.04, 0.09)
	if carrying and has_room():
		Px.notched(self, tr.grow(1.0), 1.0, Game.ACCENT if blink else Color(Game.ACCENT, 0.4))
	elif fail_t > 0.0:
		Px.notched(self, tr.grow(1.0), 1.0, Game.RED)
	Px.notched(self, tr, 1.0, Color(0.08, 0.07, 0.13))
	draw_rect(Rect2(tr.position + Vector2(1, 0), Vector2(tr.size.x - 2, 1)), Color(0, 0, 0, 0.45))
	Px.text(self, Vector2(X0 + 5.0, fy + 7.0), "앱 만들기", 10, Game.TEXT if carrying else Game.DIM, Game.font_small)
	for i in SLOTS:
		var r := slot_rect(i)
		draw_rect(r, ink)
		draw_rect(r.grow(-1.0), Color(0.15, 0.13, 0.22) if slot_flash[i] <= 0.0 else Color(Game.ACCENT, 0.5))
		draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, 1)), Color(0, 0, 0, 0.35))
		if i < slots.size():
			Part.draw_art(self, slots[i], r.get_center(), true, Game.now)
		elif i == slots.size() and carrying and blink:
			Px.dashed(self, r.grow(-2.0), Color(Game.ACCENT, 0.7), 2.0)
	var br := build_rect()
	var off := offline()
	var can_build := slots.size() >= 2 and not off
	var bg := Game.ACCENT if can_build else Color(0.13, 0.11, 0.19)
	if built_t > 0.0:
		bg = Game.TEXT
	Px.notched(self, br, 1.0, bg)
	if can_build:
		draw_rect(Rect2(br.position + Vector2(1, br.size.y - 2), Vector2(br.size.x - 2, 1)), Color(0, 0, 0, 0.3))
	if off:
		Px.text_center(self, br.get_center() + Vector2(0, -1), "오프라인", 10, Game.RED if blink else Color(Game.RED, 0.6), Game.font_small)
	else:
		Px.text_center(self, br.get_center() + Vector2(0, -1), "빌드", 10, Game.BG if can_build or built_t > 0.0 else Game.DIM, Game.font_small)
	# 미리 보기: 작업 표시줄 바로 위
	var pv := preview()
	if pv != "":
		var known := pv != "→ ???"
		var ts := Px.text_size(pv, 10, Game.font_small)
		Px.text_outline(self, Vector2(roundf(tr.get_center().x - ts.x * 0.5), fy - 14.0), pv, 10, Game.ACCENT if known else Game.DIM, Game.font_small, Vector2(1, 1))
