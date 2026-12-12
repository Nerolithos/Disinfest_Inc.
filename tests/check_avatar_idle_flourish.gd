extends SceneTree
## Drive the real Main player, mount and facial rig. Run with --fixed-fps 60.
var checks := 0
var failures := 0
var motion: Node
var player: CharacterBody3D
var skeleton: Skeleton3D
var face: MeshInstance3D
var portrait: Camera3D
var output := ""

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func _steps(count: int) -> void:
	for _step in count:
		await physics_frame

func _bone(name: String) -> Vector3:
	var i := skeleton.find_bone("J_Bip_" + name)
	return skeleton.get_bone_global_pose(i).origin

func _w(key: String) -> float:
	return face.get_blend_shape_value(face.find_blend_shape_by_name("Fcl_" + key))

func _input_key(physical: int, held: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = physical
	key.pressed = held
	Input.parse_input_event(key)

func _snapshot(main: Node, name: String) -> void:
	if output.is_empty():
		return
	var focus := player.to_global(Vector3(0.0, 1.12, 0.0))
	portrait.global_position = focus + Vector3(-0.36, 0.24, -1.52)
	portrait.look_at(focus + Vector3.UP * 0.04)
	portrait.make_current()
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, "screenshot " + name)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screens=") and DisplayServer.get_name() != "headless":
			output = arg.trim_prefix("--screens=")
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main.call("_on_start_new_game", 2701, 0)
	player = main.get_node("Player")
	var rig := main.get_node("CameraRig")
	rig.call("set_mode", 1, true)
	motion = player.get_node("AvatarMotion")
	skeleton = motion.get("_skeleton")
	face = motion.get("_face").get("_face")
	var idle: RefCounted = motion.get("_idle_flourish")
	if not output.is_empty():
		portrait = Camera3D.new()
		portrait.fov = 44.0
		main.add_child(portrait)
		for child in main.get_children():
			if child is CanvasLayer:
				child.hide()
	await _steps(270)
	_check(idle.get("name") == "", "no flourish during first 4.5 seconds")
	var width_rest := absf(_bone("L_Hand").x - _bone("R_Hand").x)
	var origin := player.global_position
	var max_width := 0.0
	var max_yawn := 0.0
	var yawn_picture := false
	for _step in 420:
		await _steps(1)
		if _w("MTH_O") > 0.61 and not yawn_picture:
			await _snapshot(main, "01_stretch_yawn")
			yawn_picture = true
		max_width = maxf(max_width, absf(_bone("L_Hand").x - _bone("R_Hand").x))
		max_yawn = maxf(max_yawn, _w("MTH_O"))
	print("idle rest span ", width_rest, " stretch ", max_width, " mouth ", max_yawn)
	_check(max_width > width_rest + 0.25, "actual rig opens both arms with default crowbar")
	_check(max_yawn > 0.60, "mouth yawn morph follows motion")
	_check(player.global_position.distance_to(origin) < 0.04, "no player/root motion")
	_check(idle.get("name") == "" and _w("MTH_O") < 0.05, "one-shot returns to neutral")

	await _steps(815)
	var reach := 1.0
	var left_lift := 0.0
	var mirrored := false
	var snap := false
	for _step in 110:
		await _steps(1)
		if idle.get("name") == "Scratch":
			reach = minf(reach, _bone("C_Head").distance_to(_bone("L_Hand")))
			left_lift = maxf(left_lift, _bone("L_Hand").y - _bone("L_UpperArm").y)
			mirrored = mirrored or bool(idle.get("mirror"))
			if not snap and float(idle.get("elapsed")) > 1.15:
				snap = true
				await _snapshot(main, "02_scratch")
	print("scratch hand distance ", reach, " above shoulder ", left_lift)
	_check(mirrored and left_lift > 0.08 and reach < 0.29, "scratch uses free left hand close to head")
	_check(_w("MTH_O") < 0.05, "scratch does not yawn")
	# Make the next one-shot imminent and use real mapped key input.
	idle.set("quiet", 20.0)
	await _steps(55)
	_check(not String(idle.get("name")).is_empty(), "next gesture can start")
	_input_key(KEY_E, true)
	await _steps(15)
	_input_key(KEY_E, false)
	_check(idle.get("name") == "" and float(idle.get("quiet")) < 1.0, "interaction interrupts, then restarts quiet delay")
	_input_key(KEY_W, true)
	_input_key(KEY_S, true)
	await _steps(45)
	_check(float(idle.get("quiet")) <= 0.01, "opposing held movement does not count as inactivity")
	_input_key(KEY_W, false)
	_input_key(KEY_S, false)
	rig.call("set_mode", 0, true)
	idle.set("quiet", 20.0)
	await _steps(15)
	_check(idle.get("name") == "" and float(idle.get("quiet")) <= 0.01, "first-person skips decorative motion")
	rig.call("set_mode", 1, true)
	root.get_node("GameState").set("flashlight_on", true)
	await _steps(4)
	idle.set("quiet", 20.0)
	await _steps(16)
	_check(idle.get("name") == "" and float(idle.get("quiet")) <= 0.01, "does not break two occupied grips")
	print("IDLE FLOURISH: ", checks - failures, "/", checks)
	var audio := root.get_node("AudioManager")
	for voice in audio.get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	main.queue_free()
	await process_frame
	await _steps(12)
	quit(0 if failures == 0 else 1)
