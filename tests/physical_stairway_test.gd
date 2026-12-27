extends SceneTree
## Holds real movement actions through colliding door frames and up continuous stairs.
## Floor autosaves run only in the isolated QA project user directory.

var checks := 0
var failures := 0
var game: Node3D
var player
var camera
var state
var climbed_height := 0.0
var _capture_dir := ""
var _capture_mid := false
var _upper_doors_used := 0
var _staged_frames := 0
var _staged_source_present := false

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok: print("[PASS] ",what)
	else:
		failures += 1
		push_error(what)

func _frames(n: int) -> void:
	for _i in range(n):
		await physics_frame

func _look_toward(horizontal: Vector3) -> void:
	camera.yaw = atan2(-horizontal.x,-horizontal.z)

func _hold_toward(target: Vector3, radius: float = 0.20, frames_max: int = 1500, expected_floor: int = -1, stair: Node3D = null) -> bool:
	Input.action_press("move_forward")
	var reached := false
	var opened_upper := false
	var old_floor: int = state.current_floor
	for _i in range(frames_max):
		if game._stair_transition:
			_staged_frames += 1
			if is_instance_valid(stair) and state.current_floor == old_floor:
				_staged_source_present = true
		if expected_floor >= 0 and state.current_floor == expected_floor and not game._stair_transition:
			reached = true
			break
		if is_instance_valid(stair):
			climbed_height = maxf(climbed_height, stair.to_local(player.global_position).y)
			if _capture_mid and climbed_height > 1.22:
				_capture_mid = false
				await _capture("02_held_movement_midflight")
			if not opened_upper and stair._upper_interactor.enabled and expected_floor >= 0:
				Input.action_release("move_forward")
				await _frames(6)
				_check(state.current_floor == old_floor and not stair.upper_door_open
					and stair._upper_leaf.visible and stair._upper_leaf.collision_layer == 1,
					"arrive on the actual %dF landing facing an already closed exit leaf" % old_floor)
				if old_floor == 0:
					await _capture("02a_upper_landing_closed_leaf")
				_activate_e()
				await _frames(31)
				_check(stair.upper_door_open and state.current_floor == old_floor,
					"upper E opens the door but displacement still determines the new floor")
				_upper_doors_used += 1
				opened_upper=true
				Input.action_press("move_forward")
		var d: Vector3 = target - player.global_position
		d.y = 0.0
		if d.length() < radius:
			if expected_floor < 0:
				reached = true
				break
			# Contract: movement is held through the threshold, then wait for
			# the staged transaction instead of walking out of the new spawn.
			Input.action_release("move_forward")
		else:
			_look_toward(d)
		await physics_frame
	Input.action_release("move_forward")
	await _frames(11)
	return reached

func _capture(label: String) -> void:
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	# Physics poses are earned by actual input. Freeze only while grabbing the frame.
	paused = true
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(_capture_dir.path_join(label + ".png"))
	paused = false


func _activate_e() -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	game._unhandled_input(event)

