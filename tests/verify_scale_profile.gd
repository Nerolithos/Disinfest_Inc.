extends SceneTree
## The room scale is a real runtime metric, not a camera-zoom adjustment.
var checks := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _test(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _run() -> void:
	var main := (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	var state := root.get_node("GameState")
	main._on_start_new_game(20261210, 0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var gen = load("res://src/pcg/FloorGenerator.gd")
	var themes := ["OFFICE", "ARCHIVE", "DATACENTER", "COMMERCIAL", "POOL", "GREENHOUSE", "MAINTENANCE", "SURREAL", "SAFE_FLOOR", "BOSS_FLOOR"]
	var heights := {}
	var presets := {}
	var compact_count := 0
	for theme in themes:
		var num := 10 if theme == "BOSS_FLOOR" else (5 if theme == "SAFE_FLOOR" else 3)
		for k in range(6):
			var bp = gen.generate_floor(726191+k*139, num, "1.0.0", theme)
			_test(bp.verification["bfs_ok"] and bp.verification["key_order_valid"] and bp.verification["spawn_safe"], "Scaled blueprint stays playable for " + theme)
			_test(bp.cell_size > 2.04 and bp.cell_size <= 2.51 and bp.ceiling_height >= 2.78, "Conservative clearance at running scale " + theme)
			if k == 0:
				heights[theme] = bp.ceiling_height
				presets[theme] = bp.cell_size
			if theme not in ["SAFE_FLOOR", "BOSS_FLOOR"]:
				for r in bp.rooms:
					if r["is_spawn"] or r["is_exit"]:
						continue
					var caps: Vector2i = gen.ROOM_MAX_CELLS.get(r["room_type"], Vector2i.ZERO)
					if caps != Vector2i.ZERO:
						var rect: Rect2i = r["rect"]
						_test(rect.size.x <= caps.x and rect.size.y <= caps.y, "Compact footprint respects real room role")
						compact_count += 1
	_test(compact_count > 30, "The role-dependent scale limits affect actual generated rooms")
	_test(is_equal_approx(heights["OFFICE"], 2.84) and is_equal_approx(presets["OFFICE"], 2.10), "Office is calibrated to 2.84m ceiling and 2.10m cells")
	_test(heights["GREENHOUSE"] - heights["OFFICE"] > 1.3 and heights["BOSS_FLOOR"] == 6.0, "Purposeful tall volumes aren't flattened")
	# More than blueprint connectivity: bake and query real nav surfaces at the new dimensions.
	for sample in [["OFFICE", 1], ["DATACENTER", 4], ["GREENHOUSE", 6], ["POOL", 8], ["SAFE_FLOOR", 5]]:
		state.global_seed = 20261210
		main._load_floor(int(sample[1]), str(sample[0]))
		for _i in 4:
			await physics_frame
			await process_frame
		var floor = main._current_scene
		var bp = floor.blueprint
		var goal: Vector3 = bp.cell_to_world(bp.exit_cell, 0.04)
		var region: NavigationRegion3D = floor.nav_region
		var path := NavigationServer3D.map_get_path(region.get_navigation_map(), floor.spawn_position, goal, true)
		var distance := path[-1].distance_to(goal) if not path.is_empty() else INF
		_test(path.size() > 1 and distance < 1.50, "Actual navigable route from spawn to exit: %s (path size %d / end gap %.2fm / iteration %d)" % [sample[0], path.size(), distance, NavigationServer3D.map_get_iteration_id(region.get_navigation_map())])
	paused = false
	main.queue_free()
	var manager := root.get_node("AudioManager")
	for sound in manager.get_children():
		if sound.has_method("stop"):
			sound.stop()
	await process_frame
	manager.queue_free()
	await create_timer(0.3, true).timeout
	print("HUMAN SCALE %d/%d | 60 generated layouts, %d compact room cases, 5 actual nav routes" % [checks-failed, checks, compact_count])
	quit(0 if failed == 0 else 1)

