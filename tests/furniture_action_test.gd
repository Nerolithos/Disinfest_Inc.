extends SceneTree
## F5 scene with real key dispatch, real world and independent collision fixtures.
const Action := preload("res://src/player/AvatarFurnitureAction.gd")
const Props := preload("res://src/rendering/OfficePropLibrary.gd")
const SipProp := preload("res://src/player/AvatarSipProp.gd")
var main: Node
var player: CharacterBody3D
var camera: Node3D
var motion: Node
var action: RefCounted
var fixture: StaticBody3D
var successes := 0
var failures := 0
var _screens := OS.get_cmdline_user_args().has("--screens")
var _shot: Camera3D


func snap(title: String, forward: Vector3) -> void:
	if not _screens:
		return
	if not is_instance_valid(_shot):
		_shot = Camera3D.new()
		_shot.fov = 43.0
		main.add_child(_shot)
	_shot.current = true
	var dir := forward.normalized()
	var side := dir.cross(Vector3.UP)
	_shot.global_position = player.global_position + side * 2.63 + dir * 1.26 + Vector3.UP * .96
	_shot.look_at(player.global_position + Vector3.UP * .66, Vector3.UP)
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	shot.save_png("/tmp/disinfest_furniture_auth/" + title + ".png")


func _initialize() -> void:
	call_deferred("_run")


func check(yes: bool, label: String) -> void:
	if yes:
		successes += 1
	else:
		failures += 1
		printerr("FAIL: ", label)


func ticks(count: int) -> void:
	for _i in count:
		await physics_frame
		await process_frame


