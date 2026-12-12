extends SceneTree
## F5 entry with the real live avatar, actual camera and staged actual anomaly nodes.
## Their AI ticks are disabled to isolate condition/animation timing, not collisions.
var app: Node
var player: CharacterBody3D
var camera: Node
var tracker: Node
var avatar: Node
var skeleton: Skeleton3D
var gs: Node
var checks := 0
var failures := 0
var _snapshots := false

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL GREETING: ", label)

func _ticks(n: int) -> void:
	for unused in n:
		await physics_frame
		await process_frame

func _await_wave(number: int, phase: float, max_ticks: int = 132) -> bool:
	for i in max_ticks:
		await _ticks(1)
		if tracker.get("_plays") == number and _amount() > 0.0 and float(avatar.get("_greeting_phase")) >= phase:
			return true
	var rig_cam: Camera3D = camera.call("get_camera")
	print("GREETING WAIT: plays=", tracker.get("_plays"), " quiet=", tracker.get("_quiet"), " phase=", avatar.get("_greeting_phase"),
		" stand=", player.is_on_floor(), " state=", avatar.get("_state"), " locked=", player.get("action_lock_timer"), " aim=", rig_cam.global_position)
	return false

func _key(k: Key, held: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = held
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _aim(yaw: float, mode: int) -> void:
	camera.set("yaw", yaw)
	camera.set("iso_yaw", yaw)
	camera.set("pitch", -0.1)
	camera.call("set_mode", mode, true)
	camera.set("yaw", yaw)
	camera.set("iso_yaw", yaw)
	camera.call("set_mode", mode, true)

func _spawn(kind: String, near: Vector3) -> Node:
	var e: CharacterBody3D = load("res://src/enemies/EnemyBase.gd").new()
	e.call("setup", kind, near, [], player)
	app.add_child(e)
	e.global_position = near
	e.set_physics_process(false)
	return e

func _wall(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var box := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(7.0, 3.5, 0.20)
	box.shape = shape
	body.add_child(box)
	app.add_child(body)
	body.global_position = at
	return body

func _snap(name: String) -> void:
	if not _snapshots:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/disinfest-greeting-" + name + ".png")

func _amount() -> float:
	return float(avatar.get("_greeting_goal"))

func _scale() -> float:
	return float(avatar.get("_greeting_blend"))

func _face_smile() -> float:
	var f: RefCounted = avatar.get("_face")
	return float(f.get("_current").get("MTH_Joy", 0.0))

func _run() -> void:
	var profile := "QA Avatar Greeting %d" % OS.get_process_id()
	ProjectSettings.set_setting("application/config/name", profile)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://shader_cache"))
	_snapshots = DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--screens")
	var audio := root.get_node("AudioManager")
	for folder in ["ambient", "sfx", "footsteps"]:
		var dir: String = "res://assets/audio/" + String(folder)
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".wav"):
				audio._sfx_cache[dir + "/" + f] = null
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	app = current_scene
	app.call("_on_start_new_game", 2701, 0)
	# Keep the real shared desktop pointer out of this scripted fixture.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = app.get_node("Player")
	tracker = player.get_node("AvatarGreeting")
	camera = app.get_node("CameraRig")
	avatar = player.get_node("AvatarMotion")
	skeleton = player.get("_skeleton")
	gs = root.get_node("GameState")
	var from := player.global_position
	_aim(0.0, 1)
	await _ticks(20)
	var enemy := _spawn("auditor", from + Vector3(0.4,0,-5.8))
	var wall := _wall(from + Vector3(0, 1.3,-2.75))
	_aim(0.0, 2)
	await _ticks(42)
	_check(tracker.get("_plays") == 0, "isometric cutaway cannot greet behind a wall")
	wall.queue_free()
	_aim(PI, 1)
	await _ticks(48)
	_check(tracker.get("_plays") == 0, "off camera frustum does not count")
	_aim(0.0, 1)
	_key(KEY_W, true)
	_key(KEY_S, true)
	await _ticks(43)
	_check(tracker.get("_plays") == 0, "opposing held movement keys still stop a hello")
	_key(KEY_W, false)
	_key(KEY_S, false)
	var wrist := skeleton.find_bone("J_Bip_L_Hand")
	var head := skeleton.find_bone("J_Bip_C_Head")
	var baseline_y := skeleton.get_bone_global_pose(wrist).origin.y
	var neutral := skeleton.get_bone_pose_rotation(head)
	await _ticks(18)
	_check(tracker.get("_plays") == 0, "short glimpse does not trigger")
	_check(await _await_wave(1, 0.43), "correctly begins one wave after seeing enemy")
	_check(_face_smile() > 0.14 and skeleton.get_bone_pose_rotation(head).angle_to(neutral) > 0.075, "subtle morph smile and head tilt")
	var pivot_a := skeleton.get_bone_global_pose(wrist)
	_check(pivot_a.origin.y > baseline_y + 0.20, "left hand raises above its resting position")
	await _snap("thirdperson")
	await _ticks(7)
	var pivot_b := skeleton.get_bone_global_pose(wrist)
	_check(pivot_b.basis.get_rotation_quaternion().angle_to(pivot_a.basis.get_rotation_quaternion()) > 0.075, "open palm actually rocks")
	_key(KEY_W, true)
	await _ticks(3)
	_check(_amount() == 0.0 and player.get_real_velocity().length() > 0.15 and player.get("action_lock_timer") == 0.0, "input cancels immediately and locomotion never locks")
	_key(KEY_W, false)
	await _ticks(86)
	_check(tracker.get("_plays") == 1 and _face_smile() < 0.03, "same enemy never loops and face goes neutral")
	enemy.queue_free()
	var disguised := _spawn("mimic", from + Vector3(0.55,0,-4.2))
	await _ticks(45)
	_check(tracker.get("_plays") == 1, "unrevealed mimic is never recognized as a monster")
	disguised.queue_free()
	var warning := _spawn("auditor", from + Vector3(0.45,0,-5.4))
	var ai: Dictionary = warning.get_script().get_script_constant_map()["AIState"]
	warning.set("state", ai["TELEGRAPH"])
	await _ticks(51)
	_check(tracker.get("_plays") == 1, "incoming attack suppresses wave")
	warning.set("state", ai["PATROL"])
	_check(await _await_wave(2, 0.30), "distinct enemy can get one new greeting")
	player.call("take_damage", 4.0)
	await _ticks(3)
	_check(_amount() == 0.0 and _scale() < 0.05, "damage cancels greeting and restores hurt priority")
	warning.queue_free()
	await _ticks(38)
	_aim(0.0, 0)
	var fp_target := _spawn("auditor", player.global_position + Vector3(0.36,0,-5.7))
	_key(KEY_F, true)
	await _ticks(2)
	_key(KEY_F, false)
	_check(await _await_wave(3, 0.43), "first person does not block actual trigger")
	var view_arms: Array = avatar.get("_view_arms")
	_check(not view_arms.is_empty() and view_arms[0].visible, "first-person arms stay visible")
	var lens: Camera3D = camera.call("get_camera")
	_check(lens.is_position_in_frustum(skeleton.to_global(skeleton.get_bone_global_pose(wrist).origin)), "left hand is inside first-person camera")
	var light_mesh := player.get("_flashlight_node") as Node3D
	var light_clip := player.get("_sprint_light_socket") as Node3D
	var beam := player.get("_flashlight_spot") as SpotLight3D
	_check(light_mesh.get_parent() == light_clip and beam.visible and gs.flashlight_on, "visible beam survives left-hand wave via clip")
	await _snap("firstperson")
	await _ticks(115)
	_check(tracker.get("_plays") == 3 and _face_smile() < 0.03 and camera.get("current_mode") == 0, "first person ends normally without camera switching or replay")
	_check(light_mesh.get_parent() == player.get("_left_hand_attach") and beam.visible, "flashlight returns to hand after wave")
	fp_target.queue_free()
	print("AVATAR GREETING: ", checks-failures, "/", checks)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(gs.SAVE_PATH))
	app.queue_free()
	await process_frame
	if DisplayServer.get_name() == "headless":
		for i in 10:
			OS.delay_msec(10)
			await process_frame
	quit(1 if failures else 0)
