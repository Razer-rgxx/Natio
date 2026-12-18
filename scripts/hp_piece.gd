class_name HpPiece
extends UiBody
## 체력바에서 잘려 나간 조각. 들어서 체력바에 갖다 대면 도로 붙는다 (체력 회복).
## 바닥에 그냥 두면 잠시 뒤 사라진다 (그 체력은 영영 잃는다).

var value := 5


static func make(v: int) -> HpPiece:
	var p := HpPiece.new()
	p.value = v
	return p


func _ready() -> void:
	setup(Vector2(maxf(value, 3) + 4.0, 8.0), Game.L_SMALL, 0.5, 0.3)
	life = Game.PIECE_LIFE
	priority = 2
	z_index = 5
	color_main = Game.GREEN
	gravity_scale = 0.8
	hold_speed = 1200.0


func press(point: Vector2, button: int) -> int:
	var r := super(point, button)
	if r == 2:
		life = Game.PIECE_LIFE
		Sfx.play("grab")
	return r


func _on_body_entered(b: Node) -> void:
	if not is_instance_valid(b) or not is_inside_tree():
		return
	# 손으로 만진 지 얼마 안 된 조각만 붙는다 (막다가 떨어진 조각이 저절로 붙지는 않게)
	if b is HpBar and (held or Game.now - last_touch < 3.0):
		Game.heal(value)
		Game.stats.reattached += value
		Sfx.play("snap")
		if Game.fx:
			Game.fx.burst(global_position, Game.GREEN, 8, 80.0)
			Game.fx.float_text(global_position + Vector2(0, -10), "+%d" % value, Game.GREEN)
		queue_free()


func _draw() -> void:
	var r := rect()
	Px.frame(self, r, Game.LINE, Game.GREEN, 1.0, shadow_off(1.0))
	draw_rect(Rect2(r.position.x + 1.0, r.position.y + 1.0, r.size.x - 2.0, 1), Color(1, 1, 1, 0.35))
