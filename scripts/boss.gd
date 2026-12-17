extends Area3D
## 보스 "찻지피티". 거대한 챗봇 창 모양. 슬롭을 뱉고, 말풍선 탄막을 쏘고, 쉴 새 없이 떠든다.
## 체력 50% 아래로 내려가면 "I apologize for the confusion"과 함께 2페이즈(탄막 증가).

const Fx := preload("res://scripts/fx.gd")
const Slop := preload("res://scripts/slop.gd")
const SlopData := preload("res://scripts/slop_data.gd")

const HOME := Vector3(0, 9.5, -27)
const SCALE := 1.6  # 거대 보스 느낌. 모델 크기는 그대로 두고 통째로 키운다
const HALF_EXTENTS := Vector3(5.5, 4.0, 0.8) * SCALE
const MAX_OBVIOUS := 10

const LINE_GREET := "무엇이든 물어보세요! ...아, 슬롭이요? 물론이죠!"
const LINE_PHASE2 := "I apologize for the confusion. 혼란을 드려 죄송합니다!"
const LINE_DIE := "네트워크 오류가 발생했습니다. 다시 시도해 주세요."
const LINE_REGEN := "답변을 다시 생성하는 중..."

const LINES_P1 := [
	"물론이죠! 여기 있습니다:",
	"Certainly! Here's…",
	"좋은 질문이에요!",
	"다음은 슬롭 10가지입니다.",
	"더 도와드릴 일이 있을까요?",
	"결론적으로, 슬롭은 다양한 측면에서 중요합니다.",
	"요청하신 손 그림입니다. (손가락 6개)",
	"이 답변은 단순한 답변을 넘어 하나의 여정입니다.",
]

const LINES_P2 := [
	"I apologize for the confusion.",
	"혼란을 드려 죄송합니다! 다시 생성할게요!",
	"말씀하신 내용이 맞습니다. 제가 틀렸네요!",
	"더 길고 자세하게 작성해 드릴게요!!",
	"출처: 제가 방금 지어냈습니다.",
	"사과드리며, 사과문을 생성하겠습니다.",
]

const LINES_HIT := [
	"피드백 감사합니다!",
	"이 응답이 도움이 되었나요?",
	"좋은 지적이에요!",
	"아야, 아니 그게 아니라... 물론이죠!",
]

const LINES_HUMAN := [
	"인간의 창작물이 줄었네요. 제가 채워 드릴게요!",
	"고마워요! 이제 제 슬롭이 더 잘 보이겠네요.",
]

const LINES_ABSORB := [
	"학습 데이터 확보 완료 :)",
	"맛있는 데이터네요. 냠.",
	"이 글, 제가 쓴 걸로 할게요.",
]

var hp: float = Game.BOSS_MAX_HP
var phase := 1
var dead := false
var greeted := false
var t := 0.0
var sway_phase := 0.0
var spit_timer := 2.0
var volley_timer := 3.5
var speech_timer := 4.0
var speech_fade := 0.0
var hit_flash := 0.0
var shake := 0.0
var mouth_open := 0.0
var stagger := 0.0
var stream_left := 0
var stream_total := 0
var stream_timer := 0.0

var visual: Node3D
var panel_mat: StandardMaterial3D
var rim_mat: StandardMaterial3D
var overlay: StandardMaterial3D
var title_label: Label3D
var speech: Label3D
var eye_l: Node3D
var eye_r: Node3D
var pupil_l: Node3D
var pupil_r: Node3D
var mouth: MeshInstance3D
var dots: Array[MeshInstance3D] = []


func _ready() -> void:
	collision_layer = Game.LAYER_BOSS
	collision_mask = 0
	monitoring = false
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = HALF_EXTENTS * 2.0
	col.shape = sh
	add_child(col)
	visual = Node3D.new()
	visual.scale = Vector3.ONE * SCALE
	add_child(visual)
	_build_visual()
	global_position = HOME


