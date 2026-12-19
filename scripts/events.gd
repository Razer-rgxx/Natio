extends Node2D
## 시계 알람마다 하나씩 터지는 시스템 이벤트, 그리고 화면 전체를 덮는 것들 (정전, 배터리 부족 어둡게, 블루스크린, 되감기, 큰 글씨).
## 알람 이벤트는 바로 전 것과 안 겹치게 아무거나:
##   update   업데이트: 작업 표시줄이 부풀어 바닥이 올라온다
##   ad_rush  광고 폭주: 광고 팝업이 우르르 (부수면 광고창이 깎이니까 기회이기도)
##   blackout 정전: 마우스 둘레와 내 둘레만 보인다
##   gravity  무중력: 바닥에 있던 게 둥실 뜨고, 나도 높이 뛴다
##   jackpot  진짜 당첨: 도망 다니는 금색 창. 잡으면 부품이 쏟아진다
##   recycle  휴지통 역류: 휴지통이 부품을 토해 낸다

const EVENTS := ["update", "ad_rush", "blackout", "gravity", "jackpot", "recycle"]
const NAMES := {
	"update": "업데이트", "ad_rush": "광고 폭주", "blackout": "정전", "gravity": "무중력",
	"jackpot": "진짜 당첨?", "recycle": "휴지통 역류",
}
const BLACKOUT_TIME := 6.0
const GRAVITY_TIME := 7.0
const LOW_G := 0.15          # 무중력 때 물체 중력 배율
const LOW_G_PLAYER := 0.4
const BSOD_TIME := 1.3
const BSOD_HIT := 0.85       # 이때 100%가 되면서 쾅
const BANNER_TIME := 1.4
const BLUE := Color(0.12, 0.33, 0.82)

const SHADER := """
shader_type canvas_item;
uniform vec2 a = vec2(0.0);
uniform vec2 b = vec2(0.0);
uniform float ra = 50.0;
uniform float rb = 30.0;
uniform float k = 1.0;
varying vec2 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
void fragment() {
	vec2 p = floor(wp / 2.0) * 2.0 + 1.0;
	float d = min(length(p - a) / ra, length(p - b) / rb);
	float alpha = 0.96;
	if (d < 1.0) {
		alpha = 0.0;
	} else if (d < 1.3) {
		float chk = mod(floor(wp.x / 2.0) + floor(wp.y / 2.0), 2.0);
		alpha = chk > 0.5 ? 0.96 : 0.5;
	}
	COLOR = vec4(0.01, 0.01, 0.03, alpha * k);
}
"""

var last := ""
var now_kind := ""
var dark_t := 0.0
var grav_t := 0.0
var dim := 0.0
var bsod_t := 0.0
var bsod_power := 1.0
var bsod_hit := false
var rewind_t := 0.0
var banners: Array = []      # [글자, 색, 지난 시간]
var dark: Node2D
var dark_mat: ShaderMaterial


func _ready() -> void:
	z_index = 50
	dark = Node2D.new()
	dark.z_index = -1
	dark_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	dark_mat.shader = sh
	dark.material = dark_mat
	dark.visible = false
	dark.draw.connect(func(): dark.draw_rect(Rect2(-40, -40, Game.W + 80, Game.H + 80), Color.WHITE))
	add_child(dark)


func _exit_tree() -> void:
	_set_gravity(1.0)


## 바로 전 것과 다른 아무 이벤트
func pick() -> String:
	var opts := EVENTS.filter(func(e): return e != last)
	return opts.pick_random()


