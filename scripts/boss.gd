extends Area3D
## 보스 "찻지피티". 거대한 챗봇 창 모양. 입에서 슬롭을 폭포처럼 쏟아붓고, 쉴 새 없이 떠든다.
##
## 공격:
##   쏟아붓기  바닥의 분홍 원을 향해 밈 슬롭을 줄줄이 쏟는다. 원은 천천히 돌아다니고 가끔 플레이어 쪽으로 온다.
##   사진      가끔 사진을 섞어 던진다. 절반은 사람이 만든 진짜, 절반은 AI가 만든 가짜 (설명은 똑같다)
##   덤프      하늘에서 슬롭 한 무더기를 떨어뜨린다 (바닥의 빨간 원 = 떨어질 곳)
##   말풍선 탄 플레이어를 향해 부채꼴로
##   3 Pro부터 환각 레이저(점프나 대시로 피함), 4 Ultra부터 토큰 폭주
##
## 버전업: 찻지피티 1 → 2 Turbo → 3 Pro → 4 Ultra Omni Max.
##   한 버전을 쓰러뜨리면 경기장의 슬롭이 전부 찢겨 나가고, 프롬프트 카드(업그레이드)를 고른 뒤 다음 버전과 싸운다.
## 각 버전마다 체력 50% 아래로 내려가면 "I apologize for the confusion"과 함께 2페이즈 (더 많이 쏟는다).

const Fx := preload("res://scripts/fx.gd")
const Slop := preload("res://scripts/slop.gd")
const Bullet := preload("res://scripts/bullet.gd")
const SlopData := preload("res://scripts/slop_data.gd")

const HOME := Vector3(0, 9.5, -27)
const SCALE := 1.6  # 거대 보스 느낌. 모델 크기는 그대로 두고 통째로 키운다
const HALF_EXTENTS := Vector3(5.5, 4.0, 0.8) * SCALE

## 버전별 설정
##   pour = 초당 쏟는 슬롭 수(평균), photo = 사진 간격(초), dump = 덤프 간격(초)과 장수
##   volley = 말풍선 탄 간격 범위(초)
const VERSIONS := [
	{"hp": 70.0, "pour": 2.4, "photo": 7.0, "dump_every": 17.0, "dump": 14,
		"volley": Vector2(6.0, 8.0), "fan": 5, "speed": 11.0, "laser": false, "rain": false,
		"rim": Color(0.6, 0.35, 1.0), "panel": Color(0.14, 0.14, 0.18),
		"greet": "무엇이든 물어보세요! ...아, 슬롭이요? 물론이죠! 잔뜩 드릴게요!"},
	{"hp": 100.0, "pour": 3.6, "photo": 6.5, "dump_every": 14.0, "dump": 20,
		"volley": Vector2(5.0, 7.0), "fan": 7, "speed": 12.5, "laser": false, "rain": false,
		"rim": Color(0.25, 0.75, 1.0), "panel": Color(0.1, 0.15, 0.2),
		"greet": "찻지피티 2 Turbo입니다! 더 빠르게, 더 많이 생성합니다!"},
	{"hp": 130.0, "pour": 4.6, "photo": 6.0, "dump_every": 13.0, "dump": 24,
		"volley": Vector2(5.0, 6.5), "fan": 7, "speed": 13.0, "laser": true, "rain": false,
		"rim": Color(1.0, 0.75, 0.25), "panel": Color(0.18, 0.15, 0.1),
		"greet": "찻지피티 3 Pro. 이제 사실 확인 없이 바로 답합니다."},
	{"hp": 170.0, "pour": 5.6, "photo": 5.5, "dump_every": 12.0, "dump": 30,
		"volley": Vector2(4.5, 6.0), "fan": 9, "speed": 14.0, "laser": true, "rain": true,
		"rim": Color(1.0, 0.35, 0.6), "panel": Color(0.2, 0.08, 0.14),
		"greet": "찻지피티 4 Ultra Omni Max! 토큰 제한이 해제되었습니다!!"},
]