func _build_visual() -> void:
	overlay = Fx.overlay_mat()
	panel_mat = Fx.mat(Color(0.14, 0.14, 0.18))
	panel_mat.roughness = 0.5
	rim_mat = Fx.mat(Color(0.6, 0.35, 1.0), 2.5)

	# 창 본체 + 빛나는 테두리
	var rim := Fx.mesh(visual, Fx.box(Vector3(11.5, 8.5, 1.0)), rim_mat, Vector3(0, 0, -0.2))
	rim.material_overlay = overlay
	var panel := Fx.mesh(visual, Fx.box(Vector3(11, 8, 1.2)), panel_mat)
	panel.material_overlay = overlay

	# 상단 바: 창 버튼 + 이름 (모델 선택 메뉴 패러디)
	var header := Fx.mesh(visual, Fx.box(Vector3(11, 1.1, 1.3)), Fx.mat(Color(0.22, 0.22, 0.28)), Vector3(0, 3.45, 0))
	header.material_overlay = overlay
	var dot_cols := [Color(1, 0.35, 0.35), Color(1, 0.8, 0.3), Color(0.4, 0.9, 0.4)]
	for i in 3:
		Fx.mesh(visual, Fx.sphere(0.2), Fx.mat(dot_cols[i], 1.0), Vector3(-4.9 + i * 0.6, 3.45, 0.68))
	title_label = Fx.label(visual, "찻지피티 ▼", 160, Color(0.95, 0.95, 1.0), Vector3(0, 3.45, 0.67))
	title_label.pixel_size = 0.005

	# 눈 (플레이어를 따라 굴러간다)
	var white := Fx.mat(Color(1, 1, 1), 0.6)
	var black := Fx.mat(Color(0.02, 0.02, 0.03))
	eye_l = Fx.mesh(visual, Fx.sphere(1.0), white, Vector3(-2.1, 0.8, 0.55))
	eye_l.scale = Vector3(1, 1, 0.45)
	eye_r = Fx.mesh(visual, Fx.sphere(1.0), white, Vector3(2.1, 0.8, 0.55))
	eye_r.scale = Vector3(1, 1, 0.45)
	pupil_l = Fx.mesh(visual, Fx.sphere(0.42), black, Vector3(-2.1, 0.8, 1.0))
	pupil_r = Fx.mesh(visual, Fx.sphere(0.42), black, Vector3(2.1, 0.8, 1.0))

	# 입: 평소엔 "입력 중..." 점 세 개, 슬롭을 뱉을 땐 쩍 벌어진다
	mouth = Fx.mesh(visual, Fx.box(Vector3(3.6, 1.7, 0.2)), Fx.mat(Color(0.35, 0.02, 0.08), 1.5), Vector3(0, -1.3, 0.62))
	mouth.scale = Vector3(1, 0.02, 1)
	var dot_mat := Fx.mat(Color(0.65, 0.65, 0.75), 1.2)
	for i in 3:
		dots.append(Fx.mesh(visual, Fx.sphere(0.32), dot_mat, Vector3(-1.0 + i * 1.0, -1.3, 0.8)))

	# 하단 입력창
	var input_bar := Fx.mesh(visual, Fx.box(Vector3(9.6, 1.0, 1.3)), Fx.mat(Color(0.26, 0.26, 0.32)), Vector3(0, -3.15, 0))
	input_bar.material_overlay = overlay
	var ph := Fx.label(visual, "무엇이든 물어보세요", 110, Color(0.6, 0.6, 0.68), Vector3(-1.4, -3.15, 0.67))
	ph.pixel_size = 0.005
	var send := Fx.mesh(visual, Fx.cylinder(0.38, 0.2), Fx.mat(Color(0.95, 0.95, 0.95), 0.5), Vector3(4.2, -3.15, 0.7))
	send.rotation.x = PI * 0.5
	var arrow := Fx.label(visual, "↑", 120, Color(0.1, 0.1, 0.12), Vector3(4.2, -3.13, 0.82))
	arrow.pixel_size = 0.005

	# 말풍선 (화면 하단 자막과 같이 표시)
	speech = Fx.label(visual, "", 96, Color(1, 1, 1), Vector3(0, 6.2, 1.0), true, 1400.0)
	speech.pixel_size = 0.012
	speech.outline_size = 24
	speech.outline_modulate = Color(0.05, 0.0, 0.1, 1)

	var light := OmniLight3D.new()
	light.light_color = Color(0.7, 0.5, 1.0)
	light.light_energy = 2.0
	light.omni_range = 18.0
	light.position = Vector3(0, 0, 5)
	visual.add_child(light)


func _process(delta: float) -> void:
	t += delta
	hit_flash = maxf(0.0, hit_flash - delta * 4.0)
	shake = maxf(0.0, shake - delta * 3.0)
	mouth_open = maxf(0.0, mouth_open - delta * 2.0)
	stagger = maxf(0.0, stagger - delta)
	speech_fade = maxf(0.0, speech_fade - delta)
	var a := clampf(speech_fade, 0.0, 1.0)
	speech.modulate.a = a
	speech.outline_modulate.a = a
	overlay.albedo_color = Color(1, 1, 1, hit_flash * 0.45)
	if dead:
		return

	# 좌우로 흔들리며 떠 있다
	var sway: float = 0.35 if phase == 1 else 0.55
	sway_phase += delta * sway  # 페이즈가 바뀌어도 위치가 튀지 않게 위상을 누적
	var pos := HOME + Vector3(sin(sway_phase) * 6.0, sin(t * 1.3) * 0.5, 0)
	pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.4
	global_position = pos
	_animate_face()

	if not Game.is_playing():
		return
	if not greeted:
		greeted = true
		say(LINE_GREET)
	if stagger > 0.0:
		return
	_think(delta)


