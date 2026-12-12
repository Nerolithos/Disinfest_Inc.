extends SceneTree
## Full interaction smoke through Main. Use -- --proof=/tmp/name to save native proof.
const SURFACE := preload("res://shaders/dream_floor_projection.gdshader")
const Board := preload("res://src/rendering/NightShiftPuzzle.gd")
var checks := 0
var failures := 0
var game: Node
var actor: Node
var state: Node
var _save_root := ""

func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		# Native captures use injected viewport events, not physical keystrokes.
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await physics_frame

func mouse(at: Vector2, right := false) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e,true)
		await physics_frame

func select(console: Node, cell: int, reverse := false) -> void:
	var step := 0
	while console.cursor != cell and step < 15:
		await key(KEY_RIGHT)
		step += 1
	check(console.cursor == cell, "Keyboard selects an active slot")
	await key(KEY_Q if reverse else KEY_SPACE)

func desk(game_floor: Node3D) -> Node:
	var tile: String = game_floor.blueprint.theme_id
	var art := game_floor.get_node("DreamEcology_" + tile)
	return art.get_node_or_null("AnomalousOptics" if tile == "SURREAL" else "LogisticsDispatch")

func approach(station: Node3D) -> void:
	var at := station.global_position + station.global_basis.z*.91
	actor.global_position = Vector3(at.x,.085,at.z)
	actor.velocity = Vector3.ZERO
	await frames(5)
	actor._update_nearest_interactable()
	check(actor._nearest_interactable == station and station.get_prompt().contains("选做"), "E chooses an optional terminal on the usable side")

