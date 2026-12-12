extends SceneTree
## End-to-end VRoid blend shapes driven by the actual Main player.
const UAL = preload("res://assets/animations/quaternius_ual_locomotion.gd")
var checks := 0
var fails := 0
var motion: Node
var mesh: MeshInstance3D
var player: CharacterBody3D
var camera_rig: Node
var native := false


func _initialize() -> void:
	call_deferred("_run")


func _check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		fails += 1
		printerr("FAIL: ", label)


func _steps(count: int) -> void:
	for _tick in count:
		await process_frame
		await physics_frame


func _weight(key: String) -> float:
	var i := mesh.find_blend_shape_by_name(StringName("Fcl_" + key))
	return mesh.get_blend_shape_value(i) if i >= 0 else -1.0


func _snap(key: String) -> void:
	if not native:
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png("/tmp/disinfest-face/" + key + ".png") == OK, "native " + key)


func _run() -> void:
	native = DisplayServer.get_name() != "headless" and "--screens" in OS.get_cmdline_user_args()
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main.call("_on_start_new_game", 2701, 0)
	player = main.get_node("Player")
	camera_rig = main.get_node("CameraRig")
	camera_rig.call("set_mode", 1, true)
	motion = player.get_node("AvatarMotion")
	mesh = motion.get("_face").get("_face")
	_check(mesh != null, "face mesh selected by real imported morph names")
	if mesh == null:
		quit(1)
		return
	_check(mesh.get_blend_shape_count() == 57, "original VRoid morphs preserved")
	for clip in ["Rest", "Torch", "Pistol", "Crouch"]:
		var frames: Array = UAL.IDLES[clip]["frames"]
		_check(frames.size() == 48 and frames[4] != frames[22], "nonconstant authored idle " + clip)
	for _tick in 48:
		await process_frame
	var torso: PackedFloat32Array = motion.get("_idle_curve").duplicate()
	for _tick in 24:
		await process_frame
	var next: PackedFloat32Array = motion.get("_idle_curve")
	_check(torso != next and float(motion.get("_idle_weight")) > 0.9, "authored idle is being applied on actual player")
	_check(is_zero_approx(_weight("ALL_Joy")) and _weight("MTH_O") < 0.01, "neutral does not smile or pant")
	if native:
		var portrait := Camera3D.new()
		main.add_child(portrait)
		for node in main.get_children():
			if node is CanvasLayer:
				node.hide()
		var head := player.global_position + Vector3(0.0, 1.34, 0.0)
		portrait.global_position = head + Vector3(0.17, 0.025, -0.70)
		portrait.look_at(head)
		portrait.fov = 37
		portrait.make_current()
	await _snap("01-neutral")
	var highest_blink := 0.0
	var blink_saved := false
	var reopened := false
	for _tick in 360:
		await process_frame
		var v := _weight("EYE_Close")
		highest_blink = maxf(highest_blink, v)
		if v > 0.91 and not blink_saved:
			await _snap("02-blink")
			blink_saved = true
		if blink_saved and v < 0.10:
			reopened = true
			break
	_check(highest_blink > 0.91 and reopened, "timed natural blink closes and reopens")
	# Trigger the quiet scan via idle time without modifying eye or head bones.
	motion.set("_idle_time", 4.59)
	await _steps(8)
	var gaze: Vector2 = motion.get("_face").call("gaze_angles")
	_check(absf(gaze.x) > 0.025, "idle glance produces resolved eye gaze without moving camera")
	var state := root.get_node("GameState")
	state.set("stamina", 0.0)
	player.set_physics_process(false)
	await _steps(28)
	_check(_weight("MTH_O") > 0.07 and _weight("BRW_Sorrow") > 0.09, "low stamina triggers controlled pant")
	await _snap("03-fatigue")
	player.call("take_damage", 4.0)
	await _steps(10)
	_check(_weight("MTH_Sorrow") > 0.24 and _weight("BRW_Sorrow") > 0.2, "real damage event activates pain")
	_check(_weight("MTH_O") < 0.10, "pain suppresses additive procedural mouth")
	await _snap("04-hurt")
	state.set("stamina", state.get("max_stamina"))
	player.call("_play_anim", "Attack_Ranged")
	await _steps(20)
	_check(_weight("BRW_Angry") > 0.16 and _weight("MTH_Sorrow") < 0.08, "action focus replaces pain on recovery")
	await _snap("05-focus")
	player.call("_play_anim", "Idle")
	await _steps(42)
	_check(_weight("BRW_Angry") < 0.01 and _weight("MTH_O") < 0.01, "returns to unsmiling neutral")
	paused = true
	var clock: float = motion.get("_face").get("_clock")
	await process_frame
	await process_frame
	_check(is_equal_approx(clock, float(motion.get("_face").get("_clock"))), "modal pause freezes facial animation")
	paused = false
	player.call("_play_anim", "Death")
	await _steps(28)
	_check(_weight("EYE_Close") > 0.90 and _weight("MTH_Sorrow") < 0.02, "death closure overrides other face layers")
	camera_rig.call("set_mode", 0, true)
	# Verify camera signal/visibility with public view switch.
	_check(not mesh.visible, "first person continues hiding full facial mesh")
	print("AVATAR FACE/IDLE: ", checks, " checks, ", fails, " failures; blink peak ", highest_blink)
	var audio := root.get_node_or_null("AudioManager")
	if audio:
		for voice in audio.get_children():
			if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
				voice.stop()
				voice.stream = null
	main.queue_free()
	await process_frame
	if not native:
		for _tick in 12:
			OS.delay_msec(15)
			await process_frame
	call_deferred("quit", fails)