func key(value: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = value
	e.keycode = value
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func hull(at: Vector3, size: Vector3, id: String = "", yaw: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at + Vector3.UP * size.y * 0.5
	body.rotation.y = yaw
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	Action.tag(body, size, id)
	main.add_child(body)
	return body


func _ready_at(pos: Vector3, rotation_y: float) -> void:
	player.global_position = pos + Vector3.UP * 0.09
	player.velocity = Vector3.ZERO
	camera.set("yaw", rotation_y)
	camera.set("iso_yaw", rotation_y)
	(main.get_node("/root/GameState")).set("stamina", 100.0)
	await ticks(18)


func vault_case(id: String, dimensions: Vector3, label: String, sprint: bool = false) -> Dictionary:
	var floor_point := Vector3(0.0, 0.13, 24.0)
	var body := hull(floor_point, dimensions, id)
	if _screens:
		var prop := Props.instantiate(id, Vector2(dimensions.x, dimensions.z), dimensions.y)
		if is_instance_valid(prop):
			prop.position.y = -dimensions.y * .5
			body.add_child(prop)
	var origin := Vector3(0.0, 0.13, floor_point.z + dimensions.z * .5 + (.98 if sprint else 0.79))
	await _ready_at(origin, 0.0)
	if sprint:
		key(KEY_SHIFT, true)
	key(KEY_W, true)
	await ticks(6)
	key(KEY_SPACE, true)
	await ticks(3)
	key(KEY_SPACE, false)
	var data: Dictionary = action.get("data")
	check(data.get("kind","") == label, "Space selects " + label + " over a tagged live collider")
	check(not bool(player.get("is_dodging")), "vault does not enter combat slide")
	key(KEY_W, false)
	if sprint:
		key(KEY_SHIFT, false)
	var peak := player.global_position.y
	var maximum_delta := 0.0
	var min_palm_gap := INF
	var palm_phase := 0.0
	var palm_vector := Vector3.ZERO
	var sk: Skeleton3D = player.get("_skeleton")
	var palm_index := sk.find_bone("J_Bip_R_Hand")
	var active_frames := 0
	for _i in 81:
		var previous := player.global_position
		await ticks(1)
		if action.call("active"):
			active_frames += 1
			var live_pose: Dictionary = motion.get("_furniture_pose")
			if live_pose.has("palm") and float(live_pose.phase) > .07 and float(live_pose.phase) < .48:
				var hand := sk.get_bone_global_pose(palm_index)
				var actual := sk.to_global(hand.origin) + Vector3.DOWN*.025 + Vector3.FORWARD*.040
				var gap := actual.distance_to(live_pose.palm)
				if gap < min_palm_gap:
					min_palm_gap = gap
					palm_phase = live_pose.phase
					palm_vector = actual - Vector3(live_pose.palm)
			if _screens and active_frames == (6 if label == "chair" else 4):
				snap(label + "_vault", Vector3.FORWARD)
			peak = maxf(peak, player.global_position.y)
			maximum_delta = maxf(maximum_delta, previous.distance_to(player.global_position))
	check(peak > floor_point.y + dimensions.y, label + " player's physical lower hull clears actual top")
	check(player.global_position.z < floor_point.z - dimensions.z * .5 - .29,
		label + " reaches proper side instead of teleporting back")
	check(player.is_on_floor() and not action.call("active"), label + " lands on real pavement in final stance")
	check(active_frames > 22 and maximum_delta < 0.18, label + " follows continuous swept frames")
	check(min_palm_gap < 0.095, label + " planted palm follows the chosen support within avatar hand length")
	body.queue_free()
	await ticks(3)
	return {"peak":peak, "frames":active_frames, "max_frame_m":maximum_delta, "palm_error_m":min_palm_gap, "palm_phase":palm_phase, "palm_vector":palm_vector}


func _run() -> void:
	if _screens:
		DirAccess.make_dir_recursive_absolute("/tmp/disinfest_furniture_auth")
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	main = current_scene
	main.call("_on_start_new_game", 90615, 0)
	player = main.get_node("Player")
	camera = player.get("camera_rig")
	motion = player.get("_standard_motion")
	action = player.get("_furniture")
	await ticks(15)
	check(get_nodes_in_group("avatar_seats").size() >= 2, "actual shipped lobby chairs have seat metadata")
	var chair := await vault_case("pool_bench", Vector3(1.02,.56,.61), "chair")
	var desk := await vault_case("conference_table", Vector3(2.06,.80,1.12), "desk", true)

	# A blocker on the far side must be diagnosed before starting any bypass.
	var table := hull(Vector3(0,.13,24), Vector3(2.06,.80,1.12), "conference_table")
	var wall := hull(Vector3(0,.0,23.19), Vector3(2.3,2.1,.19))
	await _ready_at(Vector3(0,.13,25.5), 0.0)
	key(KEY_W,true)
	await ticks(7)
	key(KEY_SPACE,true)
	await ticks(3)
	key(KEY_SPACE,false)
	key(KEY_W,false)
	check(not action.call("active") and not bool(player.get("is_dodging")) and action.get("vault_obstructed"), "wall behind desk refuses vault without falling back to slide")
	await ticks(64)
	check(player.global_position.z > 24.57, "blocked vault does not penetrate desk or wall")
	table.queue_free()
	wall.queue_free()
	await ticks(4)

	var clutter_table := hull(Vector3(0,.13,24), Vector3(2.06,.80,1.12), "conference_table")
	var screen := Node3D.new()
	screen.position = Vector3(0,.93,24)
	main.add_child(screen)
	Action.mark_topper(screen, AABB(Vector3(-.19,0,-.24), Vector3(.38,.55,.49)))
	await _ready_at(Vector3(0,.13,25.5), 0.0)
	key(KEY_W,true)
	await ticks(7)
	key(KEY_SPACE,true)
	await ticks(3)
	key(KEY_SPACE,false)
	key(KEY_W,false)
	check(not action.call("active") and not bool(player.get("is_dodging")), "a monitor on the table blocks the swept path but not ordinary walking")
	clutter_table.queue_free()
	screen.queue_free()
	await ticks(5)

	await _ready_at(Vector3(0,.13,27), 0.0)
	key(KEY_SPACE,true)
	await ticks(3)
	key(KEY_SPACE,false)
	check(player.get("_avatar_greeting").call("manual_active"), "stationary Space still activates manual wave")
	await ticks(78)
	key(KEY_W,true)
	await ticks(9)
	key(KEY_SPACE,true)
	await ticks(3)
	key(KEY_SPACE,false)
	key(KEY_W,false)
	check(bool(player.get("is_dodging")) and not action.call("active"), "empty lane Space still slides")
	await ticks(68)

	# Select an actual baked lobby seat, approach it from its measured front.
	var lobby_chair: StaticBody3D = get_nodes_in_group("avatar_seats")[0]
	var spec: Dictionary = lobby_chair.get_meta(Action.SEAT_HULL)
	var face := lobby_chair.global_basis.z * float(spec.profile.x)
	var place := lobby_chair.global_position + face * (float(spec.size.z) * .5 + .49)
	place.y = lobby_chair.global_position.y - float(spec.size.y) * .5
	await _ready_at(place, atan2(face.x, face.z))
	var ui: Node = main.get("_ui")
	check(ui != null and not is_instance_valid(player.get("_nearest_interactable")), "seat location does not publish a regular E prompt")
	key(KEY_E,true)
	await ticks(3)
	key(KEY_E,false)
	check(action.get("mode") == "seat" and action.get("data").get("seat") == lobby_chair,
		"real E selects visible lobby chair without a prompt")
	var mounted_item := str(player.call("get_equipped_item_id"))
	var sit_plan: Dictionary = action.get("data")
	var seat_level := float(sit_plan.get("seat_height", INF)) + Vector3(sit_plan.get("center",Vector3.ZERO)).y
	var bottle: Node3D = player.get("_furniture_bottle")
	var bottle_frames := 0
	var sip_frames := 0
	var seated_delta := INF
	var sip_cap_distance := INF
	var head_fail := false
	var sk: Skeleton3D = player.get("_skeleton")
	var hips := sk.find_bone("J_Bip_C_Hips")
	var head := sk.find_bone("J_Bip_C_Head")
	for _i in 275:
		await ticks(1)
		if bottle.visible:
			bottle_frames += 1
			if _screens and bottle_frames == 27:
				snap("lobby_sip", face)
		if motion.get("_state") == "Seat_Sip":
			sip_frames += 1
			var hip_h := sk.to_global(sk.get_bone_global_pose(hips).origin).y
			var cushion := lobby_chair.global_position.y - float(spec.size.y) * .5 + float(spec.size.y) * float(spec.profile.y)
			seated_delta = minf(seated_delta, absf(hip_h - cushion))
			if bottle.visible:
				var hp := sk.get_bone_global_pose(head)
				var mouth := sk.to_global(hp.origin + hp.basis.y.normalized() * .021 + hp.basis.z.normalized() * .083)
				sip_cap_distance = minf(sip_cap_distance, bottle.to_global(SipProp.sip_lip()).distance_to(mouth))
				head_fail = head_fail or not mouth.is_finite()
	check(absi(sip_frames - roundi(2.58 * Engine.physics_ticks_per_second)) <= 2,
		"one full 2.58-second sip plays at half speed: %d frames" % sip_frames)
	check(bottle_frames > 44 and not bottle.visible, "drinking finishes and the cup leaves the right hand")
	var expected_pelvis := float(Action.SEATS[str(spec.id)].pelvis)
	check(absf(seated_delta - expected_pelvis) < .035 and sip_cap_distance < .105 and not head_fail,
		"individual seat fit and cup rim align with fitted rig")
	check(action.call("active") and motion.get("_state") == "Seat_Idle",
		"does not stand up when the cup is put away")
	var seated_at := player.global_position
	key(KEY_SPACE,true)
	await ticks(3)
	key(KEY_SPACE,false)
	await ticks(60)
	check(action.call("active") and player.global_position.distance_to(seated_at) < .005,
		"stays in the seat even after pressing Space and waiting another second")
	key(KEY_E,true)
	await ticks(3)
	key(KEY_E,false)
	check(motion.get("_state") == "Seat_Up", "second real E press begins the rise")
	await ticks(52)
	check(player.is_on_floor() and not action.call("active"), "stands upright on original accessible side")
	check(not player.get_collision_exceptions().has(lobby_chair), "restores chair collision after getting up")
	check(str(player.call("get_equipped_item_id")) == mounted_item, "drinking does not replace currently equipped item")
	# Break out only after finishing the cup-handling transition, even
	# when the user asks to stand up mid-sip.
	key(KEY_E,true)
	await ticks(3)
	key(KEY_E,false)
	var reached_cup := false
	for _i in 135:
		await ticks(1)
		if bottle.visible:
			reached_cup = true
			break
	check(reached_cup, "can immediately re-enter and drink again")
	key(KEY_E,true)
	await ticks(3)
	key(KEY_E,false)
	check(bottle.visible and motion.get("_state") == "Seat_Sip", "early E does not pop the cup out mid-sip")
	await ticks(240)
	check(not action.call("active") and not bottle.visible, "pending E stands up once the cup is lowered")
	print("FURNITURE_ACTION %d/%d; chair=%s desk=%s seat=%.3f sip=%.3f bottle=%d" %
		[successes, successes+failures, chair, desk, seated_delta, sip_cap_distance, bottle_frames])
	current_scene.queue_free()
	await ticks(32)
	# A fixed-FPS headless test can finish before the dummy audio thread
	# releases disconnected player streams. Allow its real clock to drain.
	if DisplayServer.get_name() == "headless":
		for _i in 6:
			OS.delay_msec(18)
			await process_frame
	quit(0 if failures == 0 else 1)