func opened(item: Node) -> bool:
	await key(KEY_E)
	await frames(24)
	var ok: bool = paused and is_instance_valid(item.console) and get_first_node_in_group("night_shift_console") == item.console
	check(ok, "E opens, pauses and owns the world input")
	return ok

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--check-layouts":
			layouts()
		if arg.begins_with("--proof=/tmp/"):
			_save_root = arg.trim_prefix("--proof=")
			DirAccess.make_dir_recursive_absolute(_save_root)
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	game = current_scene
	state = root.get_node("GameState")
	actor = game.get_node("Player")
	game._on_start_new_game(20261210, 0)
	for theme in ["ARCHIVE","MAINTENANCE","SURREAL"]:
		if theme == "ARCHIVE":
			game._on_start_new_game(77602,3)
		elif theme == "SURREAL":
			game._on_start_new_game(77613,3)
		else:
			game._on_start_new_game(77605,3)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await frames(10)
		var floor_node: Node3D = game._current_scene
		var bp: FloorBlueprint = floor_node.blueprint
		var item = desk(floor_node)
		check(is_instance_valid(item) and item.stations.size() >= 1, "%s found in the real floor build" % theme)
		if not is_instance_valid(item):
			continue
		var walls: ShaderMaterial = floor_node.get_node("FloorNavigation/MM_Walls").material_override
		var ceiling: ShaderMaterial = floor_node.get_node("MM_Ceiling").material_override
		var expected := load("res://shaders/surreal_decay.gdshader") if theme == "SURREAL" else SURFACE
		check(walls.shader == expected and ceiling.shader == expected, "Original wall and ceiling art")
		check(item.find_children("*","CollisionObject3D",true,false).is_empty(), "No puzzle object blocks required routes")
		var goal := bp.cell_to_world(bp.exit_cell, .08)
		var path := NavigationServer3D.map_get_path(floor_node.nav_region.get_navigation_map(), floor_node.spawn_position,goal,true)
		check(path.size() > 1 and path[-1].distance_to(goal)<1.65, "Original floor path stays accessible")
		await approach(item.stations[0])
		var facing: Vector3 = item.stations[0].global_basis.z
		actor.camera_rig.yaw = atan2(facing.x, facing.z)
		actor.camera_rig.pitch = -0.16
		actor.camera_rig.set_mode(0,true)
		if theme == "SURREAL" and not state.flashlight_on:
			await key(KEY_F)
		await frames(12)
		await screenshot(theme + "_desk")
		if theme == "ARCHIVE":
			await key(KEY_E)
			await key(KEY_TAB)
			check(paused and game._inv_open, "Inventory can interrupt the initial touch")
			await key(KEY_ESCAPE)
			await frames(24)
			check(not paused and not is_instance_valid(item.console), "No delayed console after pause")
		if not await opened(item):
			paused = false
			continue
		var model: Board = item.puzzle
		var c = item.console
		check(model.theme == theme and not model.serial.contains("F"), "Seed loads correct theme without disclosing a disguised floor number")
		var old_gear := str(actor.get_equipped_item_id())
		var old_camera := int(state.active_camera_mode)
		for k in [KEY_TAB, KEY_I, KEY_F3, KEY_V, KEY_2]:
			await key(k)
		check(paused and not game._inv_open and actor.get_equipped_item_id() == old_gear and state.active_camera_mode == old_camera, "Escape-free game commands do not pass into Main")
		await screenshot(theme)
		await key(KEY_ENTER)
		check(model.attempts == 1 and not item.complete and model.feedback.length() > 0, "Initial submission rejected with feedback")
		await key(KEY_H)
		await key(KEY_H)
		check(model.hints == 2 and model.hint().length() > 0 and not item.complete, "Two non-solving hint levels")
		await screenshot(theme + "_hint")
		var cell := 0
		if theme == "MAINTENANCE" and int(model.values[0]) == 15:
			cell = 1
		await mouse(c._origin()+c._cell(cell).get_center())
		if theme == "ARCHIVE":
			await mouse(c._origin()+c._cell(1).get_center())
		check(model.values != model.initial and model.edits == 1, "Click manipulates, not world attack")
		check(c._sweep > 0.0, "Visible mechanical sweep starts before input returns")
		await screenshot(theme + "_motion")
		await frames(15)
		check(c._sweep == 0.0 and not c.is_processing(), "Gesture settles and stops while the player deliberates")
		await key(KEY_Z)
		check(model.values == model.initial, "Undo on terminal")
		await select(c,cell)
		if theme == "ARCHIVE":
			await select(c,1)
		var interim: Array = model.values.duplicate()
		await key(KEY_ESCAPE)
		check(not paused and not game._is_paused and not is_instance_valid(item.console), "Esc closes only the terminal")
		await approach(item.stations[-1])
		if not await opened(item):
			paused = false
			continue
		c = item.console
		check(model.values == interim, "Any terminal resumes the same shift")
		await key(KEY_R)
		check(model.values == model.initial and model.selected == -1, "R restores the initial arrangement")
		await key(KEY_H)
		match theme:
			"ARCHIVE":
				var result := _arrange(model, [])
				check(not result.is_empty(), "File order follows the written evidence")
				for n in 5:
					if model.values[n] != result[n]:
						var j := model.values.find(result[n])
						await select(c,n)
						await select(c,j)
			"MAINTENANCE":
				var route := _connect(model.values, [])
				check(route.size() == Board.CELL_COUNT, "There is a sealed air route")
				for n in route.size():
					for k in 3:
						if model.values[n] == route[n]:
							break
						await select(c,n)
			"SURREAL":
				var deltas := _align(model)
				for n in deltas.size():
					for k in absi(deltas[n]):
						await select(c,n,deltas[n] < 0)
		state.composure = 52.0
		var before: int = state.resolved_vignettes.size()
		var keys: Array = state.floor_keys.duplicate()
		await key(KEY_ENTER)
		check(item.complete and is_equal_approx(state.composure,67.0) and state.resolved_vignettes.size() == before+1, "One reward only after a valid submission")
		check(not item.stations[0].enabled and state.floor_keys == keys and not floor_node.stairwell.door_open, "Never bypasses the required lock")
		await screenshot(theme + "_complete")
		await key(KEY_E)
		check(not paused and not is_instance_valid(item.console), "E returns to play")
		item.stations[0].interact(actor)
		check(state.resolved_vignettes.size() == before + 1 and state.composure == 67.0, "Rejected duplicate grant")
		var snapshot: Dictionary = JSON.parse_string(JSON.stringify(state.to_save_dict()))
		var legacy := snapshot.duplicate(true)
		legacy.erase("resolved_vignettes")
		state.from_save_dict(legacy)
		check(state.resolved_vignettes.is_empty(), "Old saves load without stamps or stale grants")
		state.from_save_dict(snapshot)
		game._load_floor(3,theme,true)
		await frames(6)
		var restored := desk(game._current_scene)
		check(restored.complete and not restored.stations[0].enabled, "Serialized progress survives a new scene")
		print("NIGHT SHIFT ", theme, " / ", model.edits, " edits")
	game._on_start_new_game(77613,3)
	await frames(8)
	var fresh := desk(game._current_scene)
	check(state.resolved_vignettes.is_empty() and not fresh.complete, "Same-seed new game has a fresh packet")
	await approach(fresh.stations[0])
	if await opened(fresh):
		game._return_to_title()
		await frames(6)
		check(paused and not game._is_playing and get_first_node_in_group("night_shift_console") == null, "Forced return to title keeps correct pause state")
	game.queue_free()
	await process_frame
	var audio := root.get_node("AudioManager")
	for a in audio.find_children("*","",true,false):
		if a is AudioStreamPlayer or a is AudioStreamPlayer3D:
			a.stop()
			a.stream = null
	audio.get("_sfx_cache").clear()
	paused = false
	# The mixer runs on real time even with --fixed-fps.
	for i in 16:
		OS.delay_msec(12)
		await process_frame
	print("DREAM FLOOR SETPIECES %d/%d (archive, maintenance, optics)" % [checks-failures,checks])
	quit(1 if failures else 0)

