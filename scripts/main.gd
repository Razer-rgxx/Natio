extends Node2D
## 판 만들기와 물체 불러내기. 새 판마다 world를 통째로 새로 만든다.

const HudScript := preload("res://scripts/hud.gd")
const CursorScript := preload("res://scripts/cursor.gd")
const ArenaScript := preload("res://scripts/arena.gd")
const FxScript := preload("res://scripts/fx.gd")
const HandScript := preload("res://scripts/hand.gd")
const EventsScript := preload("res://scripts/events.gd")

var world: Node2D
var arena: Node2D
var camera: Camera2D
var hud: CanvasLayer
var cursor: Node2D
var pause_win: Node = null
var pause_cd := 0.0
var last_alarm := 0
var alarm_flash := 0.0
var force_event := ""          # 자동 테스트용: 다음 알람 이벤트를 정해 둔다


func _ready() -> void:
	Game.main = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	camera = Camera2D.new()
	camera.position = Vector2(Game.W, Game.H) * 0.5
	add_child(camera)
	camera.make_current()
	hud = HudScript.new()
	add_child(hud)
	var cl := CanvasLayer.new()
	cl.layer = 100
	add_child(cl)
	cursor = CursorScript.new()
	cl.add_child(cursor)
	Game.set_volume(Game.volume)
	build_world(true)
	Game.set_state(Game.State.TITLE)


## title = 시작 화면: 바닥, 사람, 제목 글자, 시작 창만. 광고창·체력바는 시작해야 뜬다.
func build_world(title: bool) -> void:
	if world != null:
		pause_win = null
		remove_child(world)
		world.queue_free()
	world = Node2D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	move_child(world, 0)
	Game.world = world
	Game.enrage_timer = null
	pause_cd = 0.0
	pause_win = null
	last_alarm = 0
	alarm_flash = 0.0

	arena = ArenaScript.new()
	world.add_child(arena)
	Game.boss = null
	Game.builder = null
	Game.events = null
	Game.boss_bar = null
	Game.hp_bar = null
	Game.volume_slider = null
	if not title:
		Game.boss = Boss.new()
		Game.boss.position = Vector2(Game.W * 0.5, Boss.HOME_Y)   # 넣기 전에 자리를 잡아야 (0,0)에서 미끄러져 오지 않는다
		world.add_child(Game.boss)
		Game.boss_bar = BossBar.new()
		world.add_child(Game.boss_bar)
	Game.player = Player.new()
	Game.player.position = Vector2(Game.W * 0.5, Game.floor_y - Player.SIZE.y * 0.5)
	world.add_child(Game.player)
	if not title:
		Game.hp_bar = HpBar.new()
		world.add_child(Game.hp_bar)
		Game.volume_slider = VolumeSlider.new()
		world.add_child(Game.volume_slider)
		Game.builder = Builder.new()
		world.add_child(Game.builder)
	Game.fx = FxScript.new()
	world.add_child(Game.fx)
	if not title:
		Game.events = EventsScript.new()
		world.add_child(Game.events)
	Game.hand = HandScript.new()
	world.add_child(Game.hand)
	if title:
		_build_title()
	else:
		spawn_clipped(-1.0, 196.0)
		# 처음부터 바닥에 광고 두 장이 널브러져 있다 (밟고 올라가거나, 들어서 막거나, 던지거나)
		for x in [150.0, 500.0]:
			var p := PopupAd.new()
			p.floating = false
			p.position = Vector2(x, Game.floor_y - PopupAd.SZ.y * 0.5)
			p.rotation = randf_range(-0.05, 0.05)
			spawn(p)
			p.open_k = 1.0
		# 오른쪽 위에는 창이 하나 떠 있다 (판마다 다른 종류)
		spawn_popup(Vector2(500, 186), Vector2.ZERO, start_kind(), true)


