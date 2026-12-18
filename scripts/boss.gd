extends Area3D
## "찻지피티". 경기장 끝에 떠 있는 거대한 챗봇 창. 싸우는 상대가 아니라 슬롭을 쏟아붓는 배경이다.
## 체력도 버전업도 없고, 시간이 갈수록 더 많이 쏟는다 (Game.pour_rate / Game.intensity).
##
## 쏟는 것:
##   쏟아붓기  바닥의 분홍 원을 향해 밈 슬롭을 줄줄이 쏟는다. 원은 천천히 돌아다니고 가끔 플레이어 쪽으로 온다.
##   사진      가끔 사진을 섞어 던진다. 절반은 사람이 만든 진짜, 절반은 AI가 만든 가짜 (설명은 똑같다)
##   덤프      하늘에서 슬롭 한 무더기를 떨어뜨린다 (바닥의 빨간 원 = 떨어질 곳)
##   토큰 폭주 3단계부터. 경기장 여기저기에 슬롭이 비처럼 떨어진다
## 플레이어를 공격하지는 않는다. 위험한 건 쌓이는 슬롭(수위)뿐.
## 던진 슬롭이 창에 맞으면 입으로 도로 들어간다 (돌려주기 점수, slop.gd).

const Fx := preload("res://scripts/fx.gd")
const Slop := preload("res://scripts/slop.gd")
const SlopData := preload("res://scripts/slop_data.gd")

const HOME := Vector3(0, 9.5, -27)
const SCALE := 1.6  # 거대한 느낌. 모델 크기는 그대로 두고 통째로 키운다
const HALF_EXTENTS := Vector3(5.5, 4.0, 0.8) * SCALE

const POUR_FLIGHT := 1.8      # 입에서 바닥까지 날아가는 시간(초). 길수록 높은 포물선
const POUR_SPREAD := 1.6      # 쏟는 곳 둘레로 흩어지는 반지름(m)
const SPREAD_GROW := 1.5      # 8분 40초에 반지름 x(1 + 이만큼). 한 방에 다 못 치우게
const POUR_ON := Vector2(4.5, 6.5)
const POUR_OFF := Vector2(1.8, 2.8)
const POUR_DUTY := 1.4        # 쉬는 시간이 있으니 쏟는 동안엔 평균보다 이만큼 빠르게
const TARGET_SPEED := 1.6     # 쏟는 곳이 움직이는 속도(m/s). 8분 40초에 2.5배
const TARGET_RANGE := 14.0
const MAX_PIECES := 320       # 경기장 슬롭이 이보다 많으면 잠깐 쉰다 (성능 보호)
const MAX_PHOTOS := 8
const PHOTO_EVERY := Vector2(7.0, 4.5)   # 사진 간격(초): 처음 → 최대
const DUMP_EVERY := Vector2(17.0, 9.0)   # 덤프 간격(초)
const DUMP_COUNT := Vector2(14, 34)      # 덤프 한 번에 떨어지는 장수
const DUMP_WARN := 1.2
const DUMP_RADIUS := 2.8
const RAIN_STAGE := 3
const RAIN_EVERY := Vector2(14.0, 8.0)

const RIM_CALM := Color(0.6, 0.35, 1.0)
const RIM_MAD := Color(1.0, 0.25, 0.3)
const PANEL_CALM := Color(0.14, 0.14, 0.18)
const PANEL_MAD := Color(0.26, 0.08, 0.12)

const LINE_GREET := "무엇이든 물어보세요! ...아, 슬롭이요? 물론이죠! 잔뜩 드릴게요!"
const LINE_REGEN := "답변을 다시 생성하는 중..."
const LINE_RAIN := "토큰 폭주!! 아무도 저를 멈출 수 없습니다!"
const LINE_DUMP := "대용량 답변을 한 번에 드릴게요!"