func _check_gate_and_climb(stair: Node3D, target: int, unlock: Callable) -> void:
	var origin_floor: int = state.current_floor
	_look_toward(stair.global_basis.z)
	await _frames(9)
	_activate_e()
	await _frames(42)
	_check(!stair.door_open and state.current_floor == origin_floor, "E cannot open locked %dF gate" % origin_floor)
	if origin_floor == 0:
		game._ui.hide_dialogue()
		await _capture("01a_locked_wall_fire_door")
	await _hold_toward(stair.to_global(Vector3(0,0,0.80)),0.12,35)
	_check(stair.to_local(player.global_position).z < stair.DOOR_TRACK_Z - 0.145, "closed %dF fire door blocks real movement" % origin_floor)
	unlock.call()
	await _frames(8)
	_activate_e()
	await _frames(38)
	_check(stair.door_open and state.current_floor == origin_floor, "E opens %dF door without changing floors" % origin_floor)
	if origin_floor == 0:
		await _capture("01_open_wall_fire_door")
		_capture_mid = not _capture_dir.is_empty()
	var walked := await _hold_toward(stair.to_global(Vector3(0,0,0.68)),0.15,80)
	_check(walked and state.current_floor == origin_floor, "crossing %dF doorway is not a teleport" % origin_floor)
	if origin_floor == 0:
		camera.set_mode(1,true)
		var motion: Node = player.get_node("AvatarMotion")
		var center: float = stair.throat_depth + stair.ENTRY_PAD
		await _hold_toward(stair.to_global(Vector3(0,0,center+2.75)),.13,170)
		_check(motion.get("_stairs") > .7 and motion.get("_grade") > .45, "uphill leg solver follows the visible flight")
		await _hold_toward(stair.to_global(Vector3(0,0,center+.74)),.13,160)
		_check(motion.get("_stairs") > .7 and motion.get("_grade") < -.45, "turning downhill reverses weight transfer")
		camera.set_mode(0,true)
	climbed_height = 0.0
	var end: Vector3 = stair.upper_landing_position() + stair.global_basis.z * 0.24
	await _hold_toward(end,0.12,245,target,stair)
	_check(climbed_height > 2.63, "held W physically climbs %dF stair flight (height %.2fm)" % [origin_floor,climbed_height])
	_check(state.current_floor == target and not is_instance_valid(stair), "upper landing advances to %dF, old stair freed" % target)
	if state.current_floor == target:
		_check(is_instance_valid(game._current_scene.arrival_stair), "matching arrival vestibule built")
		var arrived: Node3D = game._current_scene.arrival_stair
		if is_instance_valid(arrived):
			_check(not arrived.door_open and is_instance_valid(arrived._door_body) and arrived._door_body.visible
				and arrived._door_body.collision_layer == 1, "arrival door starts visibly closed with a persistent physical leaf")
			_look_toward(-arrived.global_basis.z)
			await _frames(9)
			if target == 1:
				await _capture("03a_arrival_closed_from_landing")
				await _hold_toward(arrived.to_global(Vector3(0,0,-0.8)),0.16,35)
				_check(arrived.to_local(player.global_position).z > arrived.DOOR_TRACK_Z + 0.145,
					"closed arrival leaf blocks first entry from the landing")
			_activate_e()
			await _frames(35)
			_check(arrived.door_open, "E opens arrival door from its landing")
			if target == 1:
				_activate_e()
				await _frames(35)
				_check(arrived.door_open and arrived._arrival_motion == 0, "door stays open if player occupies the threshold")
				game._ui.hide_dialogue()
			var through_entry := await _hold_toward(arrived.to_global(Vector3(0,0,-1.22)),0.21,80)
			_check(through_entry, "held W walks out of the arrival vestibule into %dF" % target)
			if target == 1:
				_look_toward(arrived.global_basis.z)
				await _frames(7)
				await _capture("03_arrival_at_01F")
				_activate_e()
				await _frames(36)
				_check(not arrived.door_open and arrived._door_body.collision_layer == 1, "E closes arrival door from the office")
				await _capture("04_arrival_door_closed")
				await _hold_toward(arrived.to_global(Vector3(0,0,0.82)),0.12,43)
				_check(arrived.to_local(player.global_position).z < arrived.DOOR_TRACK_Z - 0.145, "closed arrival door blocks return to vestibule")
				_activate_e()
				await _frames(35)
				_check(arrived.door_open and is_instance_valid(arrived._door_body) and arrived._door_body.collision_layer == 1,
					"reopening leaves the same collision-backed door folded beside the wall")
				_check(await _hold_toward(arrived.to_global(Vector3(0,0,1.0)),0.12,80), "held W reenters arrival vestibule")
				_activate_e()
				await _frames(35)
				_check(not arrived.door_open, "arrival door also closes from the vestibule")
				await _hold_toward(arrived.to_global(Vector3(0,0,-1.15)),0.12,43)
				_check(arrived.to_local(player.global_position).z > arrived.DOOR_TRACK_Z + 0.145, "closed door also blocks movement from the vestibule")
				_activate_e()
				await _frames(35)
				_check(await _hold_toward(arrived.to_global(Vector3(0,0,-1.15)),0.12,85) and state.current_floor == target,
					"repeat passage through arrival doorway never changes the current floor")
		var saved := FileAccess.open(state.SAVE_PATH,FileAccess.READ)
		var json = JSON.parse_string(saved.get_as_text()) if saved else null
		_check(json is Dictionary and int(json.get("current_floor",-1)) == target, "only the reached floor is autosaved")

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stair-capture-dir="):
			_capture_dir = arg.trim_prefix("--stair-capture-dir=")
			if not _capture_dir.begins_with("/tmp/"):
				_capture_dir = ""
			else:
				DirAccess.make_dir_recursive_absolute(_capture_dir)
	var qa_name := str(ProjectSettings.get_setting("application/config/name"))
	if not qa_name.begins_with("QA Stairwell "):
		qa_name = "QA Stairwell %d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
		ProjectSettings.set_setting("application/config/name", qa_name)
	var save_root := ProjectSettings.globalize_path("user://")
	if not save_root.contains(qa_name):
		push_error("Cannot isolate the QA save directory; original save not touched.")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(save_root) != OK:
		push_error("Cannot create a dedicated QA save directory.")
		quit(2)
		return
	game = load("res://scenes/Main.tscn").instantiate() as Node3D
	root.add_child(game)
	current_scene = game
	await process_frame
	player = game.get_node("Player")
	camera = game.get_node("CameraRig")
	state = root.get_node("GameState")
	game._on_start_new_game(770100, 0)
	camera.set_mode(0,true)
	await _frames(10)
	_check(await _hold_toward(Vector3(0,0,-2.35),0.20,650), "walked from street to reception using held movement")
	await _frames(12)
	_activate_e()
	for _frame in 240:
		if state.has_employee_badge:
			break
		await _frames(1)
	_check(state.has_employee_badge, "interact picked up real receptionist badge")
	_check(await _hold_toward(Vector3(4.67,0,-2.42),0.20,150), "walked around reception desk")
	_check(await _hold_toward(Vector3(4.67,0,-16.50),0.20,300), "walked through unlocked turnstiles")
	_check(await _hold_toward(Vector3(10.75,0,-16.50),0.19,160), "walked to east wall stair entrance")
	var lobby_stair: Node3D = game._current_scene.stairwell
	state.has_employee_badge = false # isolate the second badge check at the actual door
	await _check_gate_and_climb(lobby_stair,1, func(): state.has_employee_badge = true)

	# The lobby route above was continuous. For a deterministic 01F door/lock
	# test, stage the character on the actual room side before holding movement;
	# the normal seeded route to this room is verified separately by PCG BFS.
	game._load_floor(1, "OFFICE")
	var exit: Node3D = game._current_scene.stairwell
	var key: String = game._current_scene._exit_key_id
	_check(not key.is_empty(), "generated floor uses actual seed-defined access card")
	player.global_position = exit.to_global(Vector3(0,0.05,-1.0))
	await _frames(14)
	await _check_gate_and_climb(exit,2, func(): state.add_item(key,"QA Floor Key",1,"key"))

	game._load_floor(5, "SAFE_FLOOR")
	var safe_exit: Node3D = game._current_scene.stairwell
	player.global_position = safe_exit.to_global(Vector3(0,0.06,-1.02))
	await _frames(12)
	_look_toward(safe_exit.global_basis.z)
	_activate_e()
	await _frames(41)
	_check(safe_exit.door_open and state.current_floor == 5, "safe warehouse fire door opens without a key; stays on 05F")
	var end: Vector3 = safe_exit.upper_landing_position() + safe_exit.global_basis.z * 0.24
	climbed_height = 0.0
	await _hold_toward(end,0.12,250,6,safe_exit)
	_check(state.current_floor == 6 and climbed_height > 2.63,"05F to 06F reached by climbing, not interaction")

	game._load_floor(10,"BOSS_FLOOR")
	_check(not game._current_scene.authorize_boss_stairs(), "Boss staircase cannot be authorized before victory")
	state.bosses_defeated.append(10)
	game._on_boss_continue(11)
	_check(state.current_floor == 10 and game._current_scene._boss_stair_authorized, "Boss continue authorizes a door, not a teleport")
	var boss_exit: Node3D = game._current_scene.stairwell
	player.global_position = boss_exit.to_global(Vector3(0,0.06,-0.99))
	await _frames(12)
	_look_toward(boss_exit.global_basis.z)
	_activate_e()
	await _frames(41)
	_check(boss_exit.door_open and state.current_floor == 10, "post-Boss stair door opens without teleporting")
	var boss_end: Vector3 = boss_exit.upper_landing_position() + boss_exit.global_basis.z * 0.24
	climbed_height = 0.0
	await _hold_toward(boss_end,0.12,250,11,boss_exit)
	_check(state.current_floor == 11 and climbed_height > 2.63, "10F to 11F reached by climbing after the Boss authorization")
	_check(_upper_doors_used >= 4, "traversed four real upper-door interlocks")
	if OS.has_feature("web") or "--qa-stage-stair-load" in OS.get_cmdline_user_args():
		_check(_staged_frames>=20 and _staged_source_present,
			"staged transactions yield many frames and retain the old landing until loading curtain paints")
		print("STAIR_STAGED_FRAMES=",_staged_frames)
	print("STAIRWAY RUNTIME %d/%d" % [checks-failures,checks])
	for action in ["move_forward", "sprint"]: Input.action_release(action)
	paused = false
	game.queue_free()
	var audio_manager := root.get_node("AudioManager")
	for audio in audio_manager.get_children():
		if audio.has_method("stop"): audio.stop()
	await process_frame
	audio_manager.queue_free()
	await process_frame
	OS.delay_msec(380)
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(state.SAVE_PATH))
	DirAccess.remove_absolute(save_root)
	quit(0 if failures == 0 else 1)

