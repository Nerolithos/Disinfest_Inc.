extends SceneTree

const Rig = preload("res://src/player/CameraRig.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(description)


func _key(code: Key, shift := false, echo := false, down := true, meta := false, symbol := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.shift_pressed = shift
	event.echo = echo
	event.meta_pressed = meta
	event.unicode = symbol
	root.push_input(event, true)


func _settle(rig: CameraRig) -> float:
	for i in 72:
		rig.update_camera(1.0 / 60.0, 0.0, false)
	return rig.get_node("CameraPivot").global_position.distance_to(rig.get_camera().global_position)


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var avatar := Node3D.new()
	stage.add_child(avatar)
	var rig := Rig.new()
	stage.add_child(rig)
	rig.setup(avatar)
	rig.yaw = .31
	rig.pitch = -.12
	rig.set_mode(Rig.Mode.THIRD_PERSON, true)
	var camera := rig.get_camera()
	var aim := rig.get_aim_forward()
	var walk_dir := rig.get_move_basis()
	var original_fov := camera.fov
	_expect(is_equal_approx(_settle(rig), 2.38), "original framing is default")

	_key(KEY_MINUS)
	# The input changes the target immediately, but the view still eases outward.
	_expect(is_equal_approx(rig.get_third_person_distance(), 3.25), "minus chooses only farther step")
	rig.update_camera(1.0 / 60.0, 0.0, false)
	var mid_distance: float = rig.get_node("CameraPivot").global_position.distance_to(camera.global_position)
	_expect(mid_distance > 2.38 and mid_distance < 3.25, "camera eases instead of teleporting")
	_key(KEY_MINUS)
	_expect(is_equal_approx(_settle(rig), 3.25), "far bound does not loop")
	_key(KEY_EQUAL)
	_expect(is_equal_approx(_settle(rig), 2.38), "unshifted equals returns to original")
	_key(KEY_EQUAL, true)
	_expect(is_equal_approx(_settle(rig), 1.79), "shift-equals reaches near")
	_key(KEY_PLUS, false, true)
	_key(KEY_PLUS, false, false, false)
	_key(KEY_PLUS, false, false, true, true)
	_expect(is_equal_approx(rig.get_third_person_distance(), 1.79), "echo, release, and system shortcuts cannot change framing")
	_key(KEY_KP_ADD)
	_expect(is_equal_approx(_settle(rig), 1.30), "keypad plus reaches closest framing")
	_key(KEY_PLUS)
	_expect(is_equal_approx(_settle(rig), 1.30), "close bound does not loop")
	_expect(is_equal_approx(camera.fov, original_fov) and aim.distance_to(rig.get_aim_forward()) < .0001 and walk_dir.is_equal_approx(rig.get_move_basis()), "zoom preserves FOV, aim and movement basis")
	_key(KEY_KP_SUBTRACT)
	_expect(is_equal_approx(_settle(rig), 1.79), "keypad minus selects next farther step")
	_key(KEY_NONE, false, false, true, false, 43)
	_expect(is_equal_approx(_settle(rig), 1.30), "layout-specific literal plus is accepted")

	rig.set_rifle_scope(true)
	var scope_view := camera.global_transform
	var scope_fov := camera.fov
	_key(KEY_MINUS)
	_expect(rig.is_rifle_scoped() and is_equal_approx(scope_fov, 37.0) and camera.global_transform.is_equal_approx(scope_view), "minus never modifies active scope or its lens")
	rig.set_rifle_scope(false)
	_expect(is_equal_approx(_settle(rig), 1.30), "scope exit recovers chosen third-person distance")
	for mode in [Rig.Mode.ISOMETRIC, Rig.Mode.FIRST_PERSON]:
		rig.set_mode(mode, true)
		var mode_view := camera.global_transform
		_key(KEY_MINUS)
		_expect(camera.global_transform.is_equal_approx(mode_view) and is_equal_approx(rig.get_third_person_distance(), 1.30), "non-third-person mode %s ignores zoom input" % mode)
	rig.set_mode(Rig.Mode.THIRD_PERSON, true)
	paused = true
	_key(KEY_MINUS)
	paused = false
	_expect(is_equal_approx(_settle(rig), 1.30), "paused view cannot change framing")

	rig.yaw = 0
	rig.pitch = 0
	rig.set_mode(Rig.Mode.THIRD_PERSON, true)
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 2.8, .24)
	collision.shape = box
	wall.add_child(collision)
	wall.position = Vector3(.35, 1.18, 1.05)
	stage.add_child(wall)
	await physics_frame
	await physics_frame
	_expect(_settle(rig) < .8 and camera.global_position.z > .4, "closest framing retracts before a physical wall")
	_key(KEY_MINUS)
	_key(KEY_MINUS)
	_key(KEY_MINUS)
	_expect(is_equal_approx(rig.get_third_person_distance(), 3.25) and _settle(rig) < .8, "farther framing remains clipped by the same physical wall")
	wall.queue_free()
	await process_frame
	await physics_frame
	await physics_frame
	_expect(is_equal_approx(_settle(rig), 3.25), "camera returns to selected distance as the obstacle clears")
	await _verify_main_game(stage)
	print("THIRD_PERSON_CAMERA_ZOOM ", _checks, " checks / ", _failures, " failures")
	quit(1 if _failures else 0)


func _verify_main_game(stage: Node3D) -> void:
	stage.queue_free()
	await process_frame
	if "--rig-only" in OS.get_cmdline_user_args():
		return
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	var main_scene := load(path) as PackedScene
	_expect(main_scene != null, "project F5 entry scene loads")
	if main_scene == null:
		return
	var game := main_scene.instantiate()
	root.add_child(game)
	await process_frame
	var rig := game.find_child("CameraRig", true, false) as CameraRig
	_expect(rig != null and is_instance_valid(rig.get_camera()), "F5 startup constructs the zoomable native camera")
	if rig == null:
		game.queue_free()
		await process_frame
		return
	# Exercise the real root scene, but isolate from title-menu input focus.
	paused = false
	root.gui_release_focus()
	rig.set_mode(Rig.Mode.THIRD_PERSON, true)
	_key(KEY_EQUAL)
	_expect(is_equal_approx(rig.get_third_person_distance(), 1.79), "equals reaches the actual game camera from the viewport")
	game.queue_free()
	await process_frame

