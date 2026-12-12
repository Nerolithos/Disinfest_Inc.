extends SceneTree
## Role semantics, deterministic weights, and player capsule through every sampled stall.
const L := preload("res://src/pcg/DreamRoomLayout.gd")
const LIB := preload("res://src/rendering/OfficePropLibrary.gd")
var checks := 0
var fails := 0
var restroom_total := 0
var restroom_ready := 0
var same_seed := 0
var paired := 0
var weights_seen := {}
var physically_tested := 0
var photos: bool
func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		if fails <= 12:
			printerr("FURNISHING: ", message)

func _run() -> void:
	photos = DisplayServer.get_name() != "headless" and not OS.get_environment("DISINFEST_ROOMS_CAPTURE").is_empty()
	var shot: Array[FloorBlueprint] = []
	for theme in ["OFFICE", "ARCHIVE", "COMMERCIAL", "SURREAL"]:
		for i in range(36):
			var seed_value := 2317701 + i * 33269
			var bp := FloorGenerator.generate_floor(seed_value, 2 + i % 3, "1.0.0", theme)
			if i < 4:
				_check(bp.furniture == FloorGenerator.generate_floor(seed_value, 2 + i % 3, "1.0.0", theme).furniture, "a furnishing plan must be deterministic")
				same_seed += 1
			_check(bp.verification["bfs_ok"] and bp.verification["furniture_clear"], "original topology remains playable")
			var rooms := _index_by_room(bp)
			for room in bp.rooms:
				var rid: int = room.id
				var pieces: Array = rooms.get(rid, [])
				var typ: String = room.room_type
				if typ == "restroom" and not room.is_spawn and not room.is_exit:
					_audit_restroom(pieces)
				elif typ in ["cubicle_bullpen", "executive_office", "inverted_office"]:
					_audit_office(pieces)
			if i <= 3 and theme != "SURREAL":
				shot.append(bp)
	_check(restroom_total >= 100 and float(restroom_ready)/restroom_total >= .95, "more than 95% of substantive restrooms get a complete plan")
	_check(paired >= 120 and weights_seen.size() == 3, "weighted plans actually produce desk-bank, collaboration and visitor clusters")
	for opt in shot:
		await _sample_physics(opt)
	_check(physically_tested >= 12, "physical samples exercised multiple live Godot stall entries")
	print("FUNCTIONAL FURNISHING: %d/%d checks; %d/%d restrooms; %d office groups, %d identical reruns, %d actual capsule sweeps" %
		[checks-fails, checks,restroom_ready,restroom_total,paired,same_seed,physically_tested])
	quit(0 if fails == 0 else 1)

func _index_by_room(bp: FloorBlueprint) -> Dictionary:
	var d := {}
	for item in bp.furniture:
		var rid: int = item.room_id
		if not d.has(rid):
			d[rid] = []
		d[rid].append(item)
	return d

func _audit_restroom(pieces: Array) -> void:
	restroom_total += 1
	var roles := {}
	var station_yaw := -23.0
	for item in pieces:
		var role := str(item.get("function_role", ""))
		roles[role] = 1 + roles.get(role, 0)
		if role == "pan":
			var angle: float = item.rot_y
			_check(station_yaw == -23.0 or is_equal_approx(station_yaw, angle), "pans face a common aisle")
			station_yaw = angle
	var pans := int(roles.get("pan",0))
	if pans == 0:
		return
	restroom_ready += 1
	_check(roles.get("divider",0) == pans+1 and roles.get("door",0) == pans, "each toilet belongs to an enclosed stall")
	_check(roles.get("paper",0) == pans and roles.get("sink",0) >= 1 and roles.get("dryer",0) == 1, "pans have paper and wash zone has a basin and dryer")
	_check(roles.get("",0)==0, "restroom never inherits stray generic office furnishings")
	for item in pieces:
		_check(LIB.size_for(item.asset_id) != Vector3.ZERO, "every fixture renders")

func _audit_office(pieces: Array) -> void:
	var groups := {}
	for item in pieces:
		if not item.has("function_index"):
			continue
		var i: int = item.function_index
		if not groups.has(i):
			groups[i] = []
		groups[i].append(item)
	for group: Array in groups.values():
		paired += 1
		var plan: String = group[0].function_group
		weights_seen[plan] = true
		if plan == "visitor":
			_check(group.size() == 3, "visitor furniture never spawns orphaned")
		else:
			_check(group.size() == (6 if plan == "team" else 3), "every office group contains aligned desks, chairs and desktop objects")
			for i in range(0,group.size(),3):
				var desk: Dictionary = group[i]; var chair: Dictionary = group[i+1]; var accessory: Dictionary = group[i+2]
				_check(desk.function_role=="desk" and chair.function_role=="seat" and desk.pos.distance_to(chair.pos)>.90 and not accessory.solid,
					"paired furniture, predictable chair clearance and no tabletop collider")

func _sample_physics(bp: FloorBlueprint) -> void:
	var builder_script := load("res://src/pcg/FloorBuilder.gd") as Script
	var builder = builder_script.new()
	var player_dummy := Node3D.new()
	root.add_child(player_dummy);player_dummy.position = Vector3(0,-7,0)
	root.add_child(builder);builder.build_from_blueprint(bp, player_dummy, false)
	for room in bp.rooms:
		builder.reveal_room(room.id)
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = builder.get_world_3d().direct_space_state
	var first_pan: Dictionary = {}
	var first_desk: Dictionary = {}
	for item in bp.furniture:
		var role := str(item.get("function_role",""))
		if role == "desk" and first_desk.is_empty():
			first_desk = item
		if role != "pan":
			continue
		if first_pan.is_empty():
			first_pan = item
		var front := Vector3(sin(item.rot_y),0.0,cos(item.rot_y))
		var shape := CapsuleShape3D.new()
		shape.height = 1.72
		shape.radius = .33 # actual player capsule is .30
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape;query.collision_mask=1;query.margin=.01
		query.transform = Transform3D(Basis.IDENTITY, Vector3(item.pos) + front * 2.03 + Vector3.UP*.89)
		_check(space.intersect_shape(query, 1).is_empty(), "stall has clear front waiting aisle: " + str(item.pos))
		query.motion = -front * 1.29  # ends 0.74 m from bowl centre, beyond its 0.34 m front
		var sweep := space.cast_motion(query)
		_check(sweep.size()==2 and sweep[0]>.998,"a player can enter a partially open stall: %s %s" % [item.pos,sweep])
		physically_tested += 1
	if photos and not first_pan.is_empty():
		await _take_room_photo(builder, first_pan, 5.15, 2.17, "restroom")
	if photos and not first_desk.is_empty():
		await _take_room_photo(builder, first_desk, 5.40, 2.80, "office")
	builder.queue_free();player_dummy.queue_free()
	await process_frame

func _take_room_photo(builder: Node3D, item: Dictionary, distance: float, eye: float, title: String) -> void:
	var filename := OS.get_environment("DISINFEST_ROOMS_CAPTURE").path_join(title + ".png")
	if FileAccess.file_exists(filename):
		return
	var f := Vector3(sin(item.rot_y),0,cos(item.rot_y))
	var t := Vector3(f.z, 0, -f.x)
	var at: Vector3 = item.pos
	var cam := Camera3D.new();builder.add_child(cam)
	cam.position = at + distance*f + Vector3.UP*eye + t*1.4
	cam.look_at(at + Vector3.UP*.77 - t*.65)
	cam.fov=63.0;cam.make_current()
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	print("FUNCTIONAL FURNISHING CAPTURE: ", root.get_texture().get_image().save_png(filename), " ", filename)
	cam.queue_free()
