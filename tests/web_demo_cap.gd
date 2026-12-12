extends SceneTree
## Run with --headless --script tests/web_demo_cap.gd -- --test-web-cap
var failed := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, desc: String) -> void:
	print("[PASS] " if ok else "[FAIL] ",desc)
	if not ok: failed += 1
func _run() -> void:
	var state = root.get_node("GameState")
	if not state.is_web_demo() or FileAccess.file_exists(state.slot_path(4)):
		push_error("Require --test-web-cap and clean user data (slot 4).")
		quit(1)
		return
	state.release_slot = 4
	var path: String = state.slot_path(4)
	var game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._on_start_new_game(555, 11)
	check(state.current_floor == 0 and not game._is_playing,"11F start rejected")
	game._on_start_new_game(555, 9)
	game._advance_to_floor(10)
	await process_frame
	var room = game._current_scene
	check(state.current_floor == 10 and room.boss_node != null,"09F to 10F, Auditor present")
	check(state.release_summary(4).current_floor == 10 and state.latest_release_slot() != 4,"separate trial slot")
	room.boss_node.hp = 0.0
	room.boss_node._finish_defeat()
	check(room.boss_portal_interact.enabled and state.bosses_defeated.has(10),"boss signal unlocks extraction")
	check(not room.authorize_boss_stairs(),"stair authorization denied")
	var saved := FileAccess.get_file_as_string(path)
	room.stairwell.upper_landing_reached.emit(11)
	room.floor_transition_requested.emit(11)
	game._on_boss_continue(11)
	game._load_floor(11)
	check(game._current_scene == room and state.current_floor == 10 and not room._boss_stair_authorized,"landing, transition, continue and load blocked")
	check(saved == FileAccess.get_file_as_string(path),"blocked transitions do not autosave")
	room.boss_portal_interact.triggered.emit(room.boss_portal_interact,game._player)
	var buttons = game._ui._boss_choice_panel.find_children("*","Button",true,false)
	check(game._boss_decision_open and buttons.size() == 1,"terminal offers only extraction")
	buttons[0].pressed.emit()
	check(state.current_floor == 0 and not paused and state.release_summary(4).current_floor == 0,"returns to lobby, unpauses, saves")
	var bad = state.to_save_dict()
	bad.current_floor = 11
	bad.global_seed = 998
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(bad))
	f.close()
	check(not state.has_save_file() and not state.load_game() and state.global_seed == 555,"invalid slot ignored without mutation")
	check(not state.save_game() and FileAccess.get_file_as_string(path) == JSON.stringify(bad),"invalid slot protected")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame
	game.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.4).timeout
	print("DEMO_CAP failures=",failed)
	quit(failed)