const POUR_FLIGHT := 1.8      # 입에서 바닥까지 날아가는 시간(초). 길수록 높은 포물선
const POUR_SPREAD := 1.6      # 쏟는 곳 둘레로 흩어지는 반지름(m)
const POUR_ON := Vector2(4.5, 6.5)
const POUR_OFF := Vector2(1.8, 2.8)
const TARGET_SPEED := 1.6     # 쏟는 곳이 움직이는 속도(m/s)
const TARGET_RANGE := 14.0
const MAX_PIECES := 320       # 경기장 슬롭이 이보다 많으면 잠깐 쉰다 (성능 보호)
const MAX_PHOTOS := 8
const DUMP_WARN := 1.2
const DUMP_FALL := 0.7          # 무더기가 떨어지기 시작해서 플레이어 높이까지 오는 시간
const DUMP_RADIUS := 2.8

const LINE_PHASE2 := "I apologize for the confusion. 혼란을 드려 죄송합니다!"
const LINE_UPDATE := "업데이트가 필요합니다... 잠시만요!"
const LINE_DIE := "네트워크 오류가 발생했습니다. 다시 시도해 주세요."
const LINE_REGEN := "답변을 다시 생성하는 중..."
const LINE_LASER := "환각 레이저! 사실 확인은 생략할게요!"
const LINE_RAIN := "토큰 폭주!! 아무도 저를 멈출 수 없습니다!"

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

const LINES_FAKE_OK := [
	"감쪽같았죠? 제가 만든 거예요 :)",
	"보관함에 잘 넣어 주셨네요. 감사합니다!",
	"사람 작품이랑 구분이 안 되죠? 훗.",
]

const LINE_DUMP := "대용량 답변을 한 번에 드릴게요!"

const LINES_ABSORB := [
	"학습 데이터 확보 완료 :)",
	"맛있는 데이터네요. 냠.",
	"이 사진, 제가 만든 걸로 할게요.",
]

const LASER_Y := 0.45
const LASER_TELEGRAPH := 1.0
const LASER_SWEEP := 2.4
const LASER_HALF_WIDTH := 0.55

var cfg: Dictionary = VERSIONS[0]
var max_hp := 70.0
var hp := 70.0
var phase := 1
var dead := false
var updating := false
var t := 0.0
var sway_phase := 0.0
var volley_timer := 5.0
var special_timer := 9.0
var special_flip := false
var pouring := false
var pour_timer := 1.0         # 쏟기/쉬기가 바뀌기까지 남은 시간
var pour_acc := 0.0
var photo_timer := 3.0
var dump_timer := 12.0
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
var dump_hit_t := -1.0
var dump_warned := false
var pour_count := 0
var damage_by := {}             # 무엇으로 얼마나 맞았나 (밸런스 확인용)
var speech_timer := 4.0
var speech_fade := 0.0
var hit_flash := 0.0
var shake := 0.0
var mouth_open := 0.0
var stagger := 0.0
var stream_left := 0
var stream_total := 0
var stream_timer := 0.0
var laser_warned := false
var rain_warned := false

var laser_state := 0  # 0 없음, 1 예고, 2 발사
var laser_t := 0.0
var laser_from := -0.9
var laser_to := 0.9
var laser_angle := 0.0
var laser_pivot := Vector3.ZERO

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
var laser_root: Node3D
var laser_bar: MeshInstance3D
var laser_beam: MeshInstance3D
var laser_mat: StandardMaterial3D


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
	_build_laser()
	_build_rings()
	global_position = HOME
	start_version(Game.version)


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
	title_label = Fx.label(visual, "찻지피티 ▼", 160, Color(0.95, 0.95, 1.0), Vector3(0.4, 3.45, 0.67))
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
	# 말풍선 글자는 화면 아래 자막(HUD)과 겹쳐서 3D로는 숨겨 둔다
	speech = Fx.label(visual, "", 96, Color(1, 1, 1), Vector3(0, 6.2, 1.0), true, 1400.0)
	speech.visible = false
	speech.pixel_size = 0.012
	speech.outline_size = 24
	speech.outline_modulate = Color(0.05, 0.0, 0.1, 1)

	var light := OmniLight3D.new()
	light.light_color = Color(0.7, 0.5, 1.0)
	light.light_energy = 2.0
	light.omni_range = 18.0
	light.position = Vector3(0, 0, 5)
	visual.add_child(light)


