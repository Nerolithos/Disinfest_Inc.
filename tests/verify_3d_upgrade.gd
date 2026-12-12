extends SceneTree
## Runs against the real main scene. Use an isolated game copy (different application name)
## The dedicated physical_stairway_test exercises continuous movement and autosave.

const PROPS = preload("res://src/rendering/OfficePropLibrary.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _interactable(parent: Node, kind: String, prompt_contains: String = "") -> Node:
	for candidate in get_nodes_in_group("interactables"):
		if parent.is_ancestor_of(candidate) and candidate.has_method("interact"):
			if candidate.kind == kind and (prompt_contains.is_empty() or candidate.prompt_text.contains(prompt_contains)):
				return candidate
	return null

func _run() -> void:
	if not str(ProjectSettings.get_setting("application/config/name")).begins_with("DISINFEST QA "):
		push_error("Use tests/run_upgrade_qa.sh to isolate your normal save slot.")
		quit(2)
		return
	for id in ["chair", "lounge_chair", "conference_table", "filing_cabinet", "monitor", "coffee_table"]:
		var prop := PROPS.instantiate(id, Vector2(0.75, 0.6), 1.0)
		_expect(prop != null, "Importable open prop: " + id)
		if prop != null:
			prop.free()

	var game := (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	current_scene = game
	var state := root.get_node("GameState")
	game._on_start_new_game(20261210, 0)
	await process_frame
	var lobby = game._current_scene
	var player = game._player
	if lobby == null or not is_instance_valid(player):
		_expect(false, "Lobby and player built from main entry scene")
		quit(1)
		return
	_expect(lobby.has_node("ReceptionKey") and lobby.has_node("StairwellSignSpill"), "Lobby warm reception key and distinct route light")
	_expect(lobby.has_node("OpenAsset_monitor") and lobby.has_node("OpenAsset_coffee_table"), "Open models are placed in lobby, not just present in the project")
	var stair := _interactable(lobby, "stair_fire_door")
	var reception := _interactable(lobby, "receptionist")
	if not is_instance_valid(stair) or not is_instance_valid(reception):
		_expect(false, "Lobby stair and receptionist exist")
		quit(1)
		return
	player.global_position = lobby.stairwell.to_global(Vector3(0.0, 0.08, -0.66))
	stair.interact(player)
	_expect(state.get("current_floor") == 0 and not lobby.stairwell.door_open, "Lobby stair requires badge")
	var stair_side: Vector3 = player.global_position
	player.global_position = reception.global_position + Vector3(0.0, -reception.global_position.y + 0.04, 0.55)
	player.velocity = Vector3.ZERO
	await physics_frame
	reception.interact(player)
	# The credential is added at the actual handoff frame, not on the first E.
	for _frame in 240:
		if bool(state.get("has_employee_badge")):
			break
		await physics_frame
	_expect(bool(state.get("has_employee_badge")), "Reception hands out badge")
	await process_frame
	_expect(not is_instance_valid(lobby._turnstile_blocker), "Badge releases actual collision barrier")
	player.global_position = stair_side
	player.velocity = Vector3.ZERO
	stair.interact(player)
	_expect(lobby.stairwell.door_open and state.get("current_floor") == 0, "Lobby fire door opens but does not teleport")
	game._load_floor(1, "OFFICE")
	var floor = game._current_scene
	for _i in 4:
		await physics_frame
		await process_frame
	_expect(floor.nav_region.navigation_mesh.get_polygon_count() > 0, "Furniture-aware navigation mesh is baked")
	var path := NavigationServer3D.map_get_path(floor.nav_region.get_navigation_map(), floor.spawn_position,
		floor.blueprint.cell_to_world(floor.blueprint.exit_cell, 0.05), true)
	_expect(path.size() > 1 and path[path.size() - 1].distance_to(floor.blueprint.cell_to_world(floor.blueprint.exit_cell, 0.05)) < 2.0,
		"Enemy navigation remains connected between spawn and stairs")
	_expect(floor.nav_region.has_node("FurnitureCollision"), "Permanent furniture hulls participate in navigation")
	_expect(not floor.floor_lights.is_empty() and floor.floor_lights[0] is SpotLight3D, "Playable office uses bounded fixture lights")
	var hidden_id := -1
	for item in floor.blueprint.rooms:
		if not floor.visited_rooms.has(item["id"]):
			hidden_id = item["id"]
			break
	if hidden_id >= 0:
		floor.update_fog_of_war(floor.spawn_position, true)
		_expect(not floor.visited_rooms.has(hidden_id) and floor.fog_shrouds[hidden_id].visible, "Unvisited rooms stay hidden in tactical view")
		var cell: Vector2i = floor.blueprint.rooms[hidden_id]["center"]
		floor.update_fog_of_war(floor.blueprint.cell_to_world(cell), true)
		_expect(floor.visited_rooms.has(hidden_id) and not floor.fog_shrouds[hidden_id].visible, "Entering the room reveals it")
		floor.update_fog_of_war(floor.spawn_position, false)
		_expect(not floor.fog_shrouds[hidden_id].visible, "Tactical shrouds do not obstruct third person")
	else:
		_expect(false, "Office includes an unexplored room")

	var exit := _interactable(floor, "stair_fire_door")
	if exit != null:
		var key := str(floor._exit_key_id)
		player.global_position = floor.stairwell.to_global(Vector3(0.0, 0.08, -0.66))
		if not key.is_empty():
			exit.interact(player)
			_expect(state.get("current_floor") == 1 and not floor.stairwell.door_open, "Actual stairs remain locked until the floor keycard")
			var pickup: Node = null
			for p in get_nodes_in_group("interactables"):
				if p.has_method("interact") and floor.is_ancestor_of(p) and str(p.data.get("item_id", "")) == key:
					pickup = p
					break
			_expect(pickup != null, "Keycard exists outside the lock")
			if pickup != null:
				pickup.interact(player)
				_expect(state.has_key(key), "Key pickup adds the corresponding door credential")
				var door := _interactable(floor, "locked_door")
				if door and str(door.data.get("key_id", "")) == key:
					door.interact(player)
					_expect(not door.enabled, "Real door opens only after matching key")
				exit.interact(player)
				_expect(state.get("current_floor") == 1 and floor.stairwell.door_open, "Keycard permits access without changing floors")
		else:
			_expect(false, "Office fixture seed should have a key-gated exit")
	else:
		_expect(false, "Exit stair interactable exists")
	game._load_floor(5, "SAFE_FLOOR")
	var supplies = game._current_scene
	_expect(state.get("current_floor") == 5 and supplies._runtime_enemies.is_empty(), "Supply floor remains safe")
	game._load_floor(10, "BOSS_FLOOR")
	var boss = game._current_scene
	_expect(is_instance_valid(boss.boss_node) and not boss.boss_portal_interact.enabled, "Boss floor spawns boss and gates extraction")
	await process_frame
	paused = false
	game.queue_free()
	var audio_manager := root.get_node("AudioManager")
	for audio in audio_manager.get_children():
		if audio.has_method("stop"):
			audio.stop()
	await process_frame
	audio_manager.queue_free()
	await create_timer(0.3, true).timeout
	print("DISINFEST 3D CONTENT: %d/%d checks passed." % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

