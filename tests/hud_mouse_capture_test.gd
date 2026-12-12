extends SceneTree
## The captured pointer stays directly over the crosshair. Send events through
## the viewport (including GUI hit-testing), not directly to the camera rig.

var rig: CameraRig
var ui: CanvasLayer
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _click(panel: Control, prefix: String) -> void:
	for control in panel.find_children("*", "Button", true, false):
		var button := control as Button
		if button.is_visible_in_tree() and button.text.begins_with(prefix):
			for pressed in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.position = button.get_global_rect().get_center()
				ev.global_position = ev.position
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = pressed
				root.push_input(ev, true)
			return
	_check(false, "missing visible button: " + prefix)

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		root.push_input(ev, true)

func _probe(label: String, playing := true) -> void:
	for i in 3:
		await process_frame
	var center := root.get_visible_rect().get_center()
	var before := Vector3(rig.yaw, rig.pitch, rig.iso_yaw)
	_check(paused != playing, label + " pause state")
	for delta in [Vector2(46, -21), Vector2(21, -3)]:
		var ev := InputEventMouseMotion.new()
		ev.position = center
		ev.global_position = center
		ev.relative = delta
		ev.screen_relative = delta
		root.push_input(ev, true)
	var after := Vector3(rig.yaw, rig.pitch, rig.iso_yaw)
	if playing:
		_check(root.gui_get_hovered_control() == null, label + " HUD lets the pointer through")
		if rig.current_mode != CameraRig.Mode.ISOMETRIC:
			_check(ui._crosshair.is_visible_in_tree() and ui._crosshair.get_global_rect().has_point(center),
				label + " crosshair visible at the captured position")
	if DisplayServer.get_name() != "headless":
		_check((Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) == playing, label + " pointer capture")
		if playing:
			if rig.current_mode == CameraRig.Mode.ISOMETRIC:
				_check(after.z < before.z, label + " horizontal orbit")
			else:
				_check(after.x < before.x and after.y > before.y, label + " yaw and pitch")
	if not playing:
		_check(after == before, label + " blocks camera motion")
	print("POINTER ", label, " mode=", rig.current_mode, " delta=", after - before)

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	rig = current_scene._camera_rig
	ui = current_scene._ui
	for i in 5:
		await process_frame
	_click(ui._title_panel, "开始调查")
	await _probe("street")
	_check(ui._hotbar_panel.get_mouse_filter_with_override() == Control.MOUSE_FILTER_IGNORE,
		"equipment panel also passes pointer input")
	for mode in [CameraRig.Mode.ISOMETRIC, CameraRig.Mode.FIRST_PERSON, CameraRig.Mode.THIRD_PERSON]:
		_key(KEY_V)
		_check(rig.current_mode == mode, "V changes to mode %d" % mode)
		await _probe("camera %d" % mode)
	_key(KEY_ESCAPE)
	await _probe("paused", false)
	_click(ui._pause_panel, "继续游戏")
	await _probe("resume button")
	_key(KEY_TAB)
	await _probe("notebook", false)
	_key(KEY_TAB)
	await _probe("notebook closed")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if DisplayServer.get_name() == "headless":
		print("Headless: GUI and modal checks only; run with a display to verify captured motion.")
	paused = false
	current_scene.queue_free()
	for voice in root.get_node("AudioManager").find_children("*", "", true, false):
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	for i in 14:
		OS.delay_msec(12)
		await process_frame
	print("HUD_MOUSE ", checks, " checks / ", failures, " failures")
	quit(1 if failures else 0)
