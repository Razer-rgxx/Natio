extends Node
## 자동 점검: godot --path . -- --shots=<폴더>
## 제목 화면 · 시작 · 스윙 · 당기기 · 벽 타기 · 옥상 · 캐릭터 근접 화면을 찍고 위치를 기록한다.

var main: Node
var out := "user://shots"
var log_lines: PackedStringArray = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			out = a.substr(8)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
	var p: Player = main.player
	var line := "%s  mode=%s pos=%s v=%.1f" % [name, ["ground", "air", "swing", "wall", "zip", "perch"][p.mode], str(p.global_position.snapped(Vector3(0.1, 0.1, 0.1))), p.velocity.length()]
	print(line)
	log_lines.append(line)


func _hold(action: String, sec: float) -> void:
	Input.action_press(action)
	await _wait(sec)
	Input.action_release(action)


func _pose_shot(cam: Camera3D, name: String, side: Vector3) -> void:
	var p: Player = main.player
	var c := p.global_position + Vector3.UP * 0.9
	cam.global_position = c + side * 3.2
	cam.look_at(c)
	await get_tree().process_frame
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/pose_" + name + ".png")


## 자세 점검: 옆·뒤에서 각 동작 자세를 찍는다
func _pose() -> void:
	var p: Player = main.player
	await _wait(3.0)
	main._new_game()
	await _wait(0.5)
	p.respawn(Vector3(25, 0.5, 30), 0.0)
	await _wait(0.5)
	p.enabled = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 55
	main.world.apply_quality(0)
	var views := {"side": Vector3(1, 0.15, 0).normalized(), "back": Vector3(0.35, 0.3, 1).normalized()}
	var states := [
		["run", Player.M.GROUND, Vector3(0, 0, -8)],
		["wall", Player.M.WALL, Vector3(0, 10, 0)],
		["swing", Player.M.SWING, Vector3(0, -6, -18)],
		["zip", Player.M.ZIP, Vector3(0, 6, -30)],
		["perch", Player.M.PERCH, Vector3.ZERO],
		["rise", Player.M.AIR, Vector3(0, 8, -12)],
		["fall", Player.M.AIR, Vector3(0, -8, -6)],
	]
	var base := p.global_position
	for st in states:
		p.mode = st[1]
		p.velocity = st[2]
		p.yaw = 0.0
		p.wall_n = Vector3(0, 0, 1)
		p.anchor = p.global_position + Vector3(0, 14, -8)
		p.zip_target = p.global_position + Vector3(0, 10, -20)
		for vn in views:
			# 매 프레임 속도가 줄어들지 않게 다시 넣으며 기다림
			for i in 6:
				p.velocity = st[2]
				p.global_position = base + (Vector3.UP * 3.0 if st[1] != Player.M.GROUND and st[1] != Player.M.PERCH else Vector3.ZERO)
				await get_tree().physics_frame
			print(st[0], " basis=", p.visual.global_basis, " roll=", p.roll_t, " wall_n=", p.wall_n, " mode=", p.mode)
			await _pose_shot(cam, st[0] + "_" + vn, views[vn])
	get_tree().quit()


func _run() -> void:
	if "--pose" in OS.get_cmdline_user_args():
		await _pose()
		return
	var p: Player = main.player
	await _wait(4.0)
	await _shot("01_title")
	main._new_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(1.5)
	await _shot("02_start")
	# 앞으로 달리다가 스윙
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait(0.8)
	Input.action_press("swing")
	await _wait(0.5)
	await _shot("03_swing_a")
	await _wait(0.5)
	await _shot("04_swing_b")
	Input.action_release("swing")
	await _wait(0.35)
	await _shot("05_release")
	Input.action_press("swing")
	await _wait(0.7)
	await _shot("06_swing2")
	Input.action_release("swing")
	Input.action_release("sprint")
	await _wait(1.2)
	await _shot("07_after")
	Input.action_release("move_forward")
	# 운동장 가운데에서 학교 쪽으로 당기기
	p.respawn(Vector3(20, 0.5, 15), 0.45)
	p.pitch = 0.18
	await _wait(1.0)
	await _shot("08_aim")
	Input.action_press("zip")
	await _wait(0.05)
	Input.action_release("zip")
	await _wait(0.35)
	await _shot("09_zip")
	await _wait(1.0)
	await _shot("10_zip_end")
	# 벽 오르기
	Input.action_press("move_forward")
	await _wait(1.6)
	await _shot("11_wall")
	await _wait(1.5)
	Input.action_release("move_forward")
	await _wait(0.6)
	await _shot("12_after_wall")
	# 옥상에서 운동장 내려다보기
	p.respawn(Vector3(10, 24.5, -13), PI)
	p.yaw = PI + 0.5
	p.pitch = -0.25
	await _wait(1.5)
	await _shot("13_roof_view")
	# 캐릭터 가까이 (달리기)
	p.respawn(Vector3(25, 0.5, 20), 0.6)
	Input.action_press("move_left")
	await _wait(0.9)
	await _shot("14_run_side")
	Input.action_release("move_left")
	# 높은 곳에서 떨어지며 스윙 (나무·건물)
	p.respawn(Vector3(45, 25, 10), 0.9)
	p.velocity = Vector3(-14, 0, -6)
	await _wait(0.3)
	Input.action_press("swing")
	await _wait(0.6)
	await _shot("15_air_swing")
	await _wait(0.6)
	await _shot("16_air_swing2")
	Input.action_release("swing")
	await _wait(0.5)
	var f := FileAccess.open(out + "/log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	f.close()
	get_tree().quit()
