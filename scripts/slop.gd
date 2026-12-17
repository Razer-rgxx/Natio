extends Area3D
## 슬롭 하나. 찻지피티가 뱉는 슬롭, 말풍선 탄막, 사람이 만든 진짜 작품(함정)까지
## 이 스크립트 하나로 처리한다. 분류는 Game.Cat, 생김새는 slop_data.gd.
##
## 흐름:
##   노골적 슬롭: 보스 입에서 발사(LAUNCH) → 떠다니며 플레이어 추격(HOVER) → 오래 살아남으면 보스가 회수(ABSORB)해서 체력 회복
##   위장 슬롭 : 경기장 가장자리에 나타남 → 진짜 작품과 똑같이 떠다님 → 오래 살아남으면 보스가 회수 (회복량 더 큼)
##   진짜 작품 : 떠다니다 시간이 지나면 조용히 사라짐(FADE). 부수면 감점
##   말풍선 탄 : 직선 비행(BULLET). 방어막으로 반사(REFLECTED)하면 보스에게 날아간다

const Fx := preload("res://scripts/fx.gd")
const SlopData := preload("res://scripts/slop_data.gd")

enum Mode { LAUNCH, HOVER, BULLET, REFLECTED, ABSORB, FADE }

const ARENA_WANDER_RADIUS := 15.0

var category: int = Game.Cat.OBVIOUS
var kind := "hand"
var mode: int = Mode.HOVER
var hp := 1.0
var radius := 1.0
var dead := false
var velocity := Vector3.ZERO
var age := 0.0
var lifetime := 14.0
var reveal_time := 0.0
var flash := 0.0
var perfect := false
var bullet_text := ""
var main_color := Color(1, 1, 1)

var start_pos := Vector3.ZERO
var launch_from := Vector3.ZERO
var launch_to := Vector3.ZERO
var launch_t := 0.0
var launch_dur := 1.2
var hover_target := Vector3.ZERO
var wander_timer := 0.0
var base_y := 2.0
var bob_phase := 0.0
var absorb_speed := 2.0

var body: Node3D
var tint_meshes: Array[MeshInstance3D] = []
var overlay: StandardMaterial3D
var text_label: Label3D
var tag_label: Label3D


# --- 생성 (add_child 전에 셋 중 하나를 호출) ---

func setup_launch(cat: int, k: String, from: Vector3, to: Vector3, dur: float) -> void:
	category = cat
	kind = k
	mode = Mode.LAUNCH
	launch_from = from
	launch_to = to
	launch_dur = dur
	start_pos = from


func setup_bullet(from: Vector3, vel: Vector3, text: String) -> void:
	category = Game.Cat.BULLET
	kind = "bullet"
	mode = Mode.BULLET
	velocity = vel
	bullet_text = text
	start_pos = from


func setup_drift(cat: int, k: String, pos: Vector3) -> void:
	category = cat
	kind = k
	mode = Mode.HOVER
	start_pos = pos


func _ready() -> void:
	add_to_group("slop")
	collision_layer = Game.LAYER_SLOP
	collision_mask = 0
	monitoring = false
	if category == Game.Cat.OBVIOUS:
		lifetime = 13.0
	elif category == Game.Cat.DISGUISED:
		lifetime = 16.0
	elif category == Game.Cat.HUMAN:
		lifetime = 18.0
	else:
		lifetime = 7.0

	body = Node3D.new()
	add_child(body)
	SlopData.build(self)
	overlay = Fx.overlay_mat()
	for m in tint_meshes:
		m.material_overlay = overlay
	# 넓적한 카드/포스터 그림자는 바닥에 검은 구멍처럼 보여서 끈다
	if kind != "hand" and kind != "bullet":
		for g in body.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var col := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	col.shape = sh
	add_child(col)

	global_position = start_pos
	base_y = launch_to.y if mode == Mode.LAUNCH else start_pos.y
	bob_phase = randf() * TAU
	hover_target = start_pos


