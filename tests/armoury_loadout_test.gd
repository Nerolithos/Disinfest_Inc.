extends SceneTree

class Dummy extends Node3D:
	var hp_loss := 0.0
	func take_damage(amount: float, _push: Vector3, _ranged: bool) -> void:
		hp_loss += amount

class RayTarget extends StaticBody3D:
	var hp_loss := 0.0
	func take_damage(amount: float, _push: Vector3, _ranged: bool) -> void:
		hp_loss += amount

var ok_count := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, caption: String) -> void:
	if ok:
		ok_count += 1
	else:
		failures += 1
		printerr("[FAIL] ", caption)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func key(code: int) -> void:
	for down in [true,false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await ticks(2)

func click() -> void:
	for down in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		Input.parse_input_event(ev)
		await ticks(2)

func dummy(main: Node3D, p: Vector3) -> Dummy:
	var target := Dummy.new()
	main.add_child(target)
	target.global_position = p
	target.add_to_group("enemies")
	return target

func run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main._on_start_new_game(771199,5)
	var floor: Node = main._current_scene
	var player: Node = main._player
	var state := root.get_node("GameState")
	var rig: Node = main._camera_rig
	await ticks(8)
	var legacy: Dictionary = state.to_save_dict().duplicate(true)
	legacy.erase("equipped_item")
	legacy.erase("shotgun_in_mag")
	legacy.erase("shotgun_reserve")
	check(state.from_save_dict(legacy) and state.get_sidearm_id() == "pistol" and state.get_heavy_weapon_id().is_empty(), "legacy save")
	var rack_pos: Vector3 = player.global_position - Vector3.UP * player.global_position.y - Vector3.FORWARD * 1.05
	for kit in [["revolver","ranged"],["katana","melee"],["shotgun","ranged"],["scoped_rifle","ranged"]]:
		floor._spawn_pickup({"item_id":kit[0],"name":kit[0],"count":1,"category":kit[1],"desc":"test","pos":rack_pos,"room_id":0})
		await ticks(4)
		var node: Node3D
		for pickup in get_nodes_in_group("interactables"):
			if pickup.data.get("item_id") == kit[0] and pickup.can_interact() and pickup.global_position.distance_to(rack_pos) < 0.65:
				node = pickup
				break
		check(is_instance_valid(node), "spawn " + kit[0])
		if not is_instance_valid(node):
			continue
		player.global_position = Vector3(node.global_position.x,0,node.global_position.z)
		player.velocity = Vector3.ZERO
		await ticks(8)
		await key(KEY_E)
		await ticks(30)
		check(state.get_item_count(kit[0])==1 and not node.can_interact(), "real E takes " + kit[0])
		player.global_position = rack_pos + Vector3.RIGHT * 2.8
		rack_pos += Vector3.RIGHT * 2.0
		await ticks(3)

	for id in ["crowbar","pistol","shotgun"]:
		var dropped := false
		for pickup in get_nodes_in_group("interactables"):
			if pickup.data.get("item_id") == id and pickup.data.has("loaded") and pickup.can_interact():
				dropped = true
		check(dropped and state.get_item_count(id) == 0, "drop " + id + " without duplication")
	# Switch directly only to isolate this test from the placement of the real rack;
	# E above verifies the transaction and re-pickable drop.
	state.add_item("shotgun", "Test Scatter", 1, "ranged", "", 1)
	state.add_item("ammo_shotgun", "Test Reserve", 6)
	await key(KEY_6)
	await ticks(60)
	check(player.get_equipped_item_id() == "shotgun", "slot 6 selects new heavy")
	check(state.get_item_count("scoped_rifle") == 0 and state.shotgun_in_mag == 1 and state.shotgun_reserve == 6, "exclusive heavy slot and separate shell pool")
	var recorded: Dictionary = state.to_save_dict().duplicate(true)
	state.reset_new_run(771199)
	state.from_save_dict(recorded)
	check(state.get_sidearm_id()=="revolver" and state.hotbar_ids[0]=="katana" and player.get_equipped_item_id()=="shotgun" and state.shotgun_in_mag==1, "slot and reserve across save")
	rig.set_mode(1,true)
	rig.yaw = 0.0
	rig.pitch = 0.0
	player.global_position = Vector3(0,30,0)
	player.velocity = Vector3.ZERO
	var near := dummy(main,Vector3(0,30,-2.0))
	var far := dummy(main,Vector3(0,30,-8.0))
	var side := dummy(main,Vector3(-2.0,30,-1.0))
	await click()
	check(state.shotgun_in_mag == 0 and state.shotgun_reserve == 6, "left click spends a single shell")
	check(near.hp_loss > 105 and far.hp_loss == 0 and side.hp_loss == 0, "new close-range output; outside the game cone unaffected")
	# Rapid sidearm uses the new hand-held prop and old secondary input.
	await ticks(50)
	await key(KEY_2)
	await ticks(45)
	var rounds: int = state.ammo_in_mag
	await click()
	check(state.ammo_in_mag == rounds - 1 and player.attack_cooldown < 0.24,
		"revolver consumes one handgun round and has its faster gameplay rhythm")
	await ticks(30)
	await key(KEY_1)
	player.global_position = Vector3(0,30,0)
	player.velocity = Vector3.ZERO
	near.global_position = Vector3(0,30,-1.5)
	near.hp_loss = 0.0
	await click()
	await ticks(9)
	check(near.hp_loss >= 47.0, "katana actually deals more than the crowbar")
	# Existing rifle integration verifies real hold/release and magazine behavior.
	# An isolated collision body here checks the admitted shot's damage value.
	var target := RayTarget.new()
	target.collision_layer = 4
	var solid := CollisionShape3D.new()
	solid.shape = BoxShape3D.new()
	target.add_child(solid)
	main.add_child(target)
	target.global_position = Vector3(12,29,-8)
	state.add_item("scoped_rifle", "Test scope", 1, "ranged", "", 2)
	await ticks(2)
	player.call("_fire_scoped_rifle", Vector3(12,29,0), Vector3.FORWARD)
	check(is_equal_approx(target.hp_loss, 112.0) and int(state.rifle_in_mag) == 1, "sniper delivers the new game damage and spends one round")
	main.queue_free()
	await process_frame
	for audio in root.get_node("AudioManager").get_children():
		if audio.has_method("stop"):
			audio.stop()
		if audio is AudioStreamPlayer3D:
			audio.queue_free()
	await create_timer(0.25, true).timeout
	print("ARMOURY_LOADOUT %d/%d" % [ok_count, ok_count+failures])
	quit(1 if failures else 0)