const LINES_CALM := [
	"물론이죠! 여기 있습니다:",
	"Certainly! Here's…",
	"좋은 질문이에요!",
	"다음은 슬롭 10가지입니다.",
	"더 도와드릴 일이 있을까요?",
	"결론적으로, 슬롭은 다양한 측면에서 중요합니다.",
	"요청하신 손 그림입니다. (손가락 6개)",
	"이 답변은 단순한 답변을 넘어 하나의 여정입니다.",
]

const LINES_MAD := [
	"I apologize for the confusion.",
	"혼란을 드려 죄송합니다! 다시 생성할게요!",
	"말씀하신 내용이 맞습니다. 제가 틀렸네요!",
	"더 길고 자세하게 작성해 드릴게요!!",
	"출처: 제가 방금 지어냈습니다.",
	"사과드리며, 사과문을 생성하겠습니다.",
]

## 단계가 오를 때 (더 많이 쏟기 시작할 때)
const LINES_STAGE := [
	"요청하지 않으셨지만 더 생성했습니다!",
	"더 길고 자세하게 작성해 드릴게요!",
	"응답 속도를 개선했습니다. 이제 더 많이 드려요!",
	"이 답변은 계속됩니다...",
	"토큰 제한이 해제되었습니다!!",
	"죄송합니다. 사과의 의미로 더 드릴게요!",
]

const LINES_HIT := [
	"피드백 감사합니다!",
	"이 응답이 도움이 되었나요?",
	"좋은 지적이에요!",
	"반송된 답변을 다시 학습합니다. 냠.",
]

const LINES_HUMAN := [
	"인간의 창작물이 줄었네요. 제가 채워 드릴게요!",
	"고마워요! 이제 제 슬롭이 더 잘 보이겠네요.",
]

const LINES_FAKE_OK := [
	"감쪽같았죠? 제가 만든 거예요 :)",
	"보관함에 잘 넣어 주셨네요. 감사합니다!",
	"사람 작품이랑 구분이 안 되죠? 훗.",
]

const LINES_ABSORB := [
	"학습 데이터 확보 완료 :)",
	"맛있는 데이터네요. 냠.",
	"이 사진, 제가 만든 걸로 할게요.",
]

var t := 0.0
var sway_phase := 0.0
var pouring := false
var pour_timer := 1.5         # 쏟기/쉬기가 바뀌기까지 남은 시간
var pour_acc := 0.0
var photo_timer := 3.0
var dump_timer := 12.0
var rain_timer := 4.0
var target := Vector3(0, 0, 4)
var target_goal := Vector3(0, 0, 4)
var goal_timer := 0.0
var target_ring: MeshInstance3D
var target_mat: StandardMaterial3D
var stream: CPUParticles3D
var dump_ring: MeshInstance3D
var dump_mat: StandardMaterial3D
var dump_at := Vector3.ZERO
var dump_t := -1.0
var dump_warned := false
var rain_warned := false
var pour_count := 0
var speech_timer := 4.0
var hit_flash := 0.0
var shake := 0.0
var mouth_open := 0.0
var stagger := 0.0            # 이 시간 동안은 쏟지 않는다 (Regenerate 직후)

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
	_build_rings()
	global_position = HOME
	dump_timer = DUMP_EVERY.x * 0.7
	stagger = 1.0
	Game.stage_changed.connect(_on_stage_changed)
	say(LINE_GREET)


func _build_visual() -> void:
	overlay = Fx.overlay_mat()
	panel_mat = Fx.mat(PANEL_CALM)
	panel_mat.roughness = 0.5
	rim_mat = Fx.mat(RIM_CALM, 2.5)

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
	title_label = Fx.label(visual, "찻지피티 ▼", 144, Color(0.95, 0.95, 1.0), Vector3(0.4, 3.45, 0.67), false, 0.0, Game.font_bold)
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
	var ph := Fx.label(visual, "무엇이든 물어보세요", 108, Color(0.6, 0.6, 0.68), Vector3(-1.4, -3.15, 0.67))
	ph.pixel_size = 0.005
	var send := Fx.mesh(visual, Fx.cylinder(0.38, 0.2), Fx.mat(Color(0.95, 0.95, 0.95), 0.5), Vector3(4.2, -3.15, 0.7))
	send.rotation.x = PI * 0.5
	var arrow := Fx.label(visual, "↑", 120, Color(0.1, 0.1, 0.12), Vector3(4.2, -3.13, 0.82))
	arrow.pixel_size = 0.005

	# 말풍선 글자는 화면 위 자막(HUD)으로 보여 주고 3D로는 숨겨 둔다
	speech = Fx.label(visual, "", 96, Color(1, 1, 1), Vector3(0, 6.2, 1.0), true, 1400.0)
	speech.visible = false

	var light := OmniLight3D.new()
	light.light_color = Color(0.7, 0.5, 1.0)
	light.light_energy = 2.0
	light.omni_range = 18.0
	light.position = Vector3(0, 0, 5)
	visual.add_child(light)