func _arrange(board: Board, order: Array) -> Array:
	if order.size() == 5:
		return order if board.broken_rules(order).is_empty() else []
	for i in 5:
		if not order.has(i):
			var next := _arrange(board,order+[i])
			if not next.is_empty():
				return next
	return []

func _connect(tiles: Array, prefix: Array) -> Array:
	var cell := prefix.size()
	if cell == Board.CELL_COUNT:
		return prefix if Board.air_map(prefix).size() == Board.CELL_COUNT and Board.broken_ports(prefix).is_empty() else []
	for turns in 4:
		var tile := Board.spin(tiles[cell],turns)
		var valid := true
		for edge in 4:
			var other := Board.neighbor(cell,edge)
			if other < cell:
				var needed := Board.external(cell,edge) if other < 0 else bool(int(prefix[other]) & Board.PORTS[(edge+2)%4])
				if bool(tile & Board.PORTS[edge]) != needed:
					valid = false
		if valid:
			var next := _connect(tiles,prefix+[tile])
			if not next.is_empty():
				return next
	return []

func _align(board: Board) -> Array:
	for x in range(-2,3):
		for y in range(-2,3):
			for z in range(-2,3):
				var panes := board.values.duplicate()
				for k in 3:
					Board.rotate_mirrors(panes,k,[x,y,z][k],board.coupling)
				if panes == board.marks:
					return [x,y,z]
	return []

func screenshot(tag: String) -> void:
	if _save_root.is_empty() or DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_save_root.path_join(tag + ".png"))

# Optional CPU sweep: use precisely the door apertures and wall exclusion
# lists that are calculated before dressing a newly reached procedural floor.
func layouts() -> void:
	var project = load("res://src/rendering/DreamThemeArt.gd")
	var floor_builder = load("res://src/pcg/FloorBuilder.gd")
	var sample_count := 0
	var wall_count := 0
	for theme in ["ARCHIVE", "MAINTENANCE", "SURREAL"]:
		for i in 64:
			var bp := FloorGenerator.generate_floor(97811 + i, [3,4,6,7,8,9,11,13][i%8],"1.0.0",theme)
			var world = floor_builder.new()
			world.blueprint = bp
			world._plan_stairs(true)
			var reserved: Array[Vector2i] = []
			for plan in [world._exit_stair_plan, world._arrival_stair_plan]:
				if not plan.is_empty() and plan["exterior"]:
					reserved.append(plan["wall"])
			world.free()
			var rooms: Array[Dictionary] = []
			for room in bp.rooms:
				if room["is_exit"] or room["room_type"] == "restroom":
					continue
				var entry := {"id":room["id"], "walls":project._wall_positions(bp,room["rect"],reserved)}
				if room.is_spawn:
					rooms.push_front(entry)
				else:
					rooms.append(entry)
			var mounts: Array = project.SETPIECE._find_places(bp,rooms)
			check(not mounts.is_empty(), "Useable terminal present for %d %s" % [bp.global_seed, theme])
			check(bp.verification.bfs_ok and bp.verification.exit_reachable and bp.verification.key_order_valid, "Routes and keys remain valid")
			sample_count += 1
			wall_count += mounts.size()
	print("NIGHT SHIFT PLACEMENT ",sample_count," floors / ",wall_count," clear mounts after stair-wall exclusion")
