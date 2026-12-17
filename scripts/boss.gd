extends Area3D
## 보스 "찻지피티". 거대한 챗봇 창 모양. 슬롭을 뱉고, 말풍선 탄막을 쏘고, 쉴 새 없이 떠든다.
##
## 버전업: 찻지피티 1 → 2 Turbo → 3 Pro → 4 Ultra Omni Max.
##   한 버전을 쓰러뜨리면 "업데이트 중..." 뒤에 프롬프트 카드(업그레이드)를 고르고 다음 버전과 싸운다.
##   3 Pro부터 환각 레이저(바닥을 쓸고 지나가는 레이저, 점프나 대시로 피함),
##   4 Ultra부터 토큰 폭주(하늘에서 슬롭이 쏟아짐, 바닥의 빨간 원을 피함).
## 각 버전마다 체력 50% 아래로 내려가면 "I apologize for the confusion"과 함께 2페이즈.

const Fx := preload("res://scripts/fx.gd")
const Slop := preload("res://scripts/slop.gd")
const Bullet := preload("res://scripts/bullet.gd")
const SlopData := preload("res://scripts/slop_data.gd")

const HOME := Vector3(0, 9.5, -27)
const SCALE := 1.6  # 거대 보스 느낌. 모델 크기는 그대로 두고 통째로 키운다
const HALF_EXTENTS := Vector3(5.5, 4.0, 0.8) * SCALE

## 버전별 설정. spit/volley/special = 다음 공격까지 걸리는 시간 범위(초)
const VERSIONS := [
	{"hp": 50.0, "spit": Vector2(2.2, 3.0), "volley": Vector2(3.6, 4.6), "fan": 5, "speed": 11.0,
		"stream": false, "laser": false, "rain": false, "max_obvious": 6,
		"rim": Color(0.6, 0.35, 1.0), "panel": Color(0.14, 0.14, 0.18),
		"greet": "무엇이든 물어보세요! ...아, 슬롭이요? 물론이죠!"},
	{"hp": 80.0, "spit": Vector2(1.8, 2.5), "volley": Vector2(3.0, 4.0), "fan": 7, "speed": 12.5,
		"stream": true, "laser": false, "rain": false, "max_obvious": 8,
		"rim": Color(0.25, 0.75, 1.0), "panel": Color(0.1, 0.15, 0.2),
		"greet": "찻지피티 2 Turbo입니다! 더 빠르게, 더 많이 생성합니다!"},
	{"hp": 110.0, "spit": Vector2(1.6, 2.2), "volley": Vector2(2.8, 3.6), "fan": 7, "speed": 13.0,
		"stream": true, "laser": true, "rain": false, "max_obvious": 9,
		"rim": Color(1.0, 0.75, 0.25), "panel": Color(0.18, 0.15, 0.1),
		"greet": "찻지피티 3 Pro. 이제 사실 확인 없이 바로 답합니다."},
	{"hp": 150.0, "spit": Vector2(1.3, 1.9), "volley": Vector2(2.4, 3.2), "fan": 9, "speed": 14.0,
		"stream": true, "laser": true, "rain": true, "max_obvious": 11,
		"rim": Color(1.0, 0.35, 0.6), "panel": Color(0.2, 0.08, 0.14),
		"greet": "찻지피티 4 Ultra Omni Max! 토큰 제한이 해제되었습니다!!"},
]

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
var max_hp := 50.0
var hp := 50.0
var phase := 1
var dead := false
var updating := false
var t := 0.0
var sway_phase := 0.0
var spit_timer := 2.0
var volley_timer := 3.5
var special_timer := 7.0
var special_flip := false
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


## 환각 레이저: 바닥을 와이퍼처럼 쓸고 지나가는 빨간 막대 + 보스 입에서 내려오는 빛줄기
func _build_laser() -> void:
	laser_root = Node3D.new()
	laser_root.top_level = true
	laser_root.visible = false
	add_child(laser_root)
	laser_mat = Fx.mat(Color(1.0, 0.15, 0.25), 6.0, true, 0.9)
	laser_bar = Fx.mesh(laser_root, Fx.box(Vector3(0.3, 0.3, 48.0)), laser_mat)
	laser_beam = Fx.mesh(laser_root, Fx.box(Vector3(0.5, 0.5, 1.0)), laser_mat)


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
	spit_timer = 1.5
	volley_timer = 3.0
	special_timer = 6.0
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
	if stagger > 0.0:
		return
	_think(delta)


