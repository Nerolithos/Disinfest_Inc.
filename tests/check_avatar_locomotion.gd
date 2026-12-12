extends SceneTree
## Actual Main scene, physical W/Shift press events and a temporary wall.
var checks := 0
var failed := 0
var movie := false
var avatar: Node
var player: CharacterBody3D
var camera: Node
var main: Node
var proof_path := ""

func _initialize() -> void:
	call_deferred("_run")

func _check(flag: bool, label: String) -> void:
	checks += 1
	if not flag:
		failed += 1
		printerr("FAIL: " + label)

func _key(key: Key, held: bool, shift: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.shift_pressed = shift
	event.pressed = held
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _steps(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func _run() -> void:
	movie = DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--screens")
	if OS.get_cmdline_user_args().has("--player-fixture"):
		_build_player_fixture()
	else:
		change_scene_to_file("res://scenes/Main.tscn")
		await scene_changed
		main = current_scene
		player = main.get_node("Player")
		camera = main.get_node("CameraRig")
		main.call("_on_start_new_game", 2701, 0)
	avatar = player.get_node("AvatarMotion")
	camera.call("set_mode", 1, true)
	await _steps(12)
	var rig := player.get("_skeleton") as Skeleton3D
	var camera_pivot := camera.get("_pivot") as Node3D
	var lens := camera.call("get_camera") as Camera3D
	var v := root.get_node("GameState")
	var normal_distance := lens.global_position.distance_to(camera_pivot.global_position)
	_check(normal_distance > 2.3 and normal_distance < 2.46, "closer 2.38 m third-person distance")
	var origin := player.global_position
	_key(KEY_W, true)
	await _steps(33)
	_check(avatar.get("_state") == "Walk", "physical W launches the walk clip")
	var walk_travel := player.global_position.distance_to(origin)
	var walk_v := Vector2(player.get_real_velocity().x, player.get_real_velocity().z).length()
	var walk_row: PackedFloat32Array = avatar.get("_locomotion")
	var walk_lean := walk_row[2]
	var walk_tick := player.global_position
	var stamina: float = v.stamina
	if movie:
		await _snap("walk.png")
	# Shift modifier is applied both as a physical key and on the held W
	# event, reproducing the modifier combination from the actual game input.
	_key(KEY_SHIFT, true, true)
	_key(KEY_W, true, true)
	await _steps(33)
	var run_v := Vector2(player.get_real_velocity().x, player.get_real_velocity().z).length()
	var sprint_travel := player.global_position.distance_to(walk_tick)
	var sprint_row: PackedFloat32Array = avatar.get("_locomotion")
	_check(avatar.get("_state") == "Run", "physical Shift+W launches the sprint clip")
	_check(run_v > walk_v * 1.45, "sprint moves substantially faster")
	_check(sprint_travel > walk_travel * 1.36, "sprint traverses more floor during equal input")
	_check(sprint_row[2] > walk_lean + 0.28, "sprint uses separate forward-lean samples")
	_check(v.stamina < stamina - 6.0, "sprint spends stamina")
	_check(rig.get_bone_pose_rotation(rig.find_bone("J_Bip_R_Middle2")).angle_to(
		rig.get_bone_rest(rig.find_bone("J_Bip_R_Middle2")).basis.get_rotation_quaternion()) > 0.65,
		"crowbar remains gripped through open-animation retarget")
	if movie:
		await _snap("sprint.png")
	_key(KEY_SHIFT, false)
	_key(KEY_W, true)
	await _steps(22)
	_check(avatar.get("_state") == "Walk", "release Shift returns to the walk clip")
	_key(KEY_W, false)
	await _steps(24)
	_check(avatar.get("_state") == "Idle", "release W settles into idle")
	print("MOTION: walk %.2f m/s in %.2f m; sprint %.2f m/s in %.2f m; prep state walk/run/idle verified." % [walk_v,walk_travel,run_v,sprint_travel])
	var panel := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0,4.0,0.16)
	shape.shape = box
	panel.add_child(shape)
	main.add_child(panel)
	var base_z := camera_pivot.global_position.z
	panel.global_position = camera_pivot.global_position + Vector3(0.0,0.0,0.80)
	await _steps(10)
	var clipped := lens.global_position.distance_to(camera_pivot.global_position)
	_check(clipped < 0.70 and lens.global_position.z < base_z + 0.65, "closer camera retracts before rear wall")
	panel.queue_free()
	await _steps(36)
	var restored := lens.global_position.distance_to(camera_pivot.global_position)
	_check(restored > 2.30, "camera extends after obstructions clear")
	print("CAMERA: normal %.2f m, retracted %.2f m, clear %.2f m." % [normal_distance,clipped,restored])
	for m in [0,2,1]:
		camera.call("set_mode", m, true)
		_check(int(camera.get("current_mode")) == m, "camera mode " + str(m) + " remains reachable")
	_check(not get_root().gui_is_dragging(), "camera did not create modal input")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("LOCOMOTION/CAMERA: ", checks, " checks; ", failed, " failure(s)")
	# A fixed-fps headless run can finish before the real audio thread drains.
	var audio := root.get_node_or_null("AudioManager")
	if audio != null:
		for voice in audio.get_children():
			if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
				voice.stop()
				voice.stream = null
	main.queue_free()
	await process_frame
	if DisplayServer.get_name() == "headless":
		for _tick in 12:
			OS.delay_msec(15)
			await process_frame
	else:
		await process_frame
	call_deferred("quit", failed)

func _build_player_fixture() -> void:
	main = Node3D.new()
	root.add_child(main)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100.0, 0.4, 100.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	main.add_child(floor_body)
	floor_body.position.y = -0.2
	var player_script := load("res://src/player/PlayerController.gd") as Script
	player = player_script.new() as CharacterBody3D
	main.add_child(player)
	player.position.y = 0.08
	var rig_script := load("res://src/player/CameraRig.gd") as Script
	camera = rig_script.new()
	main.add_child(camera)
	camera.call("setup", player)
	player.set("camera_rig", camera)


func _snap(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png("/tmp/disinfest-locomotion-qa/" + filename)
	_check(result == OK, "native save " + filename)