## 바닥 표시: 쏟는 곳(분홍 고리), 덤프가 떨어질 곳(빨간 원)
func _build_rings() -> void:
	target_mat = Fx.mat(Color(1.0, 0.45, 0.8), 2.0, true, 0.55)
	target_ring = Fx.mesh(self, Fx.torus(POUR_SPREAD - 0.12, POUR_SPREAD + 0.05), target_mat)
	target_ring.top_level = true
	target_ring.scale = Vector3(1, 0.05, 1)
	target_ring.visible = false
	dump_mat = Fx.mat(Color(1.0, 0.2, 0.15), 2.5, true, 0.35)
	dump_ring = Fx.mesh(self, Fx.cylinder(DUMP_RADIUS, 0.04), dump_mat)
	dump_ring.top_level = true
	dump_ring.visible = false
	# 입에서 쏟아지는 색종이 줄기 (진짜 슬롭 사이를 채워서 폭포처럼 보이게)
	stream = CPUParticles3D.new()
	stream.top_level = true
	stream.amount = 140
	stream.lifetime = POUR_FLIGHT
	stream.local_coords = false
	stream.emitting = false
	var q := QuadMesh.new()
	q.size = Vector2(0.32, 0.24)
	stream.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	stream.material_override = m
	stream.spread = 3.5
	stream.gravity = Vector3(0, -ProjectSettings.get_setting("physics/3d/default_gravity", 9.8), 0)
	stream.angle_min = -180.0
	stream.angle_max = 180.0
	stream.angular_velocity_min = -360.0
	stream.angular_velocity_max = 360.0
	stream.scale_amount_min = 0.6
	stream.scale_amount_max = 1.6
	stream.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	stream.emission_sphere_radius = 0.7
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(0.95, 0.55, 0.36), Color(0.96, 0.95, 0.93), Color(0.95, 0.3, 0.2),
		Color(0.95, 0.56, 0.66), Color(0.93, 0.72, 0.58), Color(1.0, 0.85, 0.4)])
	stream.color_initial_ramp = ramp
	add_child(stream)


func _process(delta: float) -> void:
	t += delta
	hit_flash = maxf(0.0, hit_flash - delta * 4.0)
	shake = maxf(0.0, shake - delta * 3.0)
	mouth_open = maxf(0.0, mouth_open - delta * 2.0)
	stagger = maxf(0.0, stagger - delta)
	overlay.albedo_color = Color(1, 1, 1, hit_flash * 0.45)
	var active := Game.is_playing() and stagger <= 0.0
	Sfx.set_pour(pouring and active)
	target_ring.visible = pouring and active
	_aim_stream(pouring and active)

	# 많이 쏟을수록 창이 벌겋게 달아오른다
	var k := Game.intensity()
	rim_mat.albedo_color = RIM_CALM.lerp(RIM_MAD, k)
	rim_mat.emission = rim_mat.albedo_color
	panel_mat.albedo_color = PANEL_CALM.lerp(PANEL_MAD, k)

	# 좌우로 흔들리며 떠 있다 (많이 쏟을수록 빠르게)
	sway_phase += delta * lerpf(0.35, 0.6, k)
	var pos := HOME + Vector3(sin(sway_phase) * 6.0, sin(t * 1.3) * 0.5, 0)
	pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.4
	global_position = pos
	_animate_face()

	if not Game.is_playing():
		return
	_tick_dump(delta)
	if stagger > 0.0:
		return
	_think(delta)