func _think(delta: float) -> void:
	var fast: float = 1.0 if phase == 1 else 0.7
	spit_timer -= delta
	volley_timer -= delta
	speech_timer -= delta
	special_timer -= delta
	if spit_timer <= 0.0:
		var r: Vector2 = cfg["spit"]
		spit_timer = randf_range(r.x, r.y) * fast
		_spit()
	if volley_timer <= 0.0:
		var r: Vector2 = cfg["volley"]
		volley_timer = randf_range(r.x, r.y) * fast
		var fan: int = cfg["fan"] + (2 if phase == 2 else 0)
		if phase == 2 and cfg["stream"] and randf() < 0.5:
			stream_total = 14 + 2 * Game.version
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
		special_timer = randf_range(7.0, 10.0) * fast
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

## 노골적 슬롭을 입에서 뱉어 경기장 아무 데나 떨어뜨린다
func _spit() -> void:
	if _count_obvious() >= int(cfg["max_obvious"]):
		return
	mouth_open = 1.0
	var ang := randf() * TAU
	var r := sqrt(randf()) * 13.0
	var target := Vector3(cos(ang) * r, randf_range(1.6, 2.8), sin(ang) * r)
	var s = Slop.new()
	s.setup_launch(Game.Cat.OBVIOUS, SlopData.OBVIOUS_KINDS.pick_random(), mouth_position(), target, 1.2)
	Game.world.add_child(s)


func _count_obvious() -> int:
	var count := 0
	for s in get_tree().get_nodes_in_group("slop_body"):
		if not s.dead and s.category == Game.Cat.OBVIOUS:
			count += 1
	return count


## 플레이어를 향해 부채꼴로 말풍선 탄
func _volley_fan(count: int, spread: float) -> void:
	if Game.player == null:
		return
	mouth_open = 1.0
	var from := mouth_position()
	var target: Vector3 = Game.player.chest_position()
	var dir := (target - from).normalized()
	var speed: float = cfg["speed"]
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
		player.take_hit("환각 레이저에 맞았다! 하트 -1")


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
	var count := 7
	for i in count:
		if _count_obvious() >= 18:
			break
		var p := Vector3.ZERO
		if i == 0 and Game.player != null:
			p = Game.player.global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		else:
			var ang := randf() * TAU
			var r := sqrt(randf()) * 15.0
			p = Vector3(cos(ang) * r, 0, sin(ang) * r)
		p.y = 16.0 + i * 1.5
		var s = Slop.new()
		s.setup_rain(SlopData.OBVIOUS_KINDS.pick_random(), p)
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
		if Game.version < Game.LAST_VERSION:
			_version_down()
		else:
			_die()
	elif phase == 1 and hp < max_hp * 0.5:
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
	_stop_laser()
	if Game.player != null:
		Game.player.add_shake(1.0)
	take_damage(Game.REGENERATE_DAMAGE, "regenerate")


func absorb_slop(amount: float, cat: int) -> void:
	if dead:
		return
	hp = minf(max_hp, hp + amount)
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
	title_label.text = Game.version_name() + " (다시 생성 중...)"
	title_label.font_size = 96
	spit_timer = 0.6
	volley_timer = 1.2
	shake = 1.0
	stagger = 1.2


func _clear_hostiles() -> void:
	for s in get_tree().get_nodes_in_group("slop"):
		if is_instance_valid(s) and not s.dead and s.category != Game.Cat.HUMAN:
			s.vanish()


## 이번 버전 격파 → 업데이트 연출 → 업그레이드 고르기
func _version_down() -> void:
	dead = true
	updating = true
	stream_left = 0
	_stop_laser()
	say(LINE_UPDATE)
	Game.popup.emit("%s 격파!" % Game.version_name(), Color(1.0, 0.9, 0.3))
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
