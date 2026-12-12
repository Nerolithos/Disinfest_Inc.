extends SceneTree
## Runs through the normal title start path, floor pickup, and real InputMap actions.

class Target extends Node3D:
	var hits := 0
	func defeat() -> void:
		hits += 1

var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
		print("[PASS] ", message)
	else:
		failed += 1
		printerr("[FAIL] ", message)

func ticks(frames: int) -> void:
	for i in frames:
		await physics_frame

func press(code: int) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await ticks(3)

func click() -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		Input.parse_input_event(event)
		await ticks(2)

func target(parent: Node3D, p: Vector3) -> Target:
	var d := Target.new()
	parent.add_child(d)
	d.global_position = p
	d.add_to_group("enemies")
	return d

func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var scene := current_scene
	scene.call("_on_start_new_game", 771199, 5)
	var state := root.get_node("GameState")
	var player: Node = scene.get_node("Player")
	var rig := scene.get_node("CameraRig") as CameraRig
	var charge: Node = player.get_node("FieldCharge")
	var pickup: Node3D
	for node in get_nodes_in_group("interactables"):
		if node.data.get("item_id", "") == "c4":
			pickup = node
			break
	check(pickup != null and state.get_item_count("c4") == 0, "05F has pickup, no free start equipment")
	if pickup == null:
		quit(1)
		return
	player.global_position = Vector3(pickup.global_position.x, 0.0, pickup.global_position.z)
	player.velocity = Vector3.ZERO
	await ticks(12)
	await press(KEY_E)
	check(state.get_item_count("c4") == 2, "E collects both charges from same floor pickup")
	await press(KEY_6)
	check(player.get_equipped_item_id() == "crowbar", "C4 never steals optional scoped-rifle key 6")
	await press(KEY_7)
	check(player.get_equipped_item_id() == "c4", "7 equips without consuming inventory")
	var stored: Dictionary = state.to_save_dict().duplicate(true)
	state.from_save_dict(stored)
	check(player.get_equipped_item_id() == "c4", "selected item survives save round-trip")
	rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	rig.yaw = 0.0
	rig.pitch = -0.1
	await ticks(6)
	await click()
	check(state.get_item_count("c4") == 1 and is_instance_valid(charge._model), "left click launches exactly one charge")
	await press(KEY_B)
	check(is_instance_valid(charge._model) and not charge._armed, "early B does not trigger in-flight charge")
	await click()
	check(state.get_item_count("c4") == 1, "one deployed charge, repeated click spends nothing")
	await ticks(100)
	check(charge._armed and is_instance_valid(charge._model), "thrown charge lands and arms")
	if not charge._armed:
		quit(1)
		return
	var impact: Vector3 = charge._model.global_position
	var q := PhysicsRayQueryParameters3D.create(impact + Vector3.UP * 0.005, impact - Vector3.UP * 0.16, 1)
	var support: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	check(not support.is_empty() and absf(impact.y - float(support.get("position", Vector3.ZERO).y) - 0.065) < 0.012, "model sits on actual physics geometry")

	# Isolated arena replaces surrounding test geometry, but leaves the same real
	# input routing and projectile node in the running game scene.
	charge._model.global_position = Vector3(0, 30, 0)
	impact = charge._model.global_position
	var dummy_clear := target(scene, impact + Vector3(1, 0, 0))
	var dummy_wall := target(scene, impact + Vector3(-1.4, 0, 0))
	var dummy_far := target(scene, impact + Vector3(0, 0, 5))
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.15, 3, 3)
	shape.shape = box
	wall.add_child(shape)
	scene.add_child(wall)
	wall.global_position = impact + Vector3(-0.65, 0, 0)
	await press(KEY_1)
	check(player.get_equipped_item_id() == "crowbar", "can switch back to crowbar while C4 is deployed")
	await press(KEY_B)
	check(dummy_clear.hits == 1 and dummy_wall.hits == 0 and dummy_far.hits == 0, "one area hit; walls and distance block damage")
	await press(KEY_B)
	check(dummy_clear.hits == 1 and not is_instance_valid(charge._model), "B cannot repeat a consumed effect")
	state.add_item("scoped_rifle", "Scope", 1, "ranged")
	await press(KEY_7)
	check(player.get_equipped_item_id() == "c4", "7 stays mapped with both optional items")
	await press(KEY_6)
	check(player.get_equipped_item_id() == "scoped_rifle", "6 still equips rifle alongside C4")
	await press(KEY_7)
	await click()
	check(state.get_item_count("c4") == 0 and is_instance_valid(charge._model), "inventory reaches zero while the final charge stays active")
	charge.recover()
	check(state.get_item_count("c4") == 1 and not is_instance_valid(charge._model), "recovery on staircase has no item duplication")
	charge.recover()
	check(state.get_item_count("c4") == 1, "duplicate recovery is inert")
	scene.queue_free()
	await process_frame
	for audio in root.get_node("AudioManager").get_children():
		if audio.has_method("stop"):
			audio.stop()
		if audio is AudioStreamPlayer3D:
			audio.queue_free()
	await create_timer(0.24, true).timeout
	print("FIELD_CHARGE %d/%d" % [passed, passed + failed])
	quit(1 if failed else 0)