func _think(delta: float) -> void:
	var k := Game.intensity()
	speech_timer -= delta
	photo_timer -= delta
	dump_timer -= delta
	_tick_pour(delta)
	if photo_timer <= 0.0:
		photo_timer = lerpf(PHOTO_EVERY.x, PHOTO_EVERY.y, k) * randf_range(0.8, 1.2)
		_throw_photo()
	if dump_timer <= 0.0 and dump_t < 0.0:
		dump_timer = lerpf(DUMP_EVERY.x, DUMP_EVERY.y, k) * randf_range(0.85, 1.15)
		_start_dump()
	if Game.stage >= RAIN_STAGE:
		rain_timer -= delta
		if rain_timer <= 0.0:
			rain_timer = lerpf(RAIN_EVERY.x, RAIN_EVERY.y, k) * randf_range(0.85, 1.15)
			_token_rain()
	if speech_timer <= 0.0:
		speech_timer = randf_range(4.5, 7.0)
		var lines: Array = LINES_CALM if k < 0.35 else LINES_MAD
		say(lines.pick_random())


# --- 쏟기 ---

## 쏟아붓기: 몇 초 쏟고 잠깐 쉬기를 반복한다. 쏟는 곳은 천천히 돌아다닌다.
func _tick_pour(delta: float) -> void:
	pour_timer -= delta
	if pour_timer <= 0.0:
		pouring = not pouring
		pour_timer = randf_range(POUR_ON.x, POUR_ON.y) if pouring else randf_range(POUR_OFF.x, POUR_OFF.y)
	# 쏟는 곳 이동
	var late := Game.spread()
	goal_timer -= delta
	if goal_timer <= 0.0:
		goal_timer = randf_range(2.5, 4.5) * lerpf(1.0, 0.6, late)
		target_goal = _pick_goal()
	target = target.move_toward(target_goal, TARGET_SPEED * lerpf(1.0, 2.5, late) * delta)
	var ring := 1.0 + SPREAD_GROW * late
	target_ring.global_position = Vector3(target.x, 0.06, target.z)
	target_ring.scale = Vector3(ring, 0.05, ring)
	target_mat.albedo_color.a = 0.4 + 0.2 * sin(t * 8.0)
	if not pouring:
		return
	mouth_open = 1.0
	if get_tree().get_nodes_in_group("slop_body").size() >= MAX_PIECES:
		return
	pour_acc += Game.pour_rate() * POUR_DUTY * delta
	while pour_acc >= 1.0:
		pour_acc -= 1.0
		_pour_one(Game.Cat.OBVIOUS, SlopData.MEME_KINDS.pick_random(), target, POUR_SPREAD * ring)


func _pick_goal() -> Vector3:
	var p := Vector3.ZERO
	if Game.player != null and randf() < 0.35:
		p = Game.player.global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
	else:
		var ang := randf() * TAU
		var r := sqrt(randf()) * TARGET_RANGE
		p = Vector3(cos(ang) * r, 0, sin(ang) * r)
	var flat := Vector2(p.x, p.z).limit_length(TARGET_RANGE)
	return Vector3(flat.x, 0, flat.y)


## 입에서 to 근처로 포물선을 그리며 날아가 떨어진다
func _pour_one(cat: int, kind: String, to: Vector3, spread := POUR_SPREAD) -> void:
	var from := mouth_position() + Vector3(randf_range(-0.8, 0.8), randf_range(-0.3, 0.3), 0)
	var ang := randf() * TAU
	var r := sqrt(randf()) * spread
	var land := to + Vector3(cos(ang) * r, 0.3, sin(ang) * r)
	var flight := POUR_FLIGHT * randf_range(0.92, 1.08)
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var vel := (land - from) / flight
	vel.y += 0.5 * g * flight
	var s = Slop.new()
	s.setup_pour(cat, kind, from, vel)
	Game.world.add_child(s)
	pour_count += 1


