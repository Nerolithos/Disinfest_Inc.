extends SceneTree
## Run with Godot --headless --path game -s res://tests/runtime_playability_test.gd
## Uses the real entry scene and does not write the player's save slot.

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _send_press(game: Node, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	game._unhandled_input(event)

func _run() -> void:
	var game := load("res://scenes/Main.tscn").instantiate() as Node3D
	root.add_child(game)
	current_scene = game
	await process_frame
	var ui = game.get_node("GameUI")
	var player = game.get_node("Player")
	var camera_rig = game.get_node("CameraRig")
	var state := root.get_node("GameState")
	_check(paused and ui._title_panel.visible, "title freezes the backdrop, while remaining visible")
	game._on_start_new_game(20261210, 0)
	await physics_frame
	await process_frame
	_check(not paused and not ui._title_panel.visible, "new game dismisses title and unpauses world")
	game._refresh_objective()
	_check(ui._objective_label.text.contains("领取工牌"), "street objective explains badge")
	state.has_employee_badge = true
	game._refresh_objective()
	_check(ui._objective_label.text.contains("东侧"), "badge updates the objective to the eastern stairs")
	_send_press(game, &"pause_menu")
	_check(paused and ui._pause_panel.visible and not player.can_process() and ui.can_process(), "pause stops player and retains UI")
	_send_press(game, &"pause_menu")
	_check(not paused and not ui._pause_panel.visible, "Esc resumes paused world")
	_send_press(game, &"inventory_toggle")
	_check(paused and ui._inv_panel.visible and not player.can_process(), "inventory freezes world")
	_send_press(game, &"pause_menu")
	_check(not paused and not ui._inv_panel.visible, "Esc closes inventory without opening pause")
	state.flashlight_battery = 37.0
	ui._refresh_camera_header()
	_check(ui._cam_label.text.contains("37%"), "battery reflects current charge")

	# Put the real rig in open space. Add a static wall on the third-person
	# camera path and let the physics server synchronize before checking.
	player.global_position = Vector3(200.0, 4.0, 200.0)
	camera_rig.yaw = 0.0
	camera_rig.pitch = 0.0
	camera_rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	var clear_distance: float = camera_rig.get_camera().global_position.z - 200.0
	_check(absf(clear_distance - CameraRig.CAMERA_DISTANCE) < 0.06, "unobstructed shoulder camera extends to its design distance")
	var body := StaticBody3D.new()
	body.position = Vector3(200.4, 5.4, 201.0)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 4.0, 0.2)
	collider.shape = box
	body.add_child(collider)
	game.add_child(body)
	await physics_frame
	await physics_frame
	await process_frame
	camera_rig.update_camera(1.0 / 60.0, 0.0, false)
	_check(camera_rig.get_camera().global_position.z < 200.9, "camera immediately retracts to the near side of the wall")
	body.queue_free()
	camera_rig.cycle_mode()
	_check(camera_rig.current_mode == CameraRig.Mode.ISOMETRIC and not ui._crosshair.visible, "V cycles to isometric; no crosshair")
	camera_rig.cycle_mode()
	_check(camera_rig.current_mode == CameraRig.Mode.FIRST_PERSON and ui._crosshair.visible, "V cycles to first-person; crosshair restored")
	_check(camera_rig.get_camera().global_position.distance_to(player.global_position + Vector3(0, 1.4, 0)) < 0.25, "first-person snaps to eye without crossing the wall")

	game._load_floor(1, "OFFICE")
	_check(state.current_floor == 1 and game._current_blueprint != null, "procedural floor replaces the lobby")
	var exit_key := ""
	for entry in game._current_blueprint.interactables:
		if entry.kind == "exit_stairwell":
			exit_key = str(entry.data.get("locked_key_id", ""))
			break
	game._refresh_objective()
	_check(not exit_key.is_empty() and ui._objective_label.text.contains("门禁卡"), "locked floor prompts for key without revealing its location")
	state.floor_keys.append(exit_key)
	game._load_floor(1, "OFFICE", true)
	game._refresh_objective()
	_check(state.has_key(exit_key) and not ui._objective_label.text.contains("门禁卡"), "resuming retains a stored key and updates the objective")
	_check(game.get_node("WorldContainer").get_child_count() == 1, "no stale collision or interaction objects remain after reload")
	_send_press(game, &"pause_menu")
	ui.emit_signal("return_to_title_requested")
	_check(paused and ui._title_panel.visible and not ui._pause_panel.visible, "return to title from pause resets modal state")
	game._on_start_new_game(20261210, 5)
	_check(not paused and state.current_floor == 5, "a new run from returned title unpauses")
	game._refresh_objective()
	_check(ui._objective_label.text.contains("补给"), "safe floor prompts for supplies")
	game._open_boss_choice(10)
	_check(paused and ui._boss_choice_panel.visible, "boss choice freezes world and remains clickable")
	# Flush stopped audio playbacks and queued floor scenes before engine exit.
	paused = false
	game.queue_free()
	var audio_manager := root.get_node("AudioManager")
	for audio in audio_manager.get_children():
		if audio.has_method("stop"):
			audio.stop()
	await process_frame
	audio_manager.queue_free()
	await create_timer(0.3, true).timeout
	print("PLAYABILITY: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

