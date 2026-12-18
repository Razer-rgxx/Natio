class_name AdStrip
extends UiBody
## 박살 난 팝업에서 떨어진 분홍 제목 띠 ("광고" 글자가 박힌 부분).
## 집어서 사람한테 갖다 대면 손에 쥐어지고, 잠깐 동안 검이 된다 (player.gd grip_blade).
## 던져서 사람한테 맞혀도 된다. 그냥 두면 잠시 뒤 사라진다.

const SZ := Vector2(44, 11)
const GRIP_DIST := 15.0   # 사람 몸 한가운데에서 띠까지 이만큼 가까우면 쥔다

var cut_l: Array = []   # 부러진 양 끝 모양: 줄마다 뜯겨 나간 폭 (그림만)
var cut_r: Array = []


func _ready() -> void:
	setup(SZ, Game.L_SMALL, 0.4, 0.3)
	add_to_group("ad_strip")
	life = Game.STRIP_LIFE
	priority = 2   # 떨어지는 데미지 숫자(3)가 먼저 잡히게
	z_index = 6
	color_main = Game.PINK
	gravity_scale = 0.9
	hold_speed = 1300.0
	for i in int(SZ.y):
		cut_l.append(randi_range(0, 3))
		cut_r.append(randi_range(0, 4))


func press(point: Vector2, button: int) -> int:
	var r := super(point, button)
	if r == 2:
		life = Game.STRIP_LIFE
		Sfx.play("grab", 0.0, 1.2)
	return r


func _physics_process(delta: float) -> void:
	super(delta)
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
		p.grip_blade(global_position)
		queue_free()


## 띠(선분)에서 그 점까지 거리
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
	var r := rect()
	var sh := shadow_off(2.0)
	for pass_i in 2:
		for y in cut_l.size():
			var x0: float = r.position.x + cut_l[y]
			var x1: float = r.end.x - cut_r[y]
			var row := Rect2(x0, r.position.y + y, x1 - x0, 1)
			if pass_i == 0:
				draw_rect(Rect2(row.position + sh, row.size), Px.SHADOW)
			else:
				draw_rect(row, Game.PINK if y > 0 else Game.PINK.lightened(0.35))
	Px.text(self, r.position + Vector2(6, 0), "광고", 10, Game.BG, Game.font_small)
