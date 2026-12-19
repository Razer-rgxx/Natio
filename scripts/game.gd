extends Node
## 전역 상태, 규칙 숫자, 글꼴. 오토로드 이름은 "Game".
## 밸런스를 바꾸고 싶으면 아래 상수부터 건드리면 된다.
##
## 규칙 요약:
##   화면 위 UI는 전부 물리 물체다. 마우스(손)로 잡고, 끌고, 던진다.
##   맞으면 체력이 바로 깎이지 않고 빨간 데미지 숫자가 튀어나온다. 그 숫자가 바닥에 닿아야 깎인다.
##   바닥에 닿기 전에 잡으면 노란 숫자(내 것)가 되고, 광고창에 던지면 그 숫자만큼 들어간다.
##   체력바를 떼서 방패로 막으면 막은 데미지의 절반만큼 체력바가 잘려 나간다. 잘린 조각은 도로 붙일 수 있다.
##   체력이 0이 되면 GAME OVER 글자가 떨어진다. OVER 네 글자를 바닥에 닿기 전에 다 부수면 피 1로 살아난다.

signal state_changed(s: int)
signal said(text: String)        # 광고창이 하는 말 (화면 위 자막)
signal hp_changed
signal hurt_flash
signal paused_changed(on: bool)

enum State { TITLE, PLAYING, DYING, WON, RESULT }

# --- 물리 레이어 (비트값) ---
const L_WORLD := 1
const L_PLAYER := 2
const L_SOLID := 4      # 체력바, 일시정지 창, 광고 팝업, 글자처럼 큰 UI (밟을 수 있다)
const L_SMALL := 8      # 데미지 숫자, 체력 조각 (몸에는 안 부딪힌다)
const L_BOSS := 16
const L_BULLET := 32
const L_POINTER := 64   # 마우스로 누르기만 하는 곳 (광고창 X, 광고 체력바 끝)
## UI끼리, 그리고 바닥·벽에만 부딪힌다. 광고창은 몸으로 막지 않고 판정 상자로만 맞는다
## (안 그러면 들고 있던 체력바가 광고창 위에 얹혀서 끌려다닌다)
const UI_MASK := L_WORLD | L_SOLID | L_SMALL

# --- 화면 ---
const W := 640.0
const H := 360.0
const FLOOR_Y := 336.0

# --- 팔레트 (예전 픽셀 창 그대로) ---
const BG := Color(0.06, 0.05, 0.1, 0.95)
const LINE := Color(0.9, 0.86, 0.78)
const TEXT := Color(0.94, 0.91, 0.85)
const DIM := Color(0.62, 0.59, 0.66)
const ACCENT := Color(1.0, 0.76, 0.24)
const RED := Color(0.96, 0.33, 0.27)
const GREEN := Color(0.5, 0.9, 0.55)
const PINK := Color(0.98, 0.5, 0.74)
const BLUE := Color(0.4, 0.65, 1.0)