## 제목 글자 하나하나가 물체다. 건드리기 전까지는 그 자리에 떠 있다.
func _build_title() -> void:
	var name_s := Game.TITLE
	var gap := 2.0
	var space := 12.0
	var widths := []
	var total := 0.0
	for c in name_s:
		var w := space if c == " " else Px.text_size(c, 36, Game.font_bold).x + 2.0
		widths.append(w)
		total += w + gap
	total -= gap
	var x := Game.W * 0.5 - total * 0.5
	for i in name_s.length():
		var c := name_s[i]
		if c != " ":
			var col := Game.RED if c == "9" else Game.TEXT
			var l := Letter.make_logo(c, col)
			l.position = Vector2(x + widths[i] * 0.5, 96.0)
			world.add_child(l)
		x += widths[i] + gap
	var sw := StartWindow.new()
	sw.position = Vector2(Game.W * 0.5, 186.0)
	world.add_child(sw)


func spawn(n: Node) -> void:
	if world != null:
		world.add_child(n)


## 맞아서 튀어나오는 빨간 숫자
func spawn_pending(v: int, at: Vector2, from: Vector2) -> void:
	var n := DmgNumber.make(str(v), DmgNumber.PENDING)
	n.position = at
	spawn(n)
	var side := signf(at.x - from.x)
	if side == 0.0:
		side = 1.0 if randf() < 0.5 else -1.0
	n.linear_velocity = Vector2(side * randf_range(20.0, 75.0), randf_range(-250.0, -215.0))
	n.angular_velocity = randf_range(-2.0, 2.0)
	# 처음 보는 빨간 숫자는 천천히 떨어지고 마우스 그림이 붙는다
	if Game.show_hint("catch", n, "lmb", Vector2(0, -16), func(): return Game.stats.caught > 0, func(): return n.is_in_group("pending")):
		n.gravity_scale *= 0.5


func spawn_cool_bar(pos: Vector2, p: Node) -> void:
	var b := CoolBar.new()
	b.position = pos
	b.player = p
	spawn(b)


func spawn_enrage_timer() -> void:
	if is_instance_valid(Game.enrage_timer):
		return
	Game.enrage_timer = EnrageTimer.new()
	spawn(Game.enrage_timer)
	Sfx.play("popup", -4.0, 0.8)


## 창 하나 띄우기. kind = 창 종류 (popup_ad.gd KINDS). force면 개수 제한을 안 본다
func spawn_popup(at := Vector2.INF, vel := Vector2.ZERO, kind := "ad", force := false) -> PopupAd:
	if not force and get_tree().get_nodes_in_group("popup").size() >= PopupAd.MAX_POPUPS:
		return null
	var p := PopupAd.new()
	p.kind = kind
	p.position = at if at != Vector2.INF else Vector2(randf_range(60.0, Game.W - 60.0), randf_range(70.0, 230.0))
	spawn(p)
	p.linear_velocity = vel
	Sfx.play("popup", -2.0, randf_range(0.9, 1.2))
	return p


## 화면 가장자리에 반쯤 잘려 끼어 있는 창
func spawn_clipped(side: float, y: float) -> void:
	spawn(ClippedWindow.make(side, y))


## 처음부터 떠 있는 창: 광고 말고 1등급 창 아무거나
func start_kind() -> String:
	var pool: Array = PopupAd.TIER1.duplicate()
	pool.erase("ad")
	return pool.pick_random()


## 이번 알람에 뜰 창 두 개. 30초엔 1등급 창만, 1분부터 2등급(배터리·백신·카메라·연결 끊김)도 섞인다.
## 튼튼한 창: 1분에 작업 관리자, 2분에 레지스트리 편집기, 그 뒤로는 세 번에 한 번쯤 (이미 떠 있으면 안 나온다)
func alarm_kinds(n: int) -> Array:
	var pool: Array = PopupAd.TIER1.duplicate()
	pool.erase("ad")
	if n >= 2:
		pool.append_array(PopupAd.TIER2)
	pool.shuffle()
	var out := [pool[0], pool[1]]
	var elites := get_tree().get_nodes_in_group("popup").filter(func(p): return PopupAd.ELITES.has(p.kind))
	if n == 2:
		out[0] = "taskmgr"
	elif n == 4:
		out[0] = "registry"
	elif n >= 5 and n % 3 == 2 and elites.is_empty():
		out[0] = PopupAd.ELITES.pick_random()
	return out