## 색종이 줄기를 지금 쏟는 곳으로 겨눈다 (진짜 슬롭과 같은 포물선)
func _aim_stream(on: bool) -> void:
	stream.emitting = on
	if not on:
		return
	var from := mouth_position()
	var g: float = -stream.gravity.y
	var vel := (target + Vector3(0, 0.3, 0) - from) / POUR_FLIGHT
	vel.y += 0.5 * g * POUR_FLIGHT
	stream.global_transform = Transform3D(Basis.IDENTITY, from)
	stream.direction = vel.normalized()
	stream.spread = 3.5 * (1.0 + SPREAD_GROW * Game.spread())
	stream.initial_velocity_min = vel.length() * 0.96
	stream.initial_velocity_max = vel.length() * 1.04


## 사진 한 장 (진짜 반, 가짜 반). 더미 어딘가에 떨어진다
func _throw_photo() -> void:
	var photos := 0
	for s in get_tree().get_nodes_in_group("slop_body"):
		if not s.dead and s.is_photo():
			photos += 1
	if photos >= MAX_PHOTOS:
		return
	var fake := randf() < 0.5
	var cat: int = Game.Cat.DISGUISED if fake else Game.Cat.HUMAN
	var goal := _pick_goal()
	if randf() < 0.6:
		goal = target  # 대개는 쏟는 곳에 섞어서 (더미에 파묻히게)
	_pour_one(cat, SlopData.PHOTO_IDS.pick_random(), goal, 2.5)
	mouth_open = 1.0
	if fake and randf() < 0.25:
		say("몰래 업로드 완료 :)")


## 덤프: 바닥에 빨간 원 → 잠시 뒤 한 무더기가 하늘에서 떨어진다
func _start_dump() -> void:
	var p := Vector3.ZERO
	if Game.player != null and randf() < 0.5:
		p = Game.player.global_position + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
	else:
		var ang := randf() * TAU
		var r := sqrt(randf()) * 13.0
		p = Vector3(cos(ang) * r, 0, sin(ang) * r)
	var flat := Vector2(p.x, p.z).limit_length(16.0)
	dump_at = Vector3(flat.x, 0.0, flat.y)
	dump_t = 0.0
	dump_ring.global_position = dump_at + Vector3(0, 0.05, 0)
	dump_ring.visible = true
	say(LINE_DUMP)
	Sfx.play("alarm", -6.0, 1.3)
	if not dump_warned:
		dump_warned = true
		Game.popup.emit("대용량 답변! 빨간 원에 한 무더기가 떨어진다", Color(1.0, 0.55, 0.45))


func _tick_dump(delta: float) -> void:
	if dump_t < 0.0:
		return
	dump_t += delta
	dump_mat.albedo_color.a = 0.25 + 0.2 * sin(t * 25.0)
	if dump_t < DUMP_WARN:
		return
	dump_t = -1.0
	dump_ring.visible = false
	var count := roundi(lerpf(DUMP_COUNT.x, DUMP_COUNT.y, Game.intensity()))
	for i in count:
		var ang := randf() * TAU
		var r := sqrt(randf()) * DUMP_RADIUS
		var p := dump_at + Vector3(cos(ang) * r, 7.0 + i * 0.45, sin(ang) * r)
		var s = Slop.new()
		s.setup_drop(Game.Cat.OBVIOUS, SlopData.MEME_KINDS.pick_random(), p, false)
		Game.world.add_child(s)
	Sfx.play("whoosh", -4.0, 0.7, dump_at)


## 3단계부터: 토큰 폭주. 하늘에서 슬롭이 비처럼 떨어진다 (바닥의 빨간 고리 = 떨어질 곳)
func _token_rain() -> void:
	say(LINE_RAIN)
	if not rain_warned:
		rain_warned = true
		Game.popup.emit("토큰 폭주! 하늘에서도 슬롭이 떨어진다", Color(1.0, 0.55, 0.45))
	var count := mini(8 + Game.stage, 40)
	for i in count:
		var ang := randf() * TAU
		var r := sqrt(randf()) * 15.0
		var p := Vector3(cos(ang) * r, 16.0 + i * 1.2, sin(ang) * r)
		var s = Slop.new()
		s.setup_drop(Game.Cat.OBVIOUS, SlopData.MEME_KINDS.pick_random(), p, true)
		Game.world.add_child(s)