# --- 규칙 ---
const HP_MAX := 100
const BOSS_HP := 999
const SHIELD_CHOP := 0.35       # 체력바로 막으면 맞은 데미지의 이만큼이 잘려 나간다
const PIECE_LIFE := 12.0        # 잘린 체력 조각이 남아 있는 시간
const THROW_MIN := 220.0        # 이보다 빠르게 놓으면 "던졌다" (광고창에 맞으면 들어간다)
const THROW_MAX := 1000.0
const ARMED_TIME := 2.5         # 던진 뒤 이 시간 안에 맞아야 들어간다
const CLOSE_DMG := 120          # 광고창 X를 누르면
const CRUSH_DMG := 15           # 광고 팝업이 박살 나거나 휴지통에 들어가면 (광고 수익이 날아감)
const CRUSH_SPEED := 240.0      # 이보다 세게 찍어야 팝업이 박살 난다
const GIFT_HEAL := 12           # 광고창 "받기 ▶"가 진짜 선물일 때
const BLOCKER_DMG := 40         # 화면 끝에 낀 "광고 차단기.exe"를 뽑아내면
const BLADE_TIME := 3.0         # 그 조각을 사람한테 갖다 대면 이 시간 동안 검으로 쥔다
const BLADE_DMG := 10           # 조각 검으로 광고창을 베면
const BLADE_BIG := 30           # 내려찍고 바닥에 박혀 있는 광고창을 베면
const TEAR_DMG := 25            # 광고 체력바 끝을 잡아 찢으면
const TEAR_COOLDOWN := 8.0
const ALARM_EVERY := 30.0       # 시계가 이 초마다 알람을 울리고 팝업을 내보낸다
const VOLUME_BOOST := 1.5       # 음량 막대 끝 (100%를 넘는 빨간 칸)
const BOOST_TICK := 0.5         # 부스트 중 광고창이 이 간격으로 지직거리며 깎인다
const BOOST_DMG := 2
const HOWL_DMG := 14            # 부스트 상태에서 광고창 소리 공격이 울리면 고리가 광고창을 때린다 (하울링)
const STUN_MAX := 100.0         # 경직이 이만큼 쌓이면 (응답 없음)
const BLOCK_STUN := 60.0        # 내려찍기를 막으면 경직이 이만큼 쌓인다 (두 번 막으면 응답 없음)
const STUN_DECAY := 2.0         # 경직은 1초에 이만큼씩 풀린다
const STUN_TIME := 3.5
const PAUSE_COOLDOWN := 6.0     # 일시정지 창이 사라진 뒤 다시 부를 수 있을 때까지
const ENRAGE_START := 20.0      # 광폭화 타이머
const ENRAGE_TIME := 8.0
const DASH_CD := 1.4            # 대시 쿨타임 = 쿨타임 막대(발판)가 떠 있는 시간
const REVIVE_HP := 1
const OVER_SPEEDUP := 1.35      # 살아날 때마다 OVER가 이만큼 빨리 떨어진다
const DYING_MAX := 9.0          # OVER가 어딘가 걸려서 안 떨어져도 이 시간이 지나면 끝
const COMBO_TIME := 1.6         # 창을 이 시간 안에 또 부수면 연속
const COMBO_BONUS := [3, 5, 8]  # 이만큼 연속이면 보너스 부품
const UNDO_BACK := 5.0          # 실행 취소: 이만큼 전 체력으로
const TITLE := "999번째 방문자"
const SAVE_PATH := "user://save.cfg"

var state := State.TITLE
var hp := HP_MAX
var boss_hp := BOSS_HP
var volume := 0.8
var play_time := 0.0
var now := 0.0                  # 게임 시간 (진짜 멈춤 중엔 안 간다)
var revives := 0
var over_left := 0
var over_lost := false
var dying_time := 0.0
var won := false
var stats := {}
var best_time := 0.0            # 가장 빨리 닫은 시간 (0 = 아직 없음)
var hints_done := {}            # 이미 해 본 동작 (그 안내 그림은 다시 안 뜬다)
var hint_count := {}            # 이번에 켠 뒤로 안내가 뜬 횟수
var skip_hints := false         # 자동 테스트용
var new_best := false
var dex := {}                 # 찾은 앱 id → true (판을 넘어 저장된다)
var found_now: Array = []     # 이번 판에 처음 찾은 앱
var admin_t := 0.0              # 관리자 권한: 광고창 X가 안 도망가고, 창 X가 다 진짜
var charge_t := 0.0             # 과충전: 빨라지고 대시 쿨타임이 없다
var copy_t := 0.0               # 복사 붙여넣기: 이 시간 안에 던지면 복사본이 같이 날아간다
var copy_n := 0
var grav_k := 1.0               # 무중력 때 사람 중력 배율
var combo := 0                  # 창 연속 박살
var combo_at := -10.0
var hp_hist: Array = []         # [시각, 체력] (실행 취소용)
var hist_cd := 0.0
var floor_y := FLOOR_Y          # 지금 바닥(작업 표시줄 윗면) 높이. 업데이트 중엔 올라온다
var floor_bump := 0.0           # 무거운 게 떨어져 작업 표시줄이 눌린 정도 (그림만)

