extends SceneTree
## Actual E-entry path unchanged; measure the dressed model in that pose.
## The fixture compares current to the unaltered bind at the same seated joints.
var front_hem: Array = []
var side_hem: Array = []
var leg_surface: Array = []
var tested_skirts := 0
const ACTION = preload("res://src/player/AvatarFurnitureAction.gd")
var main: Node3D
var player: CharacterBody3D
var skeleton: Skeleton3D
var body_skin: Skin
var proof := ""
var good := 0
var bad := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(valid: bool, label: String) -> void:
	if valid:
		good += 1
	else:
		bad += 1
		printerr("FAIL SKIRT: ", label)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seat-proof=/tmp/") and DisplayServer.get_name() != "headless":
			proof = arg.trim_prefix("--seat-proof=")
			DirAccess.make_dir_recursive_absolute(proof)
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	main = current_scene
	player = main.get_node("Player")
	skeleton = player.get("_skeleton")
	main.call("_on_start_new_game",22209,0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pick_skinned_vertices()
	var lobby: Node3D = main.get("_current_scene")
	var normal_seat := get_nodes_in_group("avatar_seats")[0] as StaticBody3D
	await _seat(normal_seat)
	for fixture in [["chair",Vector3(-4.6,.026,-.1),Vector2(.564,.611),.91,.24],
			["task_chair",Vector3(-.1,.026,4.15),Vector2(.611,.64),.96,-.17],
			["pool_bench",Vector3(4.45,.026,2.57),Vector2(1.316,.517),.54,.26]]:
		_check(lobby._place_open_prop(fixture[0],fixture[1],fixture[4],fixture[2],fixture[3],true),
			"actual shipped seat placed in playable lobby")
		await _frames(2)
		await _seat(get_nodes_in_group("avatar_seats")[-1] as StaticBody3D)
	_check(tested_skirts == 4, "four live fitted seating silhouettes")
	print("SEATED_SKIRT %d/%d" % [good,good+bad])
	var audio := root.get_node("AudioManager")
	for child in audio.get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
			child.stop()
			child.stream = null
	main.queue_free()
	for i in 10:
		await process_frame
		OS.delay_msec(15)
	quit(int(bad > 0))

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _key(code: int, held: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = held
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _seat(seat: StaticBody3D) -> void:
	var meta: Dictionary = seat.get_meta(ACTION.SEAT_HULL)
	var side := seat.global_basis.x.normalized()
	var forward := seat.global_basis.z.normalized()
	var base := seat.global_position - Vector3.UP*float(meta.size.y)*.5
	player.global_position = base + forward*(float(meta.size.z)*.5+.47) + Vector3.UP*.073
	player.velocity = Vector3.ZERO
	var camera := main.get_node("CameraRig") as CameraRig
	camera.yaw = atan2(forward.x,forward.z)
	camera.iso_yaw = camera.yaw
	await _frames(16)
	_key(KEY_E,true); await _frames(3); _key(KEY_E,false)
	var action = player.get("_furniture")
	_check(action.mode == "seat" and action.data.seat == seat, "actual keyboard enters selected seat")
	if action.mode != "seat":
		return
	var front_id := skeleton.find_bone("J_Sec_L_SkirtFront_01")
	var start := skeleton.get_bone_pose_position(front_id)
	var max_sit_step := await _transition(front_id,42)
	var motion := player.get_node("AvatarMotion")
	_check(float(motion.get("_furniture_weight")) > .95, "stable full seat recovery phase")
	_measure_lap(base,seat)
	if not proof.is_empty():
		await _photo(str(meta.id)+"-left",base,side,forward,1.0)
		await _photo(str(meta.id)+"-right",base,side,forward,-1.0)
	var movement := skeleton.get_bone_pose_position(front_id).distance_to(start)
	var max_drink_step := await _transition(front_id,180)
	_key(KEY_E,true)
	await _frames(2)
	_key(KEY_E,false)
	var max_stand_step := await _transition(front_id,70)
	max_stand_step = maxf(max_stand_step,max_drink_step)
	_check(movement > .018 and maxf(max_sit_step,max_stand_step) < .034,
		"local skirt controls blend in and out without snapping")
	var settled := true
	for leg in ["L","R"]:
		for panel in ["Front","Side"]:
			var idx := skeleton.find_bone("J_Sec_"+leg+"_Skirt"+panel+"_01")
			var rest := skeleton.get_bone_rest(idx)
			settled = settled and skeleton.get_bone_pose_position(idx).is_equal_approx(rest.origin)
			settled = settled and absf(skeleton.get_bone_pose_rotation(idx).dot(rest.basis.get_rotation_quaternion())) > .9995
	_check(settled and not action.active(), "original local garment restored after normal standing")

func _transition(bone: int, count: int) -> float:
	var largest := 0.0
	var previous := skeleton.get_bone_pose_position(bone)
	for i in count:
		await physics_frame
		var now := skeleton.get_bone_pose_position(bone)
		largest = maxf(largest, now.distance_to(previous))
		previous = now
	return largest

func _local(world: Vector3, base: Vector3, node: Node3D) -> Vector3:
	return node.global_basis.inverse() * (world-base)

func _deformed(sample: Array) -> Vector3:
	var point := Vector3.ZERO
	var v: Vector3 = sample[0]
	for j in 4:
		var w: float = sample[2][j]
		if w < .0005: continue
		var n: int = sample[1][j]
		var bone := body_skin.get_bind_bone(n)
		if bone < 0:
			bone = skeleton.find_bone(body_skin.get_bind_name(n))
		point += skeleton.get_bone_global_pose(bone) * body_skin.get_bind_pose(n) * v * w
	return skeleton.to_global(point)


func _pick_skinned_vertices() -> void:
	var body := skeleton.get_node("Body") as MeshInstance3D
	body_skin = body.skin
	for surface in body.mesh.get_surface_count():
		var arr := body.mesh.surface_get_arrays(surface)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var bind_names := PackedStringArray()
		for i in body_skin.get_bind_count():
			bind_names.push_back(String(body_skin.get_bind_name(i)))
		for i in pos.size():
			var v := pos[i]
			if v.y < .64 or v.y > .833:
				continue
			var filter := Vector4.ZERO # front, side, all skirt, thighs
			for j in 4:
				var name_b := bind_names[indices[i*4+j]]
				var amount := weights[i*4+j]
				if name_b.contains("_Skirt"):
					filter.z += amount
				if name_b.contains("_SkirtFront"):
					filter.x += amount
				if name_b.contains("_SkirtSide"):
					filter.y += amount
				if name_b.ends_with("_UpperLeg"):
					filter.w += amount
			var sample := [v, indices.slice(i*4,i*4+4), weights.slice(i*4,i*4+4)]
			if filter.x > .27 and v.z > .065 and v.y < .768:
				front_hem.append(sample)
			if filter.y > .30 and absf(v.x) > .124 and v.y < .791:
				side_hem.append(sample)
			if filter.z < .04 and filter.w > .72:
				leg_surface.append(sample)


func _measure_lap(base: Vector3, seat: Node3D) -> void:
	var label := str(seat.get_meta(ACTION.SEAT_HULL).id)
	var motion := player.get_node("AvatarMotion")
	var helper = motion.get("_seated_skirt")
	_check(front_hem.size() >= 20 and side_hem.size() >= 20 and leg_surface.size() >= 20,
		"actual skinned garment and thigh vertices sampled")
	if not is_instance_valid(helper):
		return
	var w: float = motion.get("_furniture_weight")
	var active := _pose_metrics(base, seat)
	helper.apply(0.0)
	var prior := _pose_metrics(base, seat)
	helper.apply(w, float(motion.get("_furniture_pose").get("lean", .0)))
	_check(active.front > prior.front + .025, "hem covers visibly more of the actual thigh "+label)
	_check(active.sides.x >= 4.0 and active.sides.y >= 4.0, "both skirt sides remain outside skin "+label)
	_check(active.near_lap >= 8, "front hem lands near real thigh surface "+label)
	tested_skirts += 1
	print("SKIRT CONTACT %s legacy/new reach %.3f/%.3f m | near lap %d vertices | outside left/right %s" %
		[label,prior.front,active.front,active.near_lap,str(active.sides)])



func _pose_metrics(base: Vector3, seat: Node3D) -> Dictionary:
	var bare := PackedVector3Array()
	var front := -INF
	var near_lap := 0
	var sides := Vector2.ZERO
	for sample in leg_surface:
		bare.append(_local(_deformed(sample),base,seat))
	for sample in front_hem:
		var point := _local(_deformed(sample),base,seat)
		front = maxf(front,point.z)
		var top := -INF
		for leg in bare:
			if absf(leg.x-point.x) < .024 and absf(leg.z-point.z) < .028:
				top = maxf(top,leg.y)
		if is_finite(top) and absf(point.y-top) <= .040:
			near_lap += 1
	for sample in side_hem:
		var point := _local(_deformed(sample),base,seat)
		var side: float = signf(point.x)
		var edge := -INF
		for leg in bare:
			if absf(leg.y-point.y) < .044 and absf(leg.z-point.z) < .024 and leg.x*side > .0:
				edge = maxf(edge, leg.x*side)
		if is_finite(edge) and point.x*side-edge >= .003:
			sides[0 if side > 0.0 else 1] += 1
	return {"front":front,"near_lap":near_lap,"sides":sides}


func _photo(label: String, base: Vector3, side: Vector3, heading: Vector3, turn: float) -> void:
	paused = true
	var lens := Camera3D.new()
	main.add_child(lens)
	var amount := .85 if turn > .0 else 1.10
	lens.global_position = base + side * (1.46 * turn) + heading * amount + Vector3.UP * .99
	lens.look_at(base+heading*.18+Vector3.UP*.68)
	lens.fov = 46.0
	lens.make_current()
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(proof.path_join(label+".png")) == OK,"native close-up "+label)
	main.get_node("CameraRig").get_camera().make_current()
	lens.queue_free()
	paused = false
