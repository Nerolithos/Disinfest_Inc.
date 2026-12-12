extends SceneTree
## Start each case by clicking its real menu shortcut, then take the actor to
## the panel via movement input. No position warp, enemy freeze or edited saves.
## Fixed 60 Hz. Optional --proof=/tmp/... emits views without puzzle answers.
const SEEDS := {"ARCHIVE":77602, "MAINTENANCE":77605, "SURREAL":77613}
var app: Node
var player: CharacterBody3D
var world: Node
var ui: CanvasLayer
var proof := ""
var checked := 0
var failed := 0

func check(ok: bool, detail: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		printerr("FAIL: ", detail)

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func picture(title: String) -> void:
	if not proof.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(proof.path_join(title+".png")) != OK:
			check(false,"capture: " + title)

func click(point: Vector2) -> void:
	root.set_disable_input(false)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event, true)
	root.set_disable_input(true)

func key(code: Key) -> void:
	root.set_disable_input(false)
	for down in [true,false]:
		var ev := InputEventKey.new()
		ev.pressed = down
		ev.physical_keycode = code
		ev.keycode = code
		root.push_input(ev,true)
	root.set_disable_input(true)

func _walk_to(dock: Node3D, code: String) -> void:
	var initial := player.global_position
	var d := dock.global_position - initial
	d.y = 0
	var yaw := atan2(-d.x,-d.z)
	app._camera_rig.pitch = -.11
	for i in 26:
		app._camera_rig.yaw = lerp_angle(0, yaw, smoothstep(0,25,i))
		await process_frame
	Input.action_press("move_forward")
	var last := initial
	var step := 0.0
	for i in 500:
		await process_frame
		var pos := player.global_position
		step = maxf(step, pos.distance_to(last))
		last = pos
		var diff := dock.global_position - pos
		diff.y = 0
		if diff.length() < (.86 if code == "SURREAL" else .69):
			break
		if i > 24 and player.velocity.length() < .03:
			break
		app._camera_rig.yaw = lerp_angle(app._camera_rig.yaw,atan2(-diff.x, -diff.z),.18)
	Input.action_release("move_forward")
	for i in 24:
		app._camera_rig.yaw = lerp_angle(yaw, -.46, smoothstep(0,23,i))
		await process_frame
	print("WALK ",code," start ",initial," end ",player.global_position," moved ",initial.distance_to(player.global_position)," peak ",step)
	check(initial.distance_to(player.global_position)>3 and step<.14,code+" normal walking")
	check(player._nearest_interactable==dock,code+" activated dock")
	await picture("in-world-"+code)

func _run() -> void:
	if not str(ProjectSettings.get_setting("application/config/name")).begins_with("DISINFEST QA "):
		printerr("Use an isolated DISINFEST QA project name.")
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof=/tmp/"):
			proof = arg.trim_prefix("--proof=").simplify_path()
			if proof.begins_with("/tmp/"):
				DirAccess.make_dir_recursive_absolute(proof)
			else:
				proof = ""
	AudioServer.set_bus_mute(0,true)
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	app = current_scene
	player = app._player
	world = root.get_node("GameState")
	ui = app._ui
	root.set_disable_input(true)
	for move in ["move_forward","move_back","move_left","move_right","sprint","crouch"]:
		InputMap.action_erase_events(move)
	await frames(7)
	var title_font: Font = ui._badge_label.get_theme_font("font")
	if OS.get_name() == "macOS" and OS.get_system_fonts().has("Hiragino Sans GB"):
		check(title_font.has_char("迟".unicode_at(0)) and title_font.has_char("远".unicode_at(0)), "explicit fallback for simplified characters")
	await picture("menu")
	for code in SEEDS:
		var entry := ui._title_panel.find_child("Shift_"+code, true, false) as Button
		check(entry != null and entry.is_visible_in_tree() and root.get_visible_rect().encloses(entry.get_global_rect()), code+" visible case shortcut")
		if entry == null:
			continue
		await frames(2)
		click(entry.get_global_rect().get_center())
		await frames(10)
		if paused:
			printerr("FAIL: menu did not close")
			quit(1)
			return
		var floor_node: Node3D = app._current_scene
		var art := floor_node.get_node("DreamEcology_" + code)
		var room := art.get_node_or_null("AnomalousOptics" if code == "SURREAL" else "LogisticsDispatch")
		check(world.global_seed == SEEDS[code] and world.current_floor == 3 and app._current_blueprint.theme_id == code, code+" menu jump")
		var chosen: int = {"ARCHIVE":2,"MAINTENANCE":1,"SURREAL":2}[code]
		if code == "SURREAL":
			Input.action_press("flashlight_toggle")
			await frames(1)
			Input.action_release("flashlight_toggle")
			await frames(3)
			check(world.flashlight_on,"blackout can light the way")
		check(room != null and room.stations.size() > chosen, code+" wall mount available")
		if not is_instance_valid(room) or room.stations.size() <= chosen:
			app._return_to_title()
			await frames(5)
			continue
		var dock = room.stations[chosen]
		await _walk_to(dock, code)
		if player._nearest_interactable == dock:
			check(ui._prompt_key.visible and ui._prompt_label.text.contains(room.puzzle.HEADINGS[code]), code+" matching case prompt")
			key(KEY_E)
			await frames(8)
			await picture("touch-"+code)
			await frames(21)
			var screen := get_first_node_in_group("night_shift_console")
			check(paused and screen != null and ui._hud_root.modulate.a == 0,code+" modal isolates UI")
			if screen:
				await picture("open-"+code)
				key(KEY_ENTER)
				await frames(10)
				check(not room.complete and room.puzzle.attempts == 1 and not room.puzzle.feedback.is_empty(),code+" wrong first try")
				key(KEY_H)
				await frames(10)
				check(room.puzzle.hints == 1,code+" hint")
				key(KEY_SPACE)
				await frames(8)
				if code == "ARCHIVE":
					key(KEY_RIGHT)
					await frames(5)
					key(KEY_SPACE)
					await frames(10)
				check(room.puzzle.edits == 1 and room.puzzle.values != room.puzzle.initial, code+" visible edit")
				key(KEY_Z)
				await frames(4)
				check(room.puzzle.edits == 0 and room.puzzle.values == room.puzzle.initial,code+" undo")
				key(KEY_ESCAPE)
				await frames(6)
				check(not paused and not app._is_paused and ui._hud_root.modulate.a == 1,code+" Esc restores HUD")
				key(KEY_I)
				await frames(5)
				var notes: String = ui._inv_panel.journal.get_parsed_text()
				check(notes.contains(room.puzzle.HEADINGS[code]) and not notes.contains(room.puzzle.STAMPS[code]),code+" unsolved case notebook")
				await picture("diary-"+code)
				key(KEY_I)
				await frames(3)
		app._return_to_title()
		await frames(5)
	await cleanup()
	print("NIGHT SHIFT INPUT ",checked-failed,"/",checked)
	quit(1 if failed else 0)

func cleanup() -> void:
	paused = false
	app.queue_free()
	for audio in root.get_node("AudioManager").find_children("*","",true,false):
		if audio is AudioStreamPlayer or audio is AudioStreamPlayer3D:
			audio.stop()
			audio.stream = null
	for i in 14:
		OS.delay_msec(12)
		await process_frame