## 글꼴 (크기는 배수로만: 갈무리11 = 12, 24, 36 / 갈무리9 = 10, 20)
var font: Font
var font_bold: Font
var font_small: Font

# 지금 판의 물체들 (main.gd가 채운다)
var main: Node
var world: Node2D
var player: Node
var boss: Node
var boss_bar: Node
var hp_bar: Node
var hand: Node
var fx: Node
var volume_slider: Node
var enrage_timer: Node
var builder: Node
var events: Node

var _hitstop_left := 0.0      # 남은 히트스톱 (느려지기 전 시간 기준)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = load("res://assets/fonts/Galmuri11.ttf") as Font
	font_bold = load("res://assets/fonts/Galmuri11-Bold.ttf") as Font
	font_small = load("res://assets/fonts/Galmuri9.ttf") as Font
	_setup_input()
	_load_best()
	reset()


func reset() -> void:
	floor_y = FLOOR_Y
	floor_bump = 0.0
	hp = HP_MAX
	boss_hp = BOSS_HP
	play_time = 0.0
	revives = 0
	over_left = 0
	over_lost = false
	dying_time = 0.0
	won = false
	new_best = false
	found_now = []
	admin_t = 0.0
	charge_t = 0.0
	copy_t = 0.0
	copy_n = 0
	grav_k = 1.0
	combo = 0
	combo_at = -10.0
	hp_hist = []
	hist_cd = 0.0
	stats = {
		"dealt": 0, "caught": 0, "hits": 0, "blocks": 0, "ripped": 0, "reattached": 0,
		"closes": 0, "tears": 0, "taken": 0, "kicks": 0, "crushed": 0, "trashed": 0, "gifts": 0,
		"blades": 0, "slashes": 0, "deflects": 0, "slotted": 0, "builds": 0, "fails": 0,
		"runs": 0, "best_combo": 0, "events": 0,
	}


func set_state(s: int) -> void:
	state = s
	state_changed.emit(s)


func is_playing() -> bool:
	return state == State.PLAYING


func _process(delta: float) -> void:
	if _hitstop_left > 0.0:
		_hitstop_left -= delta / maxf(Engine.time_scale, 0.001)
		if _hitstop_left <= 0.0:
			_hitstop_left = 0.0
			Engine.time_scale = 1.0
	if get_tree().paused:
		return
	now += delta
	if state == State.PLAYING:
		play_time += delta
		admin_t = maxf(0.0, admin_t - delta)
		charge_t = maxf(0.0, charge_t - delta)
		copy_t = maxf(0.0, copy_t - delta)
		hist_cd -= delta
		if hist_cd <= 0.0:
			hist_cd = 0.25
			hp_hist.append([now, hp])
			while hp_hist.size() > 40:
				hp_hist.pop_front()
	elif state == State.DYING:
		dying_time += delta
		if dying_time > DYING_MAX / pow(OVER_SPEEDUP, revives) and not over_lost:
			over_landed()


# --- 판 흐름 ---

func start_run() -> void:
	reset()
	real_pause(false)
	main.build_world(false)
	set_state(State.PLAYING)
	say("축하합니다!! 999번째 방문자님!")


func go_title() -> void:
	reset()
	real_pause(false)
	main.build_world(true)
	set_state(State.TITLE)


## 빨간 숫자가 바닥에 닿았다
func damage_player(v: int, at: Vector2) -> void:
	if state != State.PLAYING:
		return
	v = maxi(v, 0)
	if fx:
		fx.float_text(at + Vector2(0, -10), "-%d" % v if v > 0 else "0", RED, v >= 30)
	if v == 0:
		Sfx.play("blip", -4.0, 0.7)
		return
	stats.taken += v
	hp -= v
	hp_changed.emit()
	hurt_flash.emit()
	Sfx.play("ouch", 0.0 if v < 30 else 3.0)
	if fx:
		fx.shake(clampf(2.0 + v * 0.08, 2.0, 9.0))
	if hp <= 0:
		hp = 0
		_start_dying()