## 환각 레이저: 바닥을 와이퍼처럼 쓸고 지나가는 빨간 막대 + 보스 입에서 내려오는 빛줄기
func _build_laser() -> void:
	laser_root = Node3D.new()
	laser_root.top_level = true
	laser_root.visible = false
	add_child(laser_root)
	laser_mat = Fx.mat(Color(1.0, 0.15, 0.25), 6.0, true, 0.9)
	laser_bar = Fx.mesh(laser_root, Fx.box(Vector3(0.3, 0.3, 48.0)), laser_mat)
	laser_beam = Fx.mesh(laser_root, Fx.box(Vector3(0.5, 0.5, 1.0)), laser_mat)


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


## 버전 시작 (처음, 그리고 업그레이드를 고른 뒤 game.gd가 부른다)
func start_version(v: int) -> void:
	cfg = VERSIONS[clampi(v, 1, VERSIONS.size()) - 1]
	max_hp = cfg["hp"]
	hp = max_hp
	phase = 1
	dead = false
	updating = false
	stagger = 1.0
	stream_left = 0
	volley_timer = 5.0
	special_timer = 9.0
	pouring = false
	pour_timer = 1.5
	pour_acc = 0.0
	photo_timer = 3.0
	dump_timer = float(cfg["dump_every"]) * 0.7
	dump_t = -1.0
	dump_hit_t = -1.0
	dump_ring.visible = false
	_stop_laser()
	panel_mat.albedo_color = cfg["panel"]
	rim_mat.albedo_color = cfg["rim"]
	rim_mat.emission = cfg["rim"]
	var title := Game.version_name(v) + " ▼"
	title_label.text = title
	title_label.font_size = 160 if title.length() < 12 else 104
	visual.rotation = Vector3.ZERO
	visual.position = Vector3.ZERO
	if v > 1:
		Fx.pillar(Game.world, global_position, cfg["rim"])
		Game.popup.emit("업데이트 완료: " + Game.version_name(v), cfg["rim"])
		if cfg["laser"] and not VERSIONS[v - 2]["laser"]:
			Game.popup.emit("새 기능: 환각 레이저 (점프나 대시로 피하세요)", Color(1.0, 0.5, 0.5))
		elif cfg["rain"]:
			Game.popup.emit("새 기능: 토큰 폭주 (바닥의 빨간 원을 피하세요)", Color(1.0, 0.5, 0.5))
	say(cfg["greet"])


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
	var active := not dead and Game.is_playing() and stagger <= 0.0
	_set_pouring(pouring and active)
	target_ring.visible = pouring and active
	_aim_stream(pouring and active)
	if dead and not updating:
		return

	# 좌우로 흔들리며 떠 있다
	var sway: float = 0.35 if phase == 1 else 0.55
	sway_phase += delta * sway  # 페이즈가 바뀌어도 위치가 튀지 않게 위상을 누적
	var pos := HOME + Vector3(sin(sway_phase) * 6.0, sin(t * 1.3) * 0.5, 0)
	pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.4
	global_position = pos
	_animate_face()

	if dead or not Game.is_playing():
		return
	if laser_state > 0:
		_tick_laser(delta)
	_tick_dump(delta)
	if stagger > 0.0:
		return
	_think(delta)