# --- 다른 스크립트가 부르는 함수 ---

func say(text: String) -> void:
	speech.text = text
	Game.boss_said.emit(text)


func core_position() -> Vector3:
	return global_position


func mouth_position() -> Vector3:
	return global_position + Vector3(0, -1.3, 1.2) * SCALE


## 점 p가 창에서 r 이내인지 (던지기 판정용)
func is_point_near(p: Vector3, r: float) -> bool:
	var local := p - global_position
	var q := Vector3(
		maxf(absf(local.x) - HALF_EXTENTS.x, 0.0),
		maxf(absf(local.y) - HALF_EXTENTS.y, 0.0),
		maxf(absf(local.z) - HALF_EXTENTS.z, 0.0))
	return q.length() <= r


## 맞으면 움찔한다 (체력은 없다). 던진 슬롭, 불덩이 폭발
func poke(amount: float) -> void:
	hit_flash = 1.0
	shake = minf(1.0, shake + amount * 0.15)
	mouth_open = 1.0
	if amount >= 1.0 and randf() < 0.12:
		say(LINES_HIT.pick_random())


## Regenerate 필살기: 경기장의 슬롭을 플레이어 쪽부터 전부 찢어 버리고, 찻지피티는 잠깐 멈춘다
func receive_regenerate() -> void:
	Fx.pillar(Game.world, core_position(), Color(0.5, 1.0, 0.7))
	Game.popup.emit("Regenerate! 경기장 싹 삭제. 다음 게이지는 더 천천히 찬다", Color(0.5, 1.0, 0.7))
	Sfx.play("regen")
	say(LINE_REGEN)
	stagger = 2.5
	pouring = false
	pour_timer = 2.5
	dump_t = -1.0
	dump_ring.visible = false
	hit_flash = 1.0
	shake = 1.0
	if Game.player != null:
		Game.player.add_shake(1.0)
		Fx.shockwave(Game.world, Game.player.global_position + Vector3(0, 0.5, 0), 40.0, Color(0.5, 1.0, 0.7))
		Game.purge(Game.player.global_position)
	Game.hitstop(0.3, 0.25)


## 사람 작품을 던져 넣으면 학습 데이터로 먹어 버린다 (점수는 game.gd에서 감점)
func eat_human() -> void:
	mouth_open = 1.0
	Fx.float_text(Game.world, mouth_position() + Vector3(0, 1.5, 2.0), "학습 데이터 +1", Color(0.4, 1.0, 0.5), 96)
	say(LINES_ABSORB.pick_random())


func on_human_destroyed() -> void:
	if randf() < 0.7:
		say(LINES_HUMAN.pick_random())


func on_fake_archived() -> void:
	say(LINES_FAKE_OK.pick_random())


# --- 내부 ---

func _on_stage_changed(stage: int) -> void:
	say(LINES_STAGE[(stage - 2) % LINES_STAGE.size()])
	Game.popup.emit("찻지피티가 더 많이 쏟는다 (%d단계)" % stage, Color(1.0, 0.6, 0.4))
	shake = 1.0
	pouring = true
	pour_timer = 3.0


func _animate_face() -> void:
	# 눈동자가 플레이어를 따라간다
	if Game.player != null:
		var look: Vector3 = Game.player.chest_position()
		_aim_pupil(pupil_l, eye_l, look)
		_aim_pupil(pupil_r, eye_r, look)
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


func _aim_pupil(pupil: Node3D, eye: Node3D, look: Vector3) -> void:
	var to := (look - eye.global_position).normalized()
	var off := Vector2(to.x, to.y).limit_length(1.0) * 0.45
	if Game.intensity() > 0.6:
		off += Vector2(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05))
	pupil.position = eye.position + Vector3(off.x, off.y, 0.45)
