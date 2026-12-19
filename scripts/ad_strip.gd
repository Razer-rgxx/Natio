class_name AdStrip
extends UiBody
## 박살 난 팝업에서 뜯겨 나온 조각: × 버튼이 달린 분홍 제목 띠. 생김새가 곧 검이다 (blade_art.gd).
## 집어서 사람한테 갖다 대면 손에 쥐어지고, 잠깐 동안 검이 된다 (player.gd grip_blade).
## 던져서 사람한테 맞혀도 된다. 사라지지 않고 바닥이나 팝업 틈에 남아 반짝인다 (화면에 최대 MAX개, 넘치면 오래된 것부터 부스러짐).
## 한 조각은 두 번 쥘 수 있다: 처음 3초가 끝나면 칼끝 이가 빠진 채 도로 떨어지고, 두 번째 3초가 끝나면 뚝 부러진다.

const SZ := Vector2(40, 9)
const GRIP_DIST := 15.0   # 사람 몸 한가운데에서 조각까지 이만큼 가까우면 쥔다
const MAX := 4
const SPARKLE := 1.2      # 떨어지고 나서 반짝이는 시간
const GLINT_EVERY := 2.6  # 그 뒤로 이따금 칼날을 따라 빛이 한 번 지나간다

var uses := 2             # 남은 쥘 수 있는 횟수
var serial := 0           # 생긴 순서 (넘치면 작은 것부터 부스러진다)
static var _next_serial := 0
var sparkle := SPARKLE
var glint := 0.0


func _ready() -> void:
	setup(SZ, Game.L_SMALL, 0.4, 0.3)
	add_to_group("ad_strip")
	priority = 2   # 떨어지는 데미지 숫자(3)가 먼저 잡히게
	z_index = 6
	color_main = Game.PINK
	gravity_scale = 0.9
	hold_speed = 1300.0
	glint = randf() * GLINT_EVERY
	_next_serial += 1
	serial = _next_serial
	var all := get_tree().get_nodes_in_group("ad_strip").filter(func(o): return o != self and not o.is_queued_for_deletion() and not o.held)
	all.sort_custom(func(a, b): return a.serial < b.serial)
	while all.size() >= MAX:
		all.pop_front().vanish()


func chipped() -> bool:
	return uses < 2


func press(point: Vector2, button: int) -> int:
	var r := super(point, button)
	if r == 2:
		Sfx.play("grab", 0.0, 1.2)
	return r


func _physics_process(delta: float) -> void:
	super(delta)
	sparkle = maxf(0.0, sparkle - delta)
	glint += delta
	if glint > GLINT_EVERY:
		glint = 0.0
	if is_queued_for_deletion() or Game.state != Game.State.PLAYING:
		return
	var p = Game.player
	if not is_instance_valid(p):
		return
	# 손에 들고 있거나 방금 던진 것만 (바닥에 떨어진 걸 지나가다 줍지는 않는다)
	if not held and Game.now - last_touch > 1.0:
		return
	if _dist_to(p.global_position) < GRIP_DIST:
		if held and is_instance_valid(Game.hand):
			Game.hand.let_go(self)
		p.grip_blade(global_position, uses - 1)
		queue_free()


## 조각(선분)에서 그 점까지 거리
func _dist_to(pt: Vector2) -> float:
	var a := to_global(Vector2(-SZ.x * 0.5, 0))
	var b := to_global(Vector2(SZ.x * 0.5, 0))
	return Geometry2D.get_closest_point_to_segment(pt, a, b).distance_to(pt)


func _draw() -> void:
	# 들고 있으면 사람 쪽으로 점선 (갖다 대라는 뜻)
	if held and is_instance_valid(Game.player):
		var to := to_local(Game.player.global_position)
		var d := to.length()
		if d > GRIP_DIST:
			var dir := to / d
			var k := 10.0
			while k < d - 8.0:
				draw_rect(Rect2((dir * k).round() - Vector2(1, 1), Vector2(2, 2)), Color(Game.PINK, 0.6))
				k += 6.0
	var t := BladeArt.tex(chipped())
	var o := -Vector2(t.get_width(), t.get_height()) * 0.5
	draw_texture(t, o + shadow_off(2.0), Px.SHADOW)
	draw_texture(t, o)
	# 칼날을 따라 지나가는 빛 (날 위쪽 두 줄만)
	var blade_x0 := o.x + 15.0
	var blade_x1 := o.x + 15.0 + BladeArt.reach(chipped()) - 12.0
	var pass_k := -1.0
	if sparkle > 0.0:
		pass_k = fmod((SPARKLE - sparkle) * 2.5, 1.0)
	elif glint < 0.3:
		pass_k = glint / 0.3
	if pass_k >= 0.0:
		var gx := roundf(lerpf(blade_x0, blade_x1, pass_k))
		draw_rect(Rect2(gx, o.y + 4.0, 2, 1), Color(1, 1, 1, 0.95))
		draw_rect(Rect2(gx - 1.0, o.y + 5.0, 2, 1), Color(1, 1, 1, 0.7))
	# 막 떨어졌을 땐 십자 별 두 개가 깜빡인다
	if sparkle > 0.0 and int(sparkle * 10.0) % 2 == 0:
		for sp in [Vector2(blade_x1 - 2.0, o.y + 1.0), Vector2(o.x + 8.0, o.y + 12.0)]:
			draw_rect(Rect2(sp + Vector2(-1, 0), Vector2(3, 1)), Game.TEXT)
			draw_rect(Rect2(sp + Vector2(0, -1), Vector2(1, 3)), Game.TEXT)