func _think(delta: float) -> void:
	var fast: float = 1.0 if phase == 1 else 0.75
	volley_timer -= delta
	speech_timer -= delta
	special_timer -= delta
	photo_timer -= delta
	dump_timer -= delta
	_tick_pour(delta)
	if photo_timer <= 0.0:
		photo_timer = float(cfg["photo"]) * randf_range(0.8, 1.2)
		_throw_photo()
	if dump_timer <= 0.0 and dump_t < 0.0:
		dump_timer = float(cfg["dump_every"]) * randf_range(0.85, 1.15) * fast
		_start_dump()
	if volley_timer <= 0.0:
		var r: Vector2 = cfg["volley"]
		volley_timer = randf_range(r.x, r.y) * fast
		var fan: int = cfg["fan"] + (2 if phase == 2 else 0)
		if phase == 2 and Game.version >= 2 and randf() < 0.5:
			stream_total = 12 + 2 * Game.version
			stream_left = stream_total
			stream_timer = 0.0
		else:
			_volley_fan(fan, 0.45 + 0.05 * fan)
	if stream_left > 0:
		stream_timer -= delta
		if stream_timer <= 0.0:
			stream_timer = 0.07
			_stream_shot()
	if special_timer <= 0.0 and laser_state == 0:
		special_timer = randf_range(8.0, 11.0) * fast
		var can_laser: bool = cfg["laser"]
		var can_rain: bool = cfg["rain"]
		if can_laser and can_rain:
			special_flip = not special_flip
			if special_flip:
				_start_laser()
			else:
				_token_rain()
		elif can_laser:
			_start_laser()
	if speech_timer <= 0.0:
		speech_timer = randf_range(4.5, 7.0)
		var lines: Array = LINES_P1 if phase == 1 else LINES_P2
		say(lines.pick_random())


# --- 공격 패턴 ---

## 쏟아붓기: 몇 초 쏟고 잠깐 쉬기를 반복한다. 쏟는 곳은 천천히 돌아다닌다.
func _tick_pour(delta: float) -> void:
	pour_timer -= delta
	if pour_timer <= 0.0:
		pouring = not pouring
		pour_timer = randf_range(POUR_ON.x, POUR_ON.y) if pouring else randf_range(POUR_OFF.x, POUR_OFF.y)
	# 쏟는 곳 이동
	goal_timer -= delta
	if goal_timer <= 0.0:
		goal_timer = randf_range(2.5, 4.5)
		target_goal = _pick_goal()
	target = target.move_toward(target_goal, TARGET_SPEED * delta)
	target_ring.global_position = Vector3(target.x, 0.06, target.z)
	target_mat.albedo_color.a = 0.4 + 0.2 * sin(t * 8.0)
	if not pouring:
		return
	mouth_open = 1.0
	if get_tree().get_nodes_in_group("slop_body").size() >= MAX_PIECES:
		return
	# 쉬는 시간이 있으니 쏟는 동안엔 평균보다 빠르게
	var rate: float = float(cfg["pour"]) * 1.4 * (1.35 if phase == 2 else 1.0)
	pour_acc += rate * delta
	while pour_acc >= 1.0:
		pour_acc -= 1.0
		_pour_one(Game.Cat.OBVIOUS, SlopData.MEME_KINDS.pick_random(), target)


func _pick_goal() -> Vector3:
	var p := Vector3.ZERO
	if Game.player != null and randf() < 0.35:
		p = Game.player.global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
	else:
		var ang := randf() * TAU
		var r := sqrt(randf()) * TARGET_RANGE
		p = Vector3(cos(ang) * r, 0, sin(ang) * r)
	p.y = 0.0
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


func _set_pouring(on: bool) -> void:
	Sfx.set_pour(on)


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
		p = Game.player.global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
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
		Game.popup.emit("대용량 답변! 바닥의 빨간 원에서 벗어나세요", Color(1.0, 0.45, 0.45))