func start(kind: String) -> void:
	last = kind
	now_kind = kind
	Game.stats.events += 1
	banner(NAMES.get(kind, kind), _col(kind))
	var m = Game.main
	match kind:
		"update":
			Game.say("%s 알림: 업데이트하고 광고 보기" % Game.clock_text(Game.play_time))
			if is_instance_valid(m.arena):
				m.arena.start_update()
		"ad_rush":
			Game.say("광고 폭주!! 지금 다 보세요")
			for i in 4:
				get_tree().create_timer(0.15 + i * 0.18, false).timeout.connect(_rush_one)
		"blackout":
			Game.say("절전 모드로 전환합니다")
			dark_t = BLACKOUT_TIME
			Sfx.play("drop", -2.0, 0.5)
		"gravity":
			Game.say("물리 엔진 업데이트 중...")
			low_gravity(GRAVITY_TIME)
		"jackpot":
			Game.say("진짜 당첨 이벤트 (진짜임)")
			m.spawn_popup(Vector2(randf_range(120.0, Game.W - 120.0), 90.0), Vector2(randf_range(-60.0, 60.0), 40.0), "jackpot", true)
			Sfx.play("fanfare", -6.0, 1.4)
		"recycle":
			Game.say("휴지통을 비우지 못했습니다")
			var at: Vector2 = m.arena.trash_area.position if is_instance_valid(m.arena) else Vector2(22, 108)
			for i in 4:
				var p := Part.make(Part.random_common(), at + Vector2(6, -6), Vector2(randf_range(80.0, 260.0), randf_range(-280.0, -120.0)))
				m.spawn(p)
			Sfx.play("crunch", -2.0, 0.8)
			if Game.fx:
				Game.fx.burst(at, Game.LINE, 12, 140.0)


func _col(kind: String) -> Color:
	match kind:
		"ad_rush": return Game.PINK
		"blackout": return Game.DIM
		"gravity": return Game.BLUE
		"jackpot": return Game.ACCENT
		"recycle": return Game.GREEN
	return Game.LINE


func _rush_one() -> void:
	if Game.state != Game.State.PLAYING or get_tree().get_nodes_in_group("popup").size() >= PopupAd.MAX_POPUPS + 2:
		return
	Game.main.spawn_popup(Vector2(Game.W - 70.0, Game.floor_y - 40.0), Vector2(randf_range(-260.0, -60.0), randf_range(-300.0, -180.0)), "ad", true)


## 무중력: 물체 중력을 확 줄이고, 바닥에 있던 것들을 살짝 띄운다
func low_gravity(sec: float) -> void:
	grav_t = maxf(grav_t, sec)
	_set_gravity(LOW_G)
	Game.grav_k = LOW_G_PLAYER
	for o in get_tree().get_nodes_in_group("ui_body"):
		if not is_instance_valid(o) or o.held or o.freeze or o.is_queued_for_deletion() or o.get("floating"):
			continue
		o.sleeping = false
		o.linear_velocity += Vector2(randf_range(-40.0, 40.0), -randf_range(70.0, 150.0))
		o.angular_velocity += randf_range(-2.0, 2.0)


func _set_gravity(k: float) -> void:
	if not is_inside_tree():
		return
	var g: float = ProjectSettings.get_setting("physics/2d/default_gravity", 980.0)
	PhysicsServer2D.area_set_param(get_world_2d().space, PhysicsServer2D.AREA_PARAM_GRAVITY, g * k)


## 블루스크린 앱
func bsod(power: float) -> void:
	bsod_t = BSOD_TIME
	bsod_power = power
	bsod_hit = false
	Sfx.play("error", 0.0, 0.5)
	for b in get_tree().get_nodes_in_group("bullet"):
		if is_instance_valid(b):
			b.queue_free()


func _bsod_boom() -> void:
	bsod_hit = true
	Sfx.play("slam", 2.0, 0.7)
	Game.hitstop(0.1, 0.05)
	var b = Game.boss
	if is_instance_valid(b) and b.is_open():
		b.take_hit(roundi(60 * bsod_power), b.global_position, 0.0)
		b.force_stun()
	for p in get_tree().get_nodes_in_group("popup"):
		if is_instance_valid(p) and not p.crushed and p.kind == "ad":
			p.crush("충돌", true, true)
	if Game.fx:
		Game.fx.shake(8.0)
		Game.fx.flash(Color(1, 1, 1), 0.2)


## 실행 취소 앱: 잠깐 되감기 줄무늬
func rewind() -> void:
	rewind_t = 0.6


## 화면 한가운데 큰 글씨 띠
func banner(text: String, col: Color) -> void:
	banners.append([text, col, 0.0])
	if banners.size() > 2:
		banners.pop_front()