## 체력바로 막아서 잘려 나감 (1보다 아래로는 안 잘린다)
func chop_hp(n: int) -> void:
	hp = maxi(1, hp - n)
	hp_changed.emit()


func heal(n: int) -> void:
	hp = mini(HP_MAX, hp + n)
	hp_changed.emit()


## UNDO_BACK초 전 체력 (기록이 없으면 지금 체력)
func hp_back() -> int:
	var best := hp
	for h in hp_hist:
		if now - float(h[0]) >= UNDO_BACK - 0.01:
			best = int(h[1])
	if hp_hist.size() > 0 and now - float(hp_hist[0][0]) < UNDO_BACK:
		best = int(hp_hist[0][1])
	return best


## 창을 부쉈다: 잇달아 부수면 연속, 3·5·8연속이면 보너스 부품
func add_combo(pos: Vector2) -> void:
	if now - combo_at > COMBO_TIME:
		combo = 0
	combo += 1
	combo_at = now
	stats.best_combo = maxi(stats.best_combo, combo)
	if combo < 2:
		return
	if fx:
		fx.float_text(pos + Vector2(0, -40), "%d연속!" % combo, RED if combo >= 4 else ACCENT, combo >= 3)
	Sfx.play("blip", -2.0, minf(1.0 + combo * 0.12, 2.0))
	if COMBO_BONUS.has(combo) and main:
		var p := Part.make(Part.random_common() if combo < 8 else Part.RARE.pick_random(), pos + Vector2(0, -10), Vector2(randf_range(-80.0, 80.0), -280.0))
		main.spawn.call_deferred(p)
		if fx:
			fx.float_text(pos + Vector2(0, -58), "보너스 부품", TEXT)


func _start_dying() -> void:
	set_state(State.DYING)
	over_left = 4
	over_lost = false
	dying_time = 0.0
	say("다음에 또 만나요 ^^")
	Sfx.play("game_over")
	show_hint("over", player, "Shift", Vector2(0, -32), func(): return revives > 0, func(): return state == State.DYING)
	hitstop(0.35, 0.25)
	main.spawn_letters(pow(OVER_SPEEDUP, revives))


## OVER 한 글자를 부쉈다
func over_broken() -> void:
	if state != State.DYING or over_lost:
		return
	over_left -= 1
	if over_left <= 0:
		_revive()


## OVER 한 글자가 멀쩡히 바닥에 닿았다 (또는 시간이 다 됐다)
func over_landed() -> void:
	if state != State.DYING or over_lost:
		return
	over_lost = true
	Sfx.play("lose")
	get_tree().create_timer(1.4, false).timeout.connect(func(): _finish(false))


func _revive() -> void:
	revives += 1
	hp = REVIVE_HP
	hp_changed.emit()
	set_state(State.PLAYING)
	say("??? 왜 안 죽음")
	Sfx.play("revive")
	hitstop(0.2, 0.2)
	main.on_revive()


func boss_defeated() -> void:
	if state != State.PLAYING:
		return
	won = true
	set_state(State.WON)
	hitstop(0.5, 0.15)
	get_tree().create_timer(2.4, false).timeout.connect(func(): _finish(true))


func _finish(win: bool) -> void:
	if state == State.RESULT or state == State.TITLE:
		return
	won = win
	if win and (best_time <= 0.0 or play_time < best_time):
		best_time = play_time
		new_best = true
		_save_best()
	set_state(State.RESULT)


## 진짜 일시정지 (일시정지 창의 "진짜 멈춤" 버튼)
func real_pause(on: bool) -> void:
	if get_tree().paused == on:
		return
	get_tree().paused = on
	paused_changed.emit(on)


func say(text: String) -> void:
	said.emit(text)


## 0 ~ 1.5. 1(100%)을 넘으면 "부스트": 소리가 더 커지고, 광고창 스피커가 못 버티고 자해한다
func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, VOLUME_BOOST)
	AudioServer.set_bus_mute(0, volume <= 0.001)
	var db := linear_to_db(maxf(minf(volume, 1.0), 0.001))
	if volume > 1.0:
		db += (volume - 1.0) * 10.0
	AudioServer.set_bus_volume_db(0, db)