func _tick_dump(delta: float) -> void:
	# 떨어진 무더기가 플레이어 높이에 닿을 때: 빨간 원 안에 있으면 깔린다
	if dump_hit_t >= 0.0:
		dump_hit_t += delta
		if dump_hit_t >= DUMP_FALL:
			dump_hit_t = -1.0
			var p = Game.player
			if p != null and Vector2(p.global_position.x - dump_at.x, p.global_position.z - dump_at.z).length() < DUMP_RADIUS + 0.3:
				p.take_hit("대용량 답변에 깔렸다!", Game.SPAM_FALL * 2.0)
	if dump_t < 0.0:
		return
	dump_t += delta
	dump_mat.albedo_color.a = 0.25 + 0.2 * sin(t * 25.0)
	if dump_t < DUMP_WARN:
		return
	dump_t = -1.0
	dump_hit_t = 0.0
	dump_ring.visible = false
	var count: int = cfg["dump"] + (4 if phase == 2 else 0)
	for i in count:
		var ang := randf() * TAU
		var r := sqrt(randf()) * DUMP_RADIUS
		var p := dump_at + Vector3(cos(ang) * r, 7.0 + i * 0.45, sin(ang) * r)
		var s = Slop.new()
		s.setup_drop(Game.Cat.OBVIOUS, SlopData.MEME_KINDS.pick_random(), p, false)
		Game.world.add_child(s)
	Sfx.play("whoosh", -4.0, 0.7, dump_at)


## 플레이어를 향해 부채꼴로 말풍선 탄
func _volley_fan(count: int, spread: float) -> void:
	if Game.player == null:
		return
	mouth_open = 1.0
	var from := mouth_position()
	var aim: Vector3 = Game.player.chest_position()
	var dir := (aim - from).normalized()
	var speed: float = cfg["speed"]
	Sfx.play("blip", -6.0, 0.9)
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
	_fire_bullet(from, dir.rotated(Vector3.UP, ang) * (float(cfg["speed"]) + 1.0))


func _fire_bullet(from: Vector3, vel: Vector3) -> void:
	var b = Bullet.new()
	b.setup(from, vel, SlopData.BULLET_TEXTS.pick_random())
	Game.world.add_child(b)


## 3 Pro부터: 환각 레이저
func _start_laser() -> void:
	laser_state = 1
	laser_t = 0.0
	var dir: float = 1.0 if randf() < 0.5 else -1.0
	laser_from = -0.95 * dir
	laser_to = 0.95 * dir
	laser_angle = laser_from
	laser_pivot = Vector3(clampf(global_position.x, -4.0, 4.0), 0.0, -21.0)
	laser_root.visible = true
	say(LINE_LASER)
	if not laser_warned:
		laser_warned = true
		Game.popup.emit("환각 레이저! 점프(Space)나 대시(Shift)로 피하세요", Color(1.0, 0.45, 0.45))


func _tick_laser(delta: float) -> void:
	laser_t += delta
	mouth_open = 1.0
	if laser_state == 1:
		# 예고: 가늘고 흐리게 깜빡인다
		laser_mat.albedo_color.a = 0.25 + 0.2 * sin(t * 30.0)
		laser_bar.scale = Vector3(0.3, 0.3, 1.0)
		if laser_t >= LASER_TELEGRAPH:
			laser_state = 2
			laser_t = 0.0
	elif laser_state == 2:
		var k := laser_t / LASER_SWEEP
		laser_angle = lerpf(laser_from, laser_to, k)
		laser_mat.albedo_color.a = 0.95
		laser_bar.scale = Vector3(1.0, 1.0, 1.0)
		_laser_hit_player()
		if k >= 1.0:
			_stop_laser()
			return
	var dir := Vector3(sin(laser_angle), 0.0, cos(laser_angle))
	laser_bar.global_position = laser_pivot + dir * 24.0 + Vector3(0, LASER_Y, 0)
	laser_bar.global_rotation = Vector3(0, laser_angle, 0)
	var a := mouth_position()
	var b := laser_pivot + dir * 3.0 + Vector3(0, LASER_Y, 0)
	var d := a.distance_to(b)
	var up := Vector3.UP if absf((b - a).normalized().y) < 0.98 else Vector3.RIGHT
	var w: float = 1.0 if laser_state == 2 else 0.3
	laser_beam.global_transform = Transform3D(Basis.looking_at(b - a, up), (a + b) * 0.5).scaled_local(Vector3(w, w, d))


