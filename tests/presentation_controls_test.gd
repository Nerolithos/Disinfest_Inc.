extends SceneTree
## Isolated preferences, canonical Main scene and actual OptionButton signal.
var checks := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, why: String) -> void:
	checks += 1
	if not value:
		failed += 1
		printerr("FAIL PRESENTATION: ", why)

func run() -> void:
	if not str(ProjectSettings.get_setting("application/config/name")).begins_with("DISINFEST QA "):
		printerr("Use an isolated DISINFEST QA project name.")
		quit(2)
		return
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var app = current_scene
	app._on_start_new_game(77601, 0)
	await physics_frame
	app._toggle_pause()
	var notice: Label = app._ui._controls_hint
	var selector: OptionButton = app._ui._shake_option
	var rig: CameraRig = app._camera_rig
	var cam: Camera3D = rig.get_camera()
	check(paused and selector.is_visible_in_tree() and selector.item_count == 3, "pause menu exposes three strengths")
	check(notice.text.contains("滑铲") and not notice.text.contains("下潜"), "land controls are readable at entry")
	if DisplayServer.get_name() != "headless":
		var switch: Button = app._ui._illustration_button
		var start := rig.is_illustrated()
		check(switch.is_visible_in_tree() and switch.text.contains("画面风格"), "pause exposes the render toggle")
		check(cam.has_node("NightIllustration"), "3D pass is attached to the gameplay camera, not the HUD")
		switch.pressed.emit()
		check(rig.is_illustrated() != start and paused, "changing the render pass keeps the world paused")
		var ink_cfg := ConfigFile.new()
		check(ink_cfg.load("user://illustration.cfg") == OK and ink_cfg.get_value("night", "illustrated") == (not start), "remember the render mode separately from camera shake")
		switch.pressed.emit()
		check(rig.is_illustrated() == start and selector.is_visible_in_tree(), "reversible style switch")
	selector.select(2)
	selector.item_selected.emit(2)
	check(float(rig.shake_strength) == 0.0, "off reaches native camera through real signal")
	var stored := ConfigFile.new()
	check(stored.load("user://presentation.cfg") == OK and stored.get_value("camera", "shake_level") == 2, "separate config remembers change")
	rig.set_shake_strength(1.0)
	app._load_presentation_preferences()
	check(selector.selected == 2 and float(rig.shake_strength) == 0.0, "load restores both setting widget and actual camera")
	app._toggle_pause()
	if DisplayServer.get_name() != "headless":
		var start := rig.is_illustrated()
		for pass_no in 2:
			for down in [true, false]:
				var key := InputEventKey.new()
				key.keycode = KEY_F6
				key.physical_keycode = KEY_F6
				key.pressed = down
				root.push_input(key, true)
			check(rig.is_illustrated() == (start if pass_no == 1 else not start), "F6 changes the same camera pass")
	rig.add_shake(0.85)
	rig.update_camera(1.0/60.0, 0.0, false)
	check(is_zero_approx(cam.h_offset) and is_zero_approx(cam.v_offset), "off eliminates lateral shake")
	app._set_preferred_shake(1)
	check(absf(float(rig.shake_strength) - 0.45) < 0.001, "low mode stays at nonzero bounded strength")
	rig.shake_trauma = 0.85
	rig.update_camera(1.0/60.0, 0.0, false)
	check(absf(cam.h_offset) <= 0.85 * 0.85 * 0.14 * 0.45 + 0.0001 and absf(cam.v_offset) <= 0.85 * 0.85 * 0.14 * 0.45 + 0.0001, "weak shake is bounded")
	# The early-water schedule moved the natural flooded floor away from the
	# old 77601 fixture. Test the actual menu route, not a forced theme.
	app._return_to_title()
	await physics_frame
	var flood: Button
	for entry in app._ui._title_panel.find_children("*", "Button", true, false):
		if entry.text.contains("09F 淹水层试玩"):
			flood = entry
			break
	check(is_instance_valid(flood) and flood.is_visible_in_tree(), "the 09F demo is available")
	if is_instance_valid(flood):
		flood.pressed.emit()
	await physics_frame
	check(not paused and app._current_blueprint != null and app._current_blueprint.theme_id == "SUBMERGED", "real demo enters a natural flood")
	check(notice.text.contains("Space 上浮") and not notice.text.contains("滑铲"), "naturally flooded floor teaches swimming instead of dash")
	app._load_floor(5)
	await physics_frame
	check(notice.text.contains("滑铲") and selector.selected == 1, "dry floor restores bindings, preference stays")
	var a := root.get_node("AudioManager")
	for child in a.find_children("*", "", true, false):
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
			child.stop()
			child.stream = null
	app.queue_free()
	await process_frame
	for i in 14:
		OS.delay_msec(12)
		await process_frame
	print("PRESENTATION CONTROLS: ", checks - failed, "/", checks)
	quit(0 if failed == 0 else 1)
