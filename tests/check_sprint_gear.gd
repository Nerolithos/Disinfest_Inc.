extends SceneTree
## Actual player inputs and visual-only sprint equipment pose.
const Grip = preload("res://src/player/StandardAvatarGrip.gd")
var checks := 0
var failures := 0
var out := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _key(code: Key, held: bool, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.shift_pressed = shift
	event.pressed = held
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _render(name: String) -> void:
	if out.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(out + "/" + name + ".png") == OK, name)


func _run() -> void:
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
		DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main.call("_on_start_new_game", 2701, 0)
	main.get_node("GameUI").hide()
	var p := main.get_node("Player") as CharacterBody3D
	var motion := p.get_node("AvatarMotion")
	var rig := p.get("_skeleton") as Skeleton3D
	var original := main.get_node("CameraRig")
	var gs := root.get_node("GameState")
	var pistol := p.get("_pistol_node") as Node3D
	var crowbar := p.get("_crowbar_node") as Node3D
	var flashlight := p.get("_flashlight_node") as Node3D
	var spot := p.get("_flashlight_spot") as SpotLight3D
	var l_hand := rig.find_bone("J_Bip_L_Hand")
	var camera := Camera3D.new()
	camera.fov = 33.0
	main.add_child(camera)
	original.call("set_mode", 1, true)
	await _frames(35)
	var r_hand := rig.find_bone("J_Bip_R_Hand")
	var r_lower := rig.find_bone("J_Bip_R_LowerArm")
	var hand_pose := rig.get_bone_global_pose(r_hand)
	var forearm := (hand_pose.origin - rig.get_bone_global_pose(r_lower).origin).normalized()
	var roll := rad_to_deg((-hand_pose.basis.x).normalized().angle_to(forearm))
	_check(roll < 45.0, "crowbar wrist points with forearm, not backwards: " + str(roll))
	var crowbar_palm := crowbar.transform * Vector3(0.0, 0.073, 0.0)
	_check(crowbar_palm.distance_to(Vector3(-0.061, -0.017, -0.001)) < 0.001, "rolled crowbar remains locked to palm")
	if not out.is_empty():
		var bar := crowbar.global_position
		camera.look_at_from_position(bar + Vector3(0.62, 0.12, -0.92), bar + Vector3(0.0, -0.13, 0.0))
		camera.make_current()
	await _render("01-crowbar-carry")
	gs.set("equipped_slot", 1)
	gs.set("flashlight_on", true)
	p.call("update_equipped_visuals")
	_key(KEY_W, true)
	await _frames(25)
	_check(motion.get("_state") == "Walk" and float(motion.get("_pistol_support")) < 0.06, "W alone uses walk, not pistol brace")
	_key(KEY_SHIFT, true, true)
	_key(KEY_W, true, true)
	await _frames(40)
	var v := p.get_real_velocity()
	_check(motion.get("_state") == "Run" and Vector2(v.x, v.z).length() > 5.0, "physical Shift+W reaches actual sprint")
	var max_gap := 0.0
	var min_gap := 1.0
	for i in 24:
		await process_frame
		var palm := rig.to_global(rig.get_bone_global_pose(l_hand) * Grip.LEFT_PALM_CENTER)
		var prop_palm := rig.to_global(rig.get_bone_global_pose(rig.find_bone("J_Bip_R_Hand")) * Grip.mount("pistol") * Grip.pistol_support_palm().origin)
		var gap := palm.distance_to(prop_palm)
		max_gap = maxf(max_gap, gap)
		min_gap = minf(min_gap, gap)
	_check(max_gap < 0.025, "left palm follows pistol across real sprint, max gap: " + str(max_gap))
	_check(spot.is_visible_in_tree() and flashlight.get_parent() == p.get("_sprint_light_socket"), "light stays on using sprint clip")
	if not out.is_empty():
		var gun := pistol.global_position
		camera.make_current()
		camera.look_at_from_position(gun + Vector3(-0.55, 0.25, -0.8), gun + Vector3(0.0, -0.03, 0.0))
	await _render("02-pistol-sprint")
	original.pitch = -0.15
	original.call("set_mode", 0, true)
	await _frames(16)
	_check(motion.get("_state") == "Run", "first-person view preserves sprint support")
	var cells: Array[MeshInstance3D] = p.get("_light_meshes")
	_check(not cells.is_empty() and not cells[0].is_visible_in_tree() and spot.is_visible_in_tree(),
		"first-person torso light beam stays active without floating flashlight body")
	(original.call("get_camera") as Camera3D).make_current()
	await _render("03-pistol-sprint-fp")
	_key(KEY_SHIFT, false)
	_key(KEY_W, true)
	await _frames(26)
	_check(motion.get("_state") == "Walk" and float(motion.get("_pistol_support")) < 0.03, "release Shift drops support")
	_check(flashlight.get_parent() == p.get("_left_hand_attach") and spot.is_visible_in_tree(), "light returns to hand")
	_key(KEY_W, false)
	await _frames(26)
	_key(KEY_SHIFT, true, true)
	await _frames(12)
	_check(motion.get("_state") == "Idle" and float(motion.get("_pistol_support")) < 0.03, "Shift alone does not brace")
	_key(KEY_SHIFT, false)
	print("SPRINT EQUIPMENT: %d checks; %d failures; wrist bend %.1f deg, off-hand gap %.1f–%.1f mm" % [checks, failures, roll, 1000.0 * min_gap, 1000.0 * max_gap])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for voice in root.get_node("AudioManager").get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	main.queue_free()
	await process_frame
	if DisplayServer.get_name() == "headless":
		for i in 12:
			OS.delay_msec(15)
			await process_frame
	call_deferred("quit", failures)