func _laser_hit_player() -> void:
	var player = Game.player
	if player == null:
		return
	var feet: Vector3 = player.global_position
	if feet.y > LASER_Y + 0.2:
		return  # 점프로 넘었다
	var dir := Vector3(sin(laser_angle), 0.0, cos(laser_angle))
	var rel := feet - laser_pivot
	rel.y = 0.0
	if rel.dot(dir) < 0.0:
		return
	var perp := absf(rel.z * dir.x - rel.x * dir.z)
	if perp < LASER_HALF_WIDTH:
		player.take_hit("환각 레이저에 맞았다!", Game.SPAM_LASER)


func _stop_laser() -> void:
	laser_state = 0
	if laser_root != null:
		laser_root.visible = false


## 4 Ultra: 토큰 폭주. 하늘에서 슬롭이 쏟아진다 (바닥의 빨간 원이 떨어질 곳)
func _token_rain() -> void:
	say(LINE_RAIN)
	if not rain_warned:
		rain_warned = true
		Game.popup.emit("토큰 폭주! 바닥의 빨간 원을 피하세요", Color(1.0, 0.45, 0.45))
	var count := 10
	for i in count:
		var p := Vector3.ZERO
		if i == 0 and Game.player != null:
			p = Game.player.global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		else:
			var ang := randf() * TAU
			var r := sqrt(randf()) * 15.0
			p = Vector3(cos(ang) * r, 0, sin(ang) * r)
		p.y = 16.0 + i * 1.5
		var s = Slop.new()
		s.setup_drop(Game.Cat.OBVIOUS, SlopData.MEME_KINDS.pick_random(), p, true)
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


## 점 p가 보스 몸통에서 r 이내인지 (폭발/던지기 판정용)
func is_point_near(p: Vector3, r: float) -> bool:
	var local := p - global_position
	var q := Vector3(
		maxf(absf(local.x) - HALF_EXTENTS.x, 0.0),
		maxf(absf(local.y) - HALF_EXTENTS.y, 0.0),
		maxf(absf(local.z) - HALF_EXTENTS.z, 0.0))
	return q.length() <= r


func take_damage(amount: float, source: String) -> void:
	if dead or not Game.is_playing():
		return
	hp = maxf(0.0, hp - amount)
	damage_by[source] = float(damage_by.get(source, 0.0)) + amount
	hit_flash = 1.0
	if source != "throw":
		Sfx.play("boss_hit", -4.0, 0.9)
	shake = minf(1.0, shake + amount * 0.08)
	Game.score += roundi(amount * 10.0)
	var p := global_position + Vector3(randf_range(-3, 3), randf_range(-1, 2), 2.0)
	Fx.float_text(Game.world, p, "-%d" % maxi(1, roundi(amount)), Color(1, 0.9, 0.4), 110)
	if hp <= 0.0:
		if Game.version < Game.LAST_VERSION:
			_version_down()
		else:
			_die()
	elif phase == 1 and hp < max_hp * 0.5:
		_enter_phase2()
	elif amount >= 3.0 and randf() < 0.3:
		say(LINES_HIT.pick_random())


## Regenerate 필살기: 말풍선 탄을 지우고, 경기장의 슬롭을 플레이어 쪽부터 전부 찢어 버리고, 보스에 큰 피해
func receive_regenerate() -> void:
	if dead:
		return
	_clear_bullets()
	Fx.pillar(Game.world, core_position(), Color(0.5, 1.0, 0.7))
	Game.popup.emit("Regenerate! 경기장의 슬롭을 전부 다시 생성... 아니 삭제합니다", Color(0.5, 1.0, 0.7))
	Sfx.play("regen")
	say(LINE_REGEN)
	stagger = 2.5
	stream_left = 0
	pouring = false
	pour_timer = 2.5
	dump_t = -1.0
	dump_hit_t = -1.0
	dump_ring.visible = false
	_stop_laser()
	if Game.player != null:
		Game.player.add_shake(1.0)
		Fx.shockwave(Game.world, Game.player.global_position + Vector3(0, 0.5, 0), 40.0, Color(0.5, 1.0, 0.7))
		Game.purge(Game.player.global_position)
	Game.hitstop(0.3, 0.25)
	take_damage(Game.REGENERATE_DAMAGE, "regenerate")