## 시계의 역습: 30초마다 알람이 울리고, 시스템 이벤트가 하나 터지고 (events.gd),
## 시계에서 창이 두 개 튀어나온다 (부수면 새 부품)
func _clock_alarm(n: int) -> void:
	alarm_flash = 1.6
	Sfx.play("alarm", -4.0, 1.3)
	var kinds := alarm_kinds(n)
	for i in kinds.size():
		spawn_popup(Vector2(Game.W - 70.0 - i * 40.0, Game.floor_y - 40.0), Vector2(randf_range(-120.0, -40.0), randf_range(-260.0, -200.0)), kinds[i])
	if is_instance_valid(Game.events):
		var ev: String = force_event if force_event != "" else Game.events.pick()
		force_event = ""
		Game.events.start(ev)


func spawn_big(x: float) -> void:
	var n := DmgNumber.make("999", DmgNumber.PENDING, true)
	n.add_to_group("big")
	n.position = Vector2(clampf(x, 40.0, Game.W - 40.0), 56.0)
	spawn(n)
	n.angular_velocity = randf_range(-0.5, 0.5)
	Game.show_hint("rip", n, "rmb", Vector2(0, -24), func(): return Game.stats.ripped > 0)


## GAME OVER 글자를 떨어뜨린다. OVER는 천천히 (살아날 때마다 빨라진다)
func spawn_letters(fall_mult: float) -> void:
	var word := "GAMEOVER"
	var x0 := Game.W * 0.5 - 108.0
	for i in word.length():
		var over := i >= 4
		var l := Letter.make(word[i], over, fall_mult)
		var gap := 24.0 if i < 4 else 24.0
		l.position = Vector2(x0 + i * gap + (16.0 if over else 0.0), 64.0 + (randf_range(-4.0, 4.0) if over else 0.0))
		spawn(l)
		l.add_to_group("letter")


func on_revive() -> void:
	# 남은 글자는 잠깐 굴러다니다 사라지는 잡동사니가 된다
	for l in get_tree().get_nodes_in_group("letter"):
		if is_instance_valid(l):
			l.life = 8.0
			l.is_over = false
			l.gravity_scale = 0.6
			l.linear_damp = 0.2
	for n in get_tree().get_nodes_in_group("pending"):
		n.queue_free()


# --- 일시정지 창 ---

func _unhandled_input(event: InputEvent) -> void:
	if Game.state == Game.State.TITLE and event is InputEventKey and event.pressed and not event.echo \
			and (event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER):
		Sfx.play("click")
		Game.start_run()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		if get_tree().paused:
			Game.real_pause(false)
		elif Game.state == Game.State.PLAYING:
			toggle_pause_window()
		get_viewport().set_input_as_handled()


func toggle_pause_window() -> void:
	if is_instance_valid(pause_win):
		pause_win.close()
		return
	if pause_cd > 0.0:
		if Game.fx:
			Game.fx.float_text(Vector2(Game.W * 0.5, 70.0), "일시정지 %d초 뒤에" % ceili(pause_cd), Game.DIM)
		Sfx.play("blip", -6.0, 0.7)
		return
	pause_win = PauseWindow.new()
	pause_win.position = Vector2(Game.W * 0.5, 80.0)
	spawn(pause_win)
	Sfx.play("drop")


func on_pause_gone(w: Node) -> void:
	if w == pause_win:
		pause_win = null
		pause_cd = Game.PAUSE_COOLDOWN


func _process(delta: float) -> void:
	if not get_tree().paused:
		pause_cd = maxf(0.0, pause_cd - delta)
		alarm_flash = maxf(0.0, alarm_flash - delta)
		if Game.state == Game.State.PLAYING:
			var n := int(Game.play_time / Game.ALARM_EVERY)
			if n > last_alarm:
				last_alarm = n
				_clock_alarm(n)
