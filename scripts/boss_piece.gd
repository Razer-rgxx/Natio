class_name BossPiece
extends UiBody
## 광고 체력바에서 찢겨 나온 토막. 손에서 놓은 뒤 광고창에 닿으면 도로 붙어서 광고가 회복된다. 멀리 버리자.

var value := 25


static func make(v: int) -> BossPiece:
	var p := BossPiece.new()
	p.value = v
	return p


func _ready() -> void:
	setup(Vector2(18, 8), Game.L_SMALL, 0.5, 0.3)
	life = 8.0
	priority = 2
	z_index = 5
	color_main = Game.RED
	gravity_scale = 0.8
	hold_speed = 1100.0


func reattach(_boss) -> void:
	if held or Game.state != Game.State.PLAYING or not is_inside_tree():
		return
	Game.boss_hp = mini(Game.BOSS_HP, Game.boss_hp + value)
	Game.say("다시 붙여 주셔서 감사합니다 ^^")
	Sfx.play("snap")
	if Game.fx:
		Game.fx.burst(global_position, Game.RED, 8, 80.0)
		Game.fx.float_text(global_position + Vector2(0, -10), "+%d" % value, Game.RED)
	queue_free()


func _draw() -> void:
	var r := rect()
	Px.frame(self, r, Game.LINE, Game.RED, 1.0, shadow_off(1.0))
	draw_rect(Rect2(r.position.x + 1.0, r.position.y + 1.0, r.size.x - 2.0, 1), Color(1, 1, 1, 0.35))