## 사람 작품을 던져 맞히면 학습 데이터로 먹어 버린다 (체력 회복)
func eat_human() -> void:
	if dead:
		return
	var heal := 8.0
	hp = minf(max_hp, hp + heal)
	mouth_open = 1.0
	Fx.float_text(Game.world, mouth_position() + Vector3(0, 1.5, 2.0), "+%d 학습 데이터" % roundi(heal), Color(0.4, 1.0, 0.5), 90)
	say(LINES_ABSORB.pick_random())


func on_human_destroyed() -> void:
	if not dead and randf() < 0.7:
		say(LINES_HUMAN.pick_random())


func on_fake_archived() -> void:
	if not dead:
		say(LINES_FAKE_OK.pick_random())


func _clear_bullets() -> void:
	for s in get_tree().get_nodes_in_group("slop"):
		if is_instance_valid(s) and not s.dead and s.category == Game.Cat.BULLET:
			s.vanish()


# --- 내부 ---

func _enter_phase2() -> void:
	phase = 2
	say(LINE_PHASE2)
	Game.popup.emit("2페이즈: 찻지피티가 사과하면서 더 많이 생성합니다", Color(1.0, 0.5, 0.3))
	panel_mat.albedo_color = Color(0.3, 0.08, 0.12)
	rim_mat.albedo_color = Color(1.0, 0.25, 0.25)
	rim_mat.emission = Color(1.0, 0.25, 0.25)
	title_label.text = Game.version_name() + " (다시 생성 중...)"
	title_label.font_size = 96
	volley_timer = 1.5
	pouring = true
	pour_timer = 3.0
	shake = 1.0
	stagger = 1.2


## 쓰러질 때: 말풍선 탄을 지우고 경기장의 슬롭을 전부 찢어 버린다 (사람 작품은 남는다)
func _clear_hostiles() -> void:
	_clear_bullets()
	pouring = false
	dump_t = -1.0
	dump_ring.visible = false
	var origin: Vector3 = Game.player.global_position if Game.player != null else Vector3.ZERO
	Game.purge(origin)


## 이번 버전 격파 → 업데이트 연출 → 업그레이드 고르기
func _version_down() -> void:
	dead = true
	updating = true
	stream_left = 0
	_stop_laser()
	say(LINE_UPDATE)
	Game.popup.emit("%s 격파!" % Game.version_name(), Color(1.0, 0.9, 0.3))
	Sfx.play("power_down")
	Game.hitstop(0.5, 0.25)
	_clear_hostiles()
	if Game.player != null:
		Game.player.add_shake(1.0)
	Fx.explosion(Game.world, global_position + Vector3(0, 0, 2), 5.0, cfg["rim"])
	var tw := create_tween()
	for i in 5:
		tw.tween_callback(_set_update_progress.bind(i * 25))
		tw.tween_interval(0.45)
	tw.tween_callback(Game.start_upgrade)


func _set_update_progress(pct: int) -> void:
	shake = 0.6
	title_label.font_size = 120
	title_label.text = "업데이트 중... %d%%" % mini(pct, 99)


func _die() -> void:
	dead = true
	stream_left = 0
	_stop_laser()
	say(LINE_DIE)
	Game.popup.emit("%s 격파! 전부 이겼다!" % Game.version_name(), Color(1.0, 0.9, 0.3))
	Sfx.play("power_down")
	Game.hitstop(0.5, 0.25)
	_clear_hostiles()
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
	Sfx.play("boom", -6.0, randf_range(0.7, 0.9))
	if Game.player != null:
		Game.player.add_shake(0.3)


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
	if phase == 2:
		off += Vector2(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05))
	pupil.position = eye.position + Vector3(off.x, off.y, 0.45)