func boosted() -> bool:
	return volume > 1.02


## 잠깐 느리게 (타격감). 겹치면 더 늦게 끝나는 쪽을 따른다
func hitstop(sec: float, scale := 0.05) -> void:
	Engine.time_scale = minf(Engine.time_scale, scale) if _hitstop_left > 0.0 else scale
	_hitstop_left = maxf(_hitstop_left, sec)


# --- 글자 ---

## 한글은 기본으로 글자 사이 어디서든 줄이 바뀐다. 띄어쓰기에서만 바뀌도록
## 붙어 있는 글자 사이에 보이지 않는 WORD JOINER(U+2060)를 넣는다. 화면에 보여 줄 때만 쓴다.
static func keep_words(s: String) -> String:
	var out := PackedStringArray()
	var n := s.length()
	for i in n:
		var c := s[i]
		out.append(c)
		if i + 1 < n and c != " " and c != "\n" and s[i + 1] != " " and s[i + 1] != "\n":
			out.append(String.chr(0x2060))
	return "".join(out)


static func time_text(sec: float) -> String:
	var total := int(sec)
	if total < 60:
		return "%d초" % total
	return "%d분 %02d초" % [total / 60, total % 60]


static func clock_text(sec: float) -> String:
	var total := int(sec)
	return "%d:%02d" % [total / 60, total % 60]


# --- 기록 ---

func _load_best() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		best_time = float(cf.get_value("best", "time", 0.0))
		for k in cf.get_value("hints", "done", []):
			hints_done[str(k)] = true
		for k in cf.get_value("dex", "found", []):
			dex[str(k)] = true


func _save_best() -> void:
	var cf := ConfigFile.new()
	cf.set_value("best", "time", best_time)
	cf.set_value("hints", "done", hints_done.keys())
	cf.set_value("dex", "found", dex.keys())
	cf.save(SAVE_PATH)


## 앱을 처음 만들었으면 도감에 올리고 true
func discover(id: String) -> bool:
	if dex.has(id):
		return false
	dex[id] = true
	found_now.append(id)
	_save_best()
	return true


# --- 처음 한 번 뜨는 조작 그림 ---

## 안내를 띄운다. 이미 배웠거나 같은 게 떠 있으면 안 띄운다. 띄웠으면 true
## max_times: 이 횟수만큼 떴는데도 안 하면 그냥 그만 띄운다 (0 = 될 때까지)
func show_hint(id: String, target: Node, kind: String, offset: Vector2, done: Callable, keep := Callable(), max_times := 0) -> bool:
	if skip_hints or hints_done.has(id) or world == null or not is_instance_valid(target):
		return false
	for h in world.get_children():
		if h is Hint and h.id == id and not h.is_queued_for_deletion():
			return false
	hint_count[id] = int(hint_count.get(id, 0)) + 1
	if max_times > 0 and hint_count[id] > max_times:
		hint_done(id)
		return false
	var h := Hint.new()
	h.id = id
	h.target = target as Node2D
	h.kind = kind
	h.offset = offset
	h.done_check = done
	h.keep = keep
	world.add_child(h)
	return true


func hint_done(id: String) -> void:
	if hints_done.has(id):
		return
	hints_done[id] = true
	_save_best()


# --- 입력 (한글 자판에서도 되도록 물리 키 기준) ---

func _setup_input() -> void:
	_bind_key("move_left", KEY_A)
	_bind_key("move_left", KEY_LEFT)
	_bind_key("move_right", KEY_D)
	_bind_key("move_right", KEY_RIGHT)
	_bind_key("jump", KEY_W)
	_bind_key("jump", KEY_UP)
	_bind_key("jump", KEY_SPACE)
	_bind_key("dash", KEY_SHIFT)
	_bind_key("pause", KEY_ESCAPE)
	_bind_key("pause", KEY_P)


func _bind_key(action: StringName, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)