func _process(delta: float) -> void:
	var playing := Game.state == Game.State.PLAYING
	if dark_t > 0.0:
		dark_t -= delta
	dark.visible = dark_t > 0.0
	if dark.visible:
		var k := minf(1.0, (BLACKOUT_TIME - dark_t) * 4.0) * minf(1.0, dark_t * 2.0)
		dark_mat.set_shader_parameter("a", Game.hand.mouse if is_instance_valid(Game.hand) else Vector2.ZERO)
		dark_mat.set_shader_parameter("b", Game.player.global_position if is_instance_valid(Game.player) else Vector2.ZERO)
		dark_mat.set_shader_parameter("k", k)
		dark.queue_redraw()
	if grav_t > 0.0:
		grav_t -= delta
		if grav_t <= 0.0:
			_set_gravity(1.0)
			Game.grav_k = 1.0
	# 배터리 부족 창이 떠 있으면 어둡게
	var nb := 0
	if playing:
		for p in get_tree().get_nodes_in_group("popup"):
			if is_instance_valid(p) and p.kind == "battery" and not p.crushed:
				nb += 1
	dim = move_toward(dim, minf(0.55, 0.32 * nb), delta * 0.4)
	if bsod_t > 0.0:
		bsod_t -= delta
		if not bsod_hit and BSOD_TIME - bsod_t >= BSOD_HIT:
			_bsod_boom()
	rewind_t = maxf(0.0, rewind_t - delta)
	for bn in banners:
		bn[2] += delta
	banners = banners.filter(func(bn): return bn[2] < BANNER_TIME)
	queue_redraw()


func _draw() -> void:
	var full := Rect2(-40, -40, Game.W + 80, Game.H + 80)
	if dim > 0.01:
		draw_rect(full, Color(0.01, 0.01, 0.04, dim))
	if rewind_t > 0.0:
		var k := rewind_t / 0.6
		draw_rect(full, Color(Game.BLUE, 0.12 * k))
		var y := fmod(Game.now * 300.0, 6.0)
		while y < Game.H:
			draw_rect(Rect2(0, y, Game.W, 1), Color(1, 1, 1, 0.12 * k))
			y += 6.0
		Px.text_outline(self, Vector2(16, 40), "◀◀ 되감는 중", 12, Color(Game.TEXT, k), Game.font_bold, Vector2(1, 1))
	for bn in banners:
		_draw_banner(bn)
	if bsod_t > 0.0:
		var a := minf(1.0, bsod_t / 0.15)
		draw_rect(full, Color(BLUE, 0.97 * a))
		var pct := clampi(int((BSOD_TIME - bsod_t) / BSOD_HIT * 100.0), 0, 100)
		var c := Color(Game.TEXT, a)
		Px.text(self, Vector2(70, 70), ":(", 36, c, Game.font_bold)
		Px.text(self, Vector2(70, 130), "PC에 문제가 생겨 광고를 다시 시작해야 합니다.", 12, c, Game.font)
		Px.text(self, Vector2(70, 156), "%d%% 완료" % pct, 12, c, Game.font)
		Px.text(self, Vector2(70, 200), "중지 코드: AD_NOT_CLOSING", 10, Color(c, 0.7 * a), Game.font_small)


func _draw_banner(bn: Array) -> void:
	var t: float = bn[2]
	var col: Color = bn[1]
	var text: String = bn[0]
	var slide := 0.0
	if t < 0.12:
		slide = -(1.0 - t / 0.12) * Game.W
	elif t > BANNER_TIME - 0.15:
		slide = (t - (BANNER_TIME - 0.15)) / 0.15 * Game.W
	var y := 210.0
	var band := Rect2(slide, y - 16.0, Game.W, 32)
	draw_rect(band, Color(0.02, 0.01, 0.05, 0.8))
	draw_rect(Rect2(band.position, Vector2(band.size.x, 2)), col)
	draw_rect(Rect2(band.position + Vector2(0, band.size.y - 2.0), Vector2(band.size.x, 2)), col)
	var ts := Px.text_size(text, 24, Game.font_bold)
	Px.text_outline(self, Vector2(roundf(Game.W * 0.5 - ts.x * 0.5 + slide), y - ts.y * 0.5), text, 24, col, Game.font_bold, Vector2(2, 2))