func _think(delta: float) -> void:
	spit_timer -= delta
	volley_timer -= delta
	speech_timer -= delta
	if spit_timer <= 0.0:
		spit_timer = randf_range(1.8, 2.6) if phase == 1 else randf_range(1.1, 1.7)
		_spit()
	if volley_timer <= 0.0:
		volley_timer = randf_range(3.2, 4.2) if phase == 1 else randf_range(2.2, 3.0)
		if phase == 1:
			_volley_fan(5, 0.45)
		elif randf() < 0.5:
			_volley_fan(9, 0.8)
		else:
			stream_total = 16
			stream_left = 16
			stream_timer = 0.0
	if stream_left > 0:
		stream_timer -= delta
		if stream_timer <= 0.0:
			stream_timer = 0.07
			_stream_shot()
	if speech_timer <= 0.0:
		speech_timer = randf_range(4.5, 7.0)
		var lines: Array = LINES_P1 if phase == 1 else LINES_P2
		say(lines.pick_random())


# --- 공격 패턴 ---

## 노골적 슬롭을 입에서 뱉어 경기장 아무 데나 떨어뜨린다
func _spit() -> void:
	var count := 0
	for s in get_tree().get_nodes_in_group("slop"):
		if s.category == Game.Cat.OBVIOUS:
			count += 1
	if count >= MAX_OBVIOUS:
		return
	mouth_open = 1.0
	var ang := randf() * TAU
	var r := sqrt(randf()) * 13.0
	var target := Vector3(cos(ang) * r, randf_range(1.4, 2.8), sin(ang) * r)
	var s = Slop.new()
	s.setup_launch(Game.Cat.OBVIOUS, SlopData.OBVIOUS_KINDS.pick_random(), mouth_position(), target, 1.2)
	Game.world.add_child(s)


## 플레이어를 향해 부채꼴로 말풍선 탄
func _volley_fan(count: int, spread: float) -> void:
	if Game.player == null:
		return
	mouth_open = 1.0
	var from := mouth_position()
	var target: Vector3 = Game.player.chest_position()
	var dir := (target - from).normalized()
	var speed: float = 12.0 if phase == 1 else 14.0
	for i in count:
		var ang := 0.0
		if count > 1:
			ang = lerpf(-spread, spread, float(i) / float(count - 1))
		_fire_bullet(from, dir.rotated(Vector3.UP, ang) * speed)


## 2페이즈: 왼쪽에서 오른쪽으로 쓸어가는 연사
func _stream_shot() -> void:
	if Game.player == null:
		stream_left = 0
		return
	mouth_open = 1.0
	var i := stream_total - stream_left
	stream_left -= 1
	var from := mouth_position()
	var dir: Vector3 = (Game.player.chest_position() - from).normalized()
	var ang := lerpf(-1.0, 1.0, float(i) / float(maxi(1, stream_total - 1)))
	_fire_bullet(from, dir.rotated(Vector3.UP, ang) * 13.0)


func _fire_bullet(from: Vector3, vel: Vector3) -> void:
	var s = Slop.new()
	s.setup_bullet(from, vel, SlopData.BULLET_TEXTS.pick_random())
	Game.world.add_child(s)


# --- 다른 스크립트가 부르는 함수 ---

func say(text: String) -> void:
	speech.text = text
	speech_fade = 3.5
	Game.boss_said.emit(text)


func core_position() -> Vector3:
	return global_position


func mouth_position() -> Vector3:
	return global_position + Vector3(0, -1.3, 1.2) * SCALE


## 점 p가 보스 몸통에서 r 이내인지 (폭발 판정용)
func is_point_near(p: Vector3, r: float) -> bool:
	var local := p - global_position
	var q := Vector3(
		maxf(absf(local.x) - HALF_EXTENTS.x, 0.0),
		maxf(absf(local.y) - HALF_EXTENTS.y, 0.0),
		maxf(absf(local.z) - HALF_EXTENTS.z, 0.0))
	return q.length() <= r


func take_damage(amount: float, _source: String) -> void:
	if dead or not Game.is_playing():
		return
	hp = maxf(0.0, hp - amount)
	hit_flash = 1.0
	shake = minf(1.0, shake + amount * 0.08)
	Game.score += roundi(amount * 10.0)
	var p := global_position + Vector3(randf_range(-3, 3), randf_range(-1, 2), 2.0)
	Fx.float_text(Game.world, p, "-%d" % maxi(1, roundi(amount)), Color(1, 0.9, 0.4), 110)
	if hp <= 0.0:
		_die()
	elif phase == 1 and hp < Game.BOSS_MAX_HP * 0.5:
		_enter_phase2()
	elif amount >= 3.0 and randf() < 0.3:
		say(LINES_HIT.pick_random())


