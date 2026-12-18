class_name HpBar
extends UiBody
## 내 체력바. 체력 1 = 길이 1픽셀. 왼쪽 위에 붙어 있다가 마우스로 떼어서 방패로 쓴다.
## 막으면 막은 데미지의 절반만큼 오른쪽 끝이 잘려 나가고 (체력도 그만큼 줄어든다),
## 잘린 조각(HpPiece)을 주워 체력바에 갖다 대면 도로 붙는다.
## 다칠수록 짧아지니까 방패도 작아진다. 1 아래로는 안 잘린다.

const BAR_H := 12.0
const DOCK_LEFT := Vector2(22, 16)


func _ready() -> void:
	setup(_size_for(Game.hp), Game.L_SOLID, 1.4, 0.15)
	z_index = 4
	priority = 2
	return_after = 1.5
	boss_damage = 8
	boss_stagger = 12.0
	hold_speed = 1000.0
	color_main = Game.GREEN
	Game.hp_changed.connect(_on_hp_changed)
	dock_to(_dock_pos())


func _size_for(v: int) -> Vector2:
	return Vector2(maxf(v, 1) + 6.0, BAR_H)


func _dock_pos() -> Vector2:
	return DOCK_LEFT + Vector2(size.x * 0.5, 0.0)


func _on_hp_changed() -> void:
	var old := size.x
	var ns := _size_for(Game.hp)
	if is_equal_approx(ns.x, old):
		return
	set_size(ns)
	var shift := (ns.x - old) * 0.5    # 왼쪽 끝은 그대로, 오른쪽 끝만 줄고 는다
	dock = _dock_pos()
	if docked:
		global_position = dock
	elif not returning:
		global_position += Vector2(shift, 0.0).rotated(rotation)
		grab_local.x = clampf(grab_local.x - shift, -size.x * 0.5, size.x * 0.5)


## 총알·내려찍기를 막았다
func block_hit(dmg: int, at: Vector2, _kind: String) -> void:
	Game.stats.blocks += 1
	Sfx.play("block")
	if Game.fx:
		Game.fx.burst(at, Game.LINE, 6, 90.0)
	var take := mini(ceili(dmg * Game.SHIELD_CHOP), Game.hp - 1)
	if take <= 0:
		return
	var end_global := to_global(Vector2(size.x * 0.5 - take * 0.5, 0.0))
	Game.chop_hp(take)
	var piece := HpPiece.make(take)
	piece.position = end_global
	piece.rotation = rotation
	Game.main.spawn(piece)
	var away := (end_global - at).normalized()
	piece.linear_velocity = away * 130.0 + Vector2(0, -150)
	Sfx.play("chop")
	Game.hitstop(0.035, 0.05)
	if Game.fx:
		Game.fx.float_text(end_global + Vector2(0, -10), "-%d" % take, Game.GREEN)
		Game.fx.debris(end_global, Game.GREEN, 5 + take / 3, 150.0)


func _after_boss_hit(_boss) -> void:
	super(_boss)
	idle = return_after - 0.4


func _draw() -> void:
	var r := rect()
	Px.frame(self, r, Game.LINE, Color(0, 0, 0, 0.85), 2.0, shadow_off())
	var inner := r.grow(-2.0)
	var fill := Game.GREEN if Game.hp > 40 else (Game.ACCENT if Game.hp > 20 else Game.RED)
	draw_rect(inner, fill)
	# 10마다 눈금
	var i := 10
	while i < Game.hp:
		draw_rect(Rect2(inner.position.x + 1.0 + i, inner.position.y + 1.0, 1, inner.size.y - 2.0), Color(0, 0, 0, 0.35))
		i += 10
	# 공중에 떠 있는 빨간 숫자만큼 오른쪽 끝을 깜빡여서 미리 보여 준다
	var pend := 0
	for n in get_tree().get_nodes_in_group("pending"):
		pend += n.value()
	if pend > 0 and int(Game.now * 8.0) % 2 == 0:
		var w := minf(pend, inner.size.x)
		draw_rect(Rect2(inner.end.x - w, inner.position.y, w, inner.size.y), Color(1, 1, 1, 0.75))
	# 반짝이는 윗줄
	draw_rect(Rect2(inner.position.x, inner.position.y, inner.size.x, 1), Color(1, 1, 1, 0.3))