func _physics_process(delta: float) -> void:
	if dead:
		return
	age += delta
	flash = maxf(0.0, flash - delta * 5.0)
	if reveal_time > 0.0:
		reveal_time -= delta
		if reveal_time <= 0.0 and tag_label != null:
			tag_label.visible = false

	var player = Game.player
	var playing := Game.is_playing()
	match mode:
		Mode.LAUNCH:
			_tick_launch(delta)
		Mode.HOVER:
			_tick_hover(delta, player, playing)
		Mode.BULLET:
			_tick_bullet(delta, player, playing)
		Mode.REFLECTED:
			_tick_reflected(delta)
		Mode.ABSORB:
			_tick_absorb(delta)
		Mode.FADE:
			_tick_fade(delta)
	if dead:
		return
	_face_camera()
	_update_tint()


func _tick_launch(delta: float) -> void:
	launch_t += delta / launch_dur
	var k := minf(launch_t, 1.0)
	var p := launch_from.lerp(launch_to, k)
	p.y += sin(k * PI) * 4.0
	global_position = p
	body.rotation.z = (1.0 - k) * 8.0
	if launch_t >= 1.0:
		mode = Mode.HOVER
		base_y = launch_to.y
		body.rotation.z = 0.0
		age = 0.0


func _tick_hover(delta: float, player, playing: bool) -> void:
	var pos := global_position
	var bob := sin(age * 2.0 + bob_phase) * 0.25
	if category == Game.Cat.OBVIOUS and player != null and playing:
		# 노골적 슬롭은 플레이어를 천천히 쫓아온다
		var target: Vector3 = player.chest_position()
		var to := target - pos
		to.y = 0.0
		var speed: float = 2.4 if _boss_phase() >= 2 else 1.6
		var flat_dist := to.length()
		if flat_dist > 0.05:
			pos += to.normalized() * speed * delta
		# 높이 떠 있어도 머리 위로 지나가면 맞는다 (수평 거리 + 높이 차를 따로 본다)
		if flat_dist < radius * 0.6 + 0.6 and absf(pos.y - target.y) < 1.9:
			player.take_hit("슬롭에 부딪혔다! 하트 -1")
			_pop(false)
			return
	else:
		# 위장 슬롭과 진짜 작품은 똑같이 느릿느릿 떠다닌다 (움직임으로는 구분 불가)
		wander_timer -= delta
		if wander_timer <= 0.0:
			wander_timer = randf_range(2.5, 5.0)
			var ang := randf() * TAU
			var r := sqrt(randf()) * ARENA_WANDER_RADIUS
			hover_target = Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var to := hover_target - pos
		to.y = 0.0
		if to.length() > 0.3:
			pos += to.normalized() * 1.0 * delta
	pos.y = lerpf(pos.y, base_y + bob, minf(1.0, delta * 2.0))
	global_position = pos

	# 방어막에 닿으면 반사 (진짜 작품은 그냥 통과)
	if category != Game.Cat.HUMAN and player != null and playing:
		var res: int = player.caster.shield_check(global_position)
		if res > 0:
			reflect(res == 2)
			return

	if age > lifetime:
		if category == Game.Cat.HUMAN:
			mode = Mode.FADE
		elif playing:
			_start_absorb()


func _tick_bullet(delta: float, player, playing: bool) -> void:
	global_position += velocity * delta
	if player != null and playing:
		var res: int = player.caster.shield_check(global_position)
		if res > 0:
			reflect(res == 2)
			return
		if global_position.distance_to(player.chest_position()) < radius + 0.45:
			player.take_hit("말풍선 탄에 맞았다! 하트 -1")
			_pop(false)
			return
	if age > lifetime or global_position.y < -0.5:
		_pop(false)


func _tick_reflected(delta: float) -> void:
	var boss = Game.boss
	if boss == null or boss.dead:
		_pop(false)
		return
	var target: Vector3 = boss.core_position()
	var to := target - global_position
	var d := to.length()
	if d < 2.5 or boss.is_point_near(global_position, 0.5):
		var dmg: float = 2.0 if category == Game.Cat.BULLET else 4.0
		if perfect:
			dmg *= 2.0
		boss.take_damage(dmg, "reflect")
		_pop(true)
		return
	global_position += to / d * 30.0 * delta
	body.rotation.z += delta * 15.0