func receive_regenerate() -> void:
	if dead:
		return
	# 화면의 말풍선 탄을 전부 지운다
	for s in get_tree().get_nodes_in_group("slop"):
		if is_instance_valid(s) and not s.dead and s.category == Game.Cat.BULLET:
			s.take_damage(99.0, "regenerate")
	Fx.pillar(Game.world, core_position(), Color(0.5, 1.0, 0.7))
	Game.popup.emit("Regenerate! 찻지피티가 답변을 다시 생성합니다", Color(0.5, 1.0, 0.7))
	say(LINE_REGEN)
	stagger = 2.5
	stream_left = 0
	if Game.player != null:
		Game.player.add_shake(1.0)
	take_damage(Game.REGENERATE_DAMAGE, "regenerate")


func absorb_slop(amount: float, cat: int) -> void:
	if dead:
		return
	hp = minf(Game.BOSS_MAX_HP, hp + amount)
	mouth_open = 1.0
	Fx.float_text(Game.world, mouth_position() + Vector3(0, 1.5, 2.0), "+%d 학습 데이터" % roundi(amount), Color(0.4, 1.0, 0.5), 90)
	if cat == Game.Cat.DISGUISED and randf() < 0.6:
		say(LINES_ABSORB.pick_random())


func on_human_destroyed() -> void:
	if not dead:
		say(LINES_HUMAN.pick_random())


func on_card_spawned(is_fake: bool) -> void:
	if is_fake and not dead and randf() < 0.2:
		say("몰래 업로드 완료 :)")


# --- 내부 ---

func _enter_phase2() -> void:
	phase = 2
	say(LINE_PHASE2)
	Game.popup.emit("2페이즈: 찻지피티가 사과하면서 더 많이 생성합니다", Color(1.0, 0.5, 0.3))
	panel_mat.albedo_color = Color(0.3, 0.08, 0.12)
	rim_mat.albedo_color = Color(1.0, 0.25, 0.25)
	rim_mat.emission = Color(1.0, 0.25, 0.25)
	title_label.text = "찻지피티 (다시 생성 중...)"
	spit_timer = 0.6
	volley_timer = 1.2
	shake = 1.0
	stagger = 1.2


func _die() -> void:
	dead = true
	stream_left = 0
	say(LINE_DIE)
	Game.popup.emit("찻지피티 격파!", Color(1.0, 0.9, 0.3))
	for s in get_tree().get_nodes_in_group("slop"):
		if is_instance_valid(s) and not s.dead and s.category != Game.Cat.HUMAN:
			s.vanish()
	if Game.player != null:
		Game.player.add_shake(1.2)
	var tw := create_tween()
	for i in 6:
		tw.tween_interval(0.3)
		tw.tween_callback(_death_pop)
	tw.tween_callback(Game.end_game.bind(true))
	var tw2 := create_tween().set_parallel(true)
	tw2.tween_property(visual, "rotation:z", 0.5, 2.2)
	tw2.tween_property(visual, "position:y", -14.0, 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _death_pop() -> void:
	var p := visual.global_position + Vector3(randf_range(-5, 5), randf_range(-3, 3), 1.0)
	Fx.explosion(Game.world, p, randf_range(2.5, 4.5), Color(1.0, 0.5, 0.2))
	if Game.player != null:
		Game.player.add_shake(0.3)


func _animate_face() -> void:
	# 눈동자가 플레이어를 따라간다
	if Game.player != null:
		var target: Vector3 = Game.player.chest_position()
		_aim_pupil(pupil_l, eye_l, target)
		_aim_pupil(pupil_r, eye_r, target)
	# 깜빡임
	var blink := fmod(t, 3.7) < 0.12
	var eye_y: float = 0.1 if blink else 1.0
	eye_l.scale.y = eye_y
	eye_r.scale.y = eye_y
	pupil_l.visible = not blink
	pupil_r.visible = not blink
	# 입 / 입력 중 점
	mouth.scale.y = lerpf(0.02, 1.0, mouth_open)
	for i in dots.size():
		var d := dots[i]
		d.visible = mouth_open < 0.2
		d.position.y = -1.3 + maxf(0.0, sin(t * 6.0 - i * 0.8)) * 0.3


func _aim_pupil(pupil: Node3D, eye: Node3D, target: Vector3) -> void:
	var to := (target - eye.global_position).normalized()
	var off := Vector2(to.x, to.y).limit_length(1.0) * 0.45
	if phase == 2:
		off += Vector2(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05))
	pupil.position = eye.position + Vector3(off.x, off.y, 0.45)
