extends SceneTree

class ActorFixture extends StaticBody3D:
	var hits := 0
	var damage := 0.0
	func take_damage(amount: float, _push: Vector3, _ranged: bool) -> void:
		hits += 1
		damage += amount

var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)

func ticks(count: int) -> void:
	for _i in count:
		await physics_frame
		await process_frame

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = root.get_visible_rect().size * Vector2(0.34, 0.47)
	event.global_position = event.position
	event.pressed = true
	root.push_unhandled_input(event, true)
	await ticks(1)
	event = event.duplicate() as InputEventMouseButton
	event.pressed = false
	root.push_unhandled_input(event, true)

func box(parent: Node3D, body: StaticBody3D, at: Vector3, size: Vector3, layer: int) -> void:
	var c := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	c.shape = shape
	body.add_child(c)
	body.collision_layer = layer
	parent.add_child(body)
	body.global_position = at

func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene as Node3D
	main.call("_on_start_new_game", 4029, 0)
	var player := main.get_node("Player") as CharacterBody3D
	var motion := player.get_node("AvatarMotion")
	var rig := main.get_node("CameraRig")
	var state := root.get_node("GameState")
	var wave := player.get_node("AvatarGreeting")
	var thrown := player.get_node("KatanaAction")
	var visual: Node3D = player.get("_visual_root")
	var hand_prop: Node3D = player.get("_katana_node")
	await ticks(18)
	var p0 := player.global_position
	var stamina := float(state.get("stamina"))
	key(KEY_SPACE, true)
	await ticks(27)
	var face: RefCounted = motion.get("_face")
	check(bool(wave.call("manual_active")) and float(motion.get("_greeting_blend")) > 0.70, "stationary Space raises the actual greeting pose without a monster")
	check(float(face.get("_current").get("MTH_Joy", 0.0)) > 0.10, "brief natural smile is animated")
	check(not bool(player.get("is_dodging")) and player.global_position.distance_to(p0) < 0.05 and is_equal_approx(float(state.get("stamina")), stamina), "no slide or stamina cost")
	if OS.get_cmdline_user_args().has("--stills") and DisplayServer.get_name() != "headless":
		var preview := Camera3D.new()
		preview.fov = 40.0
		main.add_child(preview)
		var facing := -visual.global_basis.z
		preview.global_position = p0 + facing * 2.08 + visual.global_basis.x * 0.82 + Vector3.UP * 1.53
		preview.look_at(p0 + Vector3.UP * 1.06)
		preview.make_current()
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("/tmp/disinfest-space-wave.png") == OK, "native Space gesture snapshot")
		(rig.call("get_camera") as Camera3D).make_current()
		preview.queue_free()
	key(KEY_SPACE, false)
	key(KEY_W, true)
	await ticks(20)
	check(not bool(wave.call("manual_active")) and float(motion.get("_greeting_goal")) < 0.01, "movement interrupts the wave")
	key(KEY_SPACE, true)
	await ticks(8)
	check(bool(player.get("is_dodging")) and motion.get("_state") == "Dash_Slide", "walking Space uses the unchanged slide")
	key(KEY_SPACE, false)
	key(KEY_W, false)
	await ticks(65)

	# Physics fixtures are isolated above the street but retain F5 input wiring.
	var stand := Vector3(0, 26.0, 0)
	box(main, StaticBody3D.new(), stand + Vector3.DOWN * 0.25, Vector3(23,0.5,23), 1)
	player.global_position = stand
	player.velocity = Vector3.ZERO
	rig.call("set_mode", 2, true)
	visual.rotation.y = 0.0
	state.call("_swap_gear", "katana", "Katana", "melee", "", 0)
	key(KEY_1, true)
	await ticks(1)
	key(KEY_1, false)
	await ticks(15)
	check(str(player.call("get_equipped_item_id")) == "katana" and hand_prop.visible, "katana ready with its hand model")
	var target := ActorFixture.new()
	target.add_to_group("enemies")
	box(main, target, stand + Vector3(0, 0, -1.7), Vector3(.65,2.5,.65), 4)
	for name in ["Attack_Katana_Diagonal", "Attack_Katana_Reverse", "Attack_Katana_Overhead"]:
		state.set("stamina", 100.0)
		await click()
		check(motion.get("_state") == name, "left click advances slash: " + name)
		await ticks(43)
	check(target.hits == 3 and is_equal_approx(target.damage, 141.0), "each slash has exactly one game hit")
	await click()
	check(motion.get("_state") == "Attack_Katana_Toss", "fourth click enters throw")
	await ticks(42)
	check(int(thrown.get("state")) == 3 and thrown.get("_host") == target and target.hits == 4, "thrown blade lodges on one monster")
	var prop: Node3D = thrown.get("_prop")
	check(not hand_prop.visible and is_instance_valid(prop), "only the deployed prop is visible")
	if is_instance_valid(prop):
		var previous := prop.global_position
		target.global_position.x += 0.20
		await ticks(3)
		check(absf(prop.global_position.x - previous.x - 0.20) < 0.02, "blade rides with the target")
	var wall := StaticBody3D.new()
	box(main, wall, stand + Vector3(0.0, 0.8, -0.50), Vector3(1.6, 1.6, 0.10), 1)
	await ticks(2)
	await click()
	check(int(thrown.get("state")) == 3, "cannot recover blade through a wall")
	wall.queue_free()
	await ticks(3)
	await click()
	check(motion.get("_state") == "Attack_Katana_Retrieve" and int(thrown.get("state")) == 4, "second click begins retrieval from the target")
	await ticks(18)
	check(int(thrown.get("state")) == 0 and hand_prop.visible and target.hits == 4, "returns the original blade, no duplicate or extra damage")
	target.queue_free()
	await ticks(28)
	# Exercise a miss and teardown using the same real click handler.
	player.set("_katana_move", 3)
	await click()
	await ticks(50)
	var fallen: Node3D = thrown.get("_prop")
	check(int(thrown.get("state")) == 3 and thrown.get("_host") == null and is_instance_valid(fallen) and absf(fallen.global_position.y - stand.y) < 0.12, "a clear miss settles on the floor")
	player.call("_reset_melee_on_floor", 2, "OFFICE")
	await ticks(4)
	check(int(thrown.get("state")) == 0 and hand_prop.visible and not is_instance_valid(fallen), "floor transition safely returns it")

	# Stationary Space works with a two-hand prop too, without an extra
	# inventory change or skipping the prior contact-checked stow animation.
	state.call("_swap_gear", "shotgun", "Gatekeeper", "ranged", "", 1)
	key(KEY_6, true)
	await ticks(2)
	key(KEY_6, false)
	await ticks(57)
	check(bool(player.call("long_prop_visual_ready")), "heavy prop is fully drawn before stationary Space")
	key(KEY_SPACE, true)
	await ticks(69)
	key(KEY_SPACE, false)
	check(bool(wave.call("manual_active")) and float(motion.get("_greeting_blend")) > 0.70
		and not bool(motion.call("long_prop_occupies_hands")), "still wave waits for the heavy prop to clear both hands")
	await ticks(133)
	check(not bool(wave.call("manual_active")) and bool(player.call("long_prop_visual_ready"))
		and str(player.call("get_equipped_item_id")) == "shotgun", "original heavy slot redraws automatically")
	print("KATANA_SPACE: %d/%d" % [passed, passed + failed])
	for voice in root.get_node("AudioManager").get_children():
		if voice.has_method("stop"):
			voice.stop()
	main.queue_free()
	await process_frame
	await create_timer(0.15, true).timeout
	quit(1 if failed else 0)
