class_name EnrageTimer
extends UiBody
## 2단계부터 광고 체력바 아래 붙는 광폭화 타이머. 0이 되면 광고창이 잠깐 광폭화한다 (공격이 빨라지고 세진다).
## 제자리에 붙어 있을 때만 줄어든다. 떼어서 구석에 던져 두면 멈춘다 (몇 초 뒤 제자리로 돌아온다).
## 광고창에 던져 맞히면 조금 들어가고 바로 돌아온다.

const SZ := Vector2(86, 16)

var left := Game.ENRAGE_START


func _ready() -> void:
	setup(SZ, Game.L_SOLID, 1.0, 0.2)
	return_after = 6.0
	boss_damage = 15
	boss_stagger = 15.0
	priority = 2
	z_index = 4
	color_main = Game.RED
	dock_to(Vector2(Game.W * 0.5, 32.0))


func _physics_process(delta: float) -> void:
	super(delta)
	if Game.state != Game.State.PLAYING or not is_instance_valid(Game.boss) or not Game.boss.is_open():
		return
	if Game.boss.enraged > 0.0:
		return
	if docked:
		left -= delta
		if left <= 0.0:
			left = Game.ENRAGE_START
			Game.boss.enrage()


func press(point: Vector2, button: int) -> int:
	var r := super(point, button)
	if r == 2:
		Sfx.play("grab")
	return r


func _after_boss_hit(boss) -> void:
	super(boss)
	start_return()


func _draw() -> void:
	var r := rect()
	var rage: bool = is_instance_valid(Game.boss) and Game.boss.enraged > 0.0
	var line := Game.RED if docked or rage else Game.DIM
	Px.frame(self, r, line, Game.BG, 2.0, shadow_off())
	var s := ""
	var col := Game.RED
	if rage:
		s = "광폭화 중!"
		col = Game.RED if int(Game.now * 6.0) % 2 == 0 else Game.ACCENT
	elif docked or returning:
		s = "광폭화 %s" % Game.clock_text(ceilf(left))
	else:
		s = "멈춤 %s" % Game.clock_text(ceilf(left))
		col = Game.DIM
	Px.text_center(self, Vector2(0, -1), s, 10, col, Game.font_small)
