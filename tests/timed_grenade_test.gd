extends SceneTree
## Normal game start, generated floor loot, real mouse/key input and a live fuse.
class Target extends Node3D:
	var hits := 0
	func defeat() -> void:
		hits += 1

var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	if ok:
		passed += 1
		print("[PASS] ", description)
	else:
		failed += 1
		printerr("[FAIL] ", description)

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func press(code: int) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await frames(2)

func click() -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		Input.parse_input_event(event)
		await frames(2)

func target(parent: Node, p: Vector3) -> Target:
	var dummy := Target.new()
	parent.add_child(dummy)
	dummy.global_position = p
	dummy.add_to_group("enemies")
	return dummy

func run() -> void:
	var seed: int = -1
	var by_floor := {}
	var valid_sites := true
	for sample in range(40, 60):
		for number in range(1, 12):
			var plan := FloorGenerator.generate_floor(sample, number)
			for entry in plan.items:
				if entry.item_id == "grenade":
					if number == 5 and seed < 0:
						seed = sample
					by_floor[number] = int(by_floor.get(number, 0)) + 1
					valid_sites = valid_sites and int(entry.count) == 1 and entry.has("cache_approach")
	check(by_floor.size() == 11 and valid_sites, "Independent reachable loot on each floor class, including 5F and 10F")
	if seed < 0:
		quit(1)
		return
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var game := current_scene
	game.call("_on_start_new_game", seed, 5)
	var state := root.get_node("GameState")
	var player: Node = game.get_node("Player")
	var rig := game.get_node("CameraRig") as CameraRig
	var grenade: Node = player.get_node("TimedGrenade")
	var pickup: Node3D
	for node in get_nodes_in_group("interactables"):
		if node.data.get("item_id", "") == "grenade":
			pickup = node
			break
	check(pickup != null and state.get_item_count("grenade") == 0, "Native pickup exists; no free initial item")
	if pickup == null:
		quit(1)
		return
	player.global_position = Vector3(pickup.global_position.x, 0.0, pickup.global_position.z)
	await frames(12)
	await press(KEY_E)
	check(state.get_item_count("grenade") == 1, "E collects the generated pickup")
	await press(KEY_8)
	check(player.get_equipped_item_id() == "grenade", "8 equips grenade")
	state.add_item("scoped_rifle", "Scope", 1, "ranged")
	check(player.get_equipped_item_id() == "grenade", "New heavy slot preserves currently selected grenade")
	state.from_save_dict(state.to_save_dict().duplicate(true))
	check(player.get_equipped_item_id() == "grenade", "Selected item survives save/load")
	rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	rig.yaw = 0.0
	rig.pitch = -0.1
	await frames(22) # wait out the normal pickup animation
	await click()
	check(state.get_item_count("grenade") == 0 and is_instance_valid(grenade._model), "Left mouse throws one and starts fuse")
	if not is_instance_valid(grenade._model):
		quit(1)
		return
	await press(KEY_B)
	check(is_instance_valid(grenade._model), "B cannot detonate grenade")
	state.add_item("grenade", "手榴弹", 1, "utility")
	await click()
	check(state.get_item_count("grenade") == 1 and is_instance_valid(grenade._model),
		"Repeated click does not spend another item while one is live")
	await press(KEY_1)
	await frames(78)
	check(grenade._armed and grenade._fuse_left > 0.0, "Grenade lands and stays live after switching items")
	if not is_instance_valid(grenade._model):
		quit(1)
		return
	var at: Vector3 = grenade._model.global_position
	check(grenade._warning_hz(.25) > grenade._warning_hz(1.85) and grenade._warning_hz(0.0) < 3.0
		and is_instance_valid(grenade._indicator), "Localized red lens uses an accelerating warning pulse")
	grenade._model.global_position = at + Vector3.UP * 35.0
	at = grenade._model.global_position
	var close := target(game, at + Vector3(1, 0, 0))
	var distant := target(game, at + Vector3(7, 0, 0))
	await frames(130)
	check(close.hits == 1 and distant.hits == 0 and not is_instance_valid(grenade._model), "Fuse ends once, kills in range and leaves distant enemy alone")
	check(is_instance_valid(grenade._afterimage) and grenade._afterimage.name == "ArcadeOrangeBloom", "Uses existing orange-burst and smoke VFX")
	check(not player.is_dead, "Player outside range survives")
	await press(KEY_8)
	await click()
	check(is_instance_valid(grenade._model), "Another grenade can be thrown after the first burst")
	game.call("_load_floor", 6)
	await frames(5)
	check(not is_instance_valid(grenade._model) and not is_instance_valid(grenade._afterimage)
		and state.get_item_count("grenade") == 0, "Changing floor clears the deployed item without duplicating it")
	game.queue_free()
	await process_frame
	for node in root.get_node("AudioManager").get_children():
		if node.has_method("stop"):
			node.stop()
	await create_timer(.25, true).timeout
	print("TIMED GRENADE %d/%d" % [passed, passed + failed])
	quit(1 if failed else 0)