func _start_absorb() -> void:
	mode = Mode.ABSORB
	absorb_speed = 2.0
	if category == Game.Cat.DISGUISED:
		Fx.float_text(Game.world, global_position + Vector3.UP, "학습 데이터로 회수 중...", Color(0.6, 1.0, 0.6), 40)


func _tick_absorb(delta: float) -> void:
	var boss = Game.boss
	if boss == null or boss.dead:
		mode = Mode.FADE
		return
	var target: Vector3 = boss.mouth_position()
	var to := target - global_position
	var d := to.length()
	absorb_speed = minf(absorb_speed + delta * 10.0, 22.0)
	if d < 1.5:
		var heal: float = 4.0 if category == Game.Cat.DISGUISED else 2.0
		boss.absorb_slop(heal, category)
		dead = true
		queue_free()
		return
	global_position += to / d * absorb_speed * delta
	body.scale = body.scale.lerp(Vector3.ONE * 0.4, minf(1.0, delta))


func _tick_fade(delta: float) -> void:
	global_position += Vector3(0, delta * 2.0, 0)
	body.scale = body.scale.move_toward(Vector3.ZERO, delta * 0.8)
	if body.scale.x <= 0.02:
		dead = true
		queue_free()


# --- 다른 스크립트가 부르는 함수 ---

func take_damage(amount: float, _source: String) -> void:
	if dead or mode == Mode.REFLECTED:
		return
	hp -= amount
	flash = 1.0
	if hp <= 0.0:
		_pop(true)


## 방어막에 막혀 보스 쪽으로 튕겨 나간다
func reflect(is_perfect: bool) -> void:
	if dead:
		return
	mode = Mode.REFLECTED
	perfect = is_perfect
	Game.reflects += 1
	if is_perfect:
		Game.add_gauge(5.0)
		Fx.float_text(Game.world, global_position, "퍼펙트 반사!", Color(0.5, 0.9, 1.0), 56)
	else:
		Fx.float_text(Game.world, global_position, "반사!", Color(0.6, 0.8, 1.0), 44)
	Fx.burst_at(Game.world, global_position, Color(0.5, 0.8, 1.0), 10, 5.0)
	if Game.player != null:
		Game.player.add_shake(0.15)


## AI 판별 마법에 걸렸을 때. 위장 슬롭이면 true.
func reveal(duration: float) -> bool:
	if dead:
		return false
	if category == Game.Cat.DISGUISED or category == Game.Cat.HUMAN:
		reveal_time = duration
		if tag_label != null:
			tag_label.visible = true
	return category == Game.Cat.DISGUISED


## 점수 없이 사라지기 (보스 격파 시 정리용)
func vanish() -> void:
	_pop(false)


# --- 내부 ---

func _pop(scored: bool) -> void:
	if dead:
		return
	dead = true
	Fx.shatter(Game.world, global_position, main_color, radius)
	if scored:
		var gained := Game.register_kill(category)
		if category == Game.Cat.HUMAN:
			Fx.float_text(Game.world, global_position + Vector3.UP * 0.5, "사람 작품이었는데...", Color(1.0, 0.4, 0.4), 56)
			if Game.boss != null:
				Game.boss.on_human_destroyed()
		elif gained > 0:
			var col: Color = Color(1.0, 0.85, 0.3) if category == Game.Cat.DISGUISED else Color(1, 1, 1)
			Fx.float_text(Game.world, global_position, "+%d" % gained, col, 60 if category != Game.Cat.BULLET else 36)
	queue_free()


func _face_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var to := cam.global_position - global_position
	body.rotation.y = atan2(to.x, to.z)


func _update_tint() -> void:
	var c := Color(0, 0, 0, 0)
	if flash > 0.0:
		c = Color(1, 1, 1, flash * 0.8)
	elif mode == Mode.REFLECTED:
		c = Color(0.3, 0.7, 1.0, 0.6)
	elif mode == Mode.ABSORB:
		c = Color(0.3, 1.0, 0.4, 0.35)
	elif reveal_time > 0.0 and category == Game.Cat.DISGUISED:
		c = Color(1.0, 0.1, 0.1, 0.35 + 0.2 * sin(age * 10.0))
	overlay.albedo_color = c


func _boss_phase() -> int:
	if Game.boss == null:
		return 1
	return Game.boss.phase
