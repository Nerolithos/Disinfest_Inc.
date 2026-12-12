extends SceneTree
## Real Main, real office terminal, both sides of the inventory pause.
## Use tests/run_upgrade_qa.sh or a separate QA application (never a live save).
var checks := 0
var failed := 0
var capture_dir := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL: ", detail)

func _key(code: Key) -> void:
	# Exercise the actual bindings and GUI propagation without admitting
	# unrelated desktop events between frames during a native capture.
	root.set_disable_input(false)
	for press in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = press
		root.push_input(e, true)
	root.set_disable_input(true)

func _capture(label: String) -> void:
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture_dir.path_join(label + ".png")) == OK, "save " + label)

func _frames(n: int) -> void:
	for frame in n:
		await process_frame

func _run() -> void:
	if not str(ProjectSettings.get_setting("application/config/name")).begins_with("DISINFEST QA "):
		printerr("Use an isolated DISINFEST QA project name.")
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof="):
			capture_dir = arg.trim_prefix("--proof=")
	AudioServer.set_bus_mute(0,true)
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var app = current_scene
	var state = root.get_node("GameState")
	app._on_start_new_game(20261218, 1)
	app._load_floor(1, "OFFICE")
	root.set_disable_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
	await _frames(3)
	var ui = app._ui
	var book = ui._inv_panel
	var player = app._player
	var terminal: Node3D
	for item in get_nodes_in_group("interactables"):
		if item.kind == "office_terminal":
			terminal = item
			break
	if terminal == null:
		printerr("FAIL: test seed lost its office terminal")
		quit(1)
		return
	var station: Vector3 = terminal.global_position + terminal.global_basis.z * 1.06
	player.global_position = Vector3(station.x,0.03,station.z)
	player.velocity = Vector3.ZERO
	app._camera_rig.yaw = terminal.global_rotation.y
	app._camera_rig.pitch = -0.12
	player._visual_root.rotation.y = terminal.global_rotation.y
	app._camera_rig.set_mode(1,true)
	await _frames(18)
	_check(player._nearest_interactable == terminal, "real E targets terminal")
	_check(ui._prompt_key.visible and ui._prompt_panel.visible and ui._prompt_label.text == terminal.get_prompt().trim_prefix("[E]").strip_edges(), "keycap and terminal caption")
	_check(absf(ui._prompt_panel.get_rect().get_center().x - ui._hud_root.size.x * 0.5) < 2, "prompt centered")
	_check(not book.visible and book.entries.is_empty(), "no unseen terminal entries")
	_key(KEY_E)
	await _frames(10)
	var memo: String = ui._dialogue_text.text
	_check(ui._dialogue_panel.visible and ui._dialogue_speaker.text == "办公终端" and not memo.is_empty(), "terminal spoke")
	_check(book.entries.size() == 1 and book.entries[0].text == memo, "only what was read")
	await _capture("terminal")
	var remaining: float = ui._dialogue_timer
	_key(KEY_I)
	await _frames(4)
	_check(app._inv_open and paused and book.is_visible_in_tree() and ui._hud_root.modulate.a == 0, "I pauses the world and hides HUD")
	_check(ui._dialogue_timer == remaining and book.journal.get_parsed_text().contains(memo), "dialogue time frozen and memo available")
	_check(book.supplies.get_parsed_text().contains("绷带") and book.supplies.get_parsed_text().contains("电池"), "supplies still readable")
	_check(book.get_rect().encloses(book.journal.get_global_rect()) and not book.supplies.get_global_rect().intersects(book.journal.get_global_rect()), "two columns separated")
	await _capture("notebook")
	_key(KEY_TAB)
	await _frames(2)
	_check(not app._inv_open and not paused and ui._hud_root.modulate.a == 1, "Tab resumes")
	_key(KEY_TAB)
	await _frames(2)
	_check(app._inv_open and paused, "Tab also opens")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not app._inv_open and not app._is_paused and not paused, "Esc closes the book without opening pause")
	# Stress only after capturing the unmodified in-world exchange.
	for i in 30:
		state.message_logged.emit("[I] 物件 %02d" % i)
	state.message_logged.emit("[I] 物件 29")
	_check(book.entries.size() == 24 and book.entries[1].text.ends_with("28"), "bounded, skips adjacent duplicates")
	_check(ui._log_label.visible and ui._log_label.text.ends_with("29"), "one receipt, not a stack")
	ui._update_notices(20.0)
	_check(not ui._log_label.visible and ui._controls_hint.modulate.a == 0, "receipts and reminders fade from gameplay")
	_key(KEY_ESCAPE)
	_check(paused and ui._controls_hint.modulate.a == 1, "pause recalls controls")
	_key(KEY_ESCAPE)
	state.add_item("grenade", "第八栏")
	state.add_item("c4", "第七栏")
	state.add_item("scoped_rifle", "第六栏")
	await _frames(3)
	_check(ui._hotbar_labels.size() == 8 and ui._hotbar_labels.all(func(lb): return lb.visible), "eight slots supported")
	_check(not ui._hotbar_panel.get_global_rect().intersects(ui._prompt_panel.get_global_rect()), "prompt clear of expanded slots")
	_key(KEY_I)
	await _frames(3)
	var text: String = book.journal.get_parsed_text()
	_check(text.contains(memo) and text.contains("[I] 物件 29"), "preserves rare spoken notes and literal brackets")
	_check(book.journal.get_v_scroll_bar().visible and book.supplies.get_v_scroll_bar().visible, "both long columns scroll")
	_key(KEY_I)
	app._load_floor(5)
	await _frames(3)
	_check(not book.entries.any(func(entry): return entry.text == memo), "no previous floor memos")
	_check(book.entries.any(func(entry): return entry.speaker == "安全屋补给区"), "new arrival broadcast retained")
	app._on_start_new_game(99001, 0)
	await _frames(2)
	_check(book.entries.is_empty() and not book.visible and not paused, "clean start on next run")
	app.queue_free()
	for audio in root.get_node("AudioManager").find_children("*","",true,false):
		if audio is AudioStreamPlayer or audio is AudioStreamPlayer3D:
			audio.stop()
			audio.stream = null
	for i in 14:
		OS.delay_msec(12)
		await process_frame
	print("FIELD NOTEBOOK ", checks-failed, "/", checks)
	quit(0 if failed == 0 else 1)
