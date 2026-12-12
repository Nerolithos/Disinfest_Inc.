extends SceneTree
## Run only in a copy with application/config/name beginning "DISINFEST QA".
## 160 deterministic layouts + the real Main, 3D collisions and baked navmesh.
const LAYOUT := preload("res://src/pcg/DreamRoomLayout.gd")
const WALK := preload("res://src/audio/WalkSurface.gd")
var checks := 0
var errors := 0
var stations := 0
var paths := 0

func _initialize() -> void:
	_run.call_deferred()


func _test(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		return
	errors += 1
	if errors < 12:
		push_error(label)


func _layout(bp: FloorBlueprint) -> void:
	var rooms := bp.rooms.filter(func(room): return room.get("service_kitchen", false))
	var tag := "seed %d / floor %d" % [bp.global_seed, bp.floor_number]
	_test(rooms.size() == 1, tag+" has one kitchen")
	if rooms.size() != 1: return
	var room: Dictionary = rooms.front()
	_test(not room.is_exit and not room.is_spawn and room.room_type == "service_kitchen", tag+" preserves arrival and exit")
	_test(WALK.at_cell(bp, room.center, "marble") == "tile", tag+" shared tile material and footsteps")
	_test(bp.verification.bfs_ok and bp.verification.key_order_valid and bp.verification.spawn_safe, tag+" access intact")
	var rect: Rect2i = room.rect
	var bounds := Rect2(Vector2(rect.position)*bp.cell_size,Vector2(rect.size)*bp.cell_size)
	var openings := LAYOUT._openings(bp, rect, room.id)
	var boxes: Array[Rect2] = []
	var goals: Array[Vector2] = [LAYOUT._xz(bp.cell_to_world(room.center))]
	for lip in openings:
		goals.append(LAYOUT._clamp_to(bounds.grow(-.55), lip))
	for item in bp.items + bp.interactables:
		if item.get("room_id", -1) == room.id:
			goals.append(LAYOUT._clamp_to(bounds.grow(-.55), LAYOUT._xz(item.get("cache_approach", item.pos))))
	var roles := {}
	for f in bp.furniture:
		if f.room_id != room.id:
			if bp.rooms[f.room_id].room_type == "cafeteria":
				_test(f.kind not in ["printer_unit", "laptop"], tag+" no office props blocking the service hatch")
			continue
		_test(f.kind == "kitchen_unit" and f.solid, tag+" no generic lounge or unsupported pickup")
		if f.kind != "kitchen_unit": continue
		stations += 1
		roles[f.kitchen_role] = true
		var box := LAYOUT.footprint(f.pos, f.size, f.rot_y)
		var valid := bounds.encloses(box) and LAYOUT._on_solid_floor(bp, box)
		for other in boxes:
			valid = valid and not other.grow(.22).intersects(box)
		for opening in openings:
			valid = valid and not box.grow(1.25).has_point(opening)
		for item in bp.items + bp.interactables + bp.enemies:
			if item.get("room_id", -1) == room.id:
				var lip := .41 if item.has("cache_approach") else .97
				valid = valid and not box.grow(lip).has_point(LAYOUT._xz(item.pos))
		_test(valid, tag+" station, opening and pickup clearance: "+str(f.kitchen_role))
		var front := Basis(Vector3.UP,f.rot_y).z
		if f.kitchen_role != "island":
			var behind := bp.world_to_cell(f.pos - front*.56)
			_test(bp.get_cell(behind.x,behind.y) == FloorBlueprint.CellType.WALL, tag+" backsplash has a structural wall")
		boxes.append(box)
		goals.append(LAYOUT._xz(f.pos + front*1.15))
	_test(roles.has_all(["range","wash","prep","cold"]),tag+" differentiated work zones")
	_test(LAYOUT._sanitary_connected(bounds.grow(-.39),goals,boxes),tag+" all equipment and entrances share a player-width route")


func _run() -> void:
	if not str(ProjectSettings.get_setting("application/config/name")).begins_with("DISINFEST QA"):
		printerr("Run in an isolated QA copy to avoid modifying player data.")
		quit(2)
		return
	for i in 160:
		var bp := FloorGenerator.generate_floor(20261210 + i*917, 3 + i%26, "1.0.0", "COMMERCIAL")
		_layout(bp)
		if i < 5:
			var replay := FloorGenerator.generate_floor(bp.global_seed, bp.floor_number, "1.0.0", "COMMERCIAL")
			_test(replay.furniture == bp.furniture and replay.rooms == bp.rooms, "replay preserves station layout")
	for theme in ["OFFICE", "DATACENTER", "SURREAL", "SAFE_FLOOR", "BOSS_FLOOR"]:
		var bp := FloorGenerator.generate_floor(20261210, 7, "1.0.0", theme)
		_test(not bp.rooms.any(func(r): return r.get("service_kitchen", false)), "no kitchen on "+theme)
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await scene_changed
	var game := current_scene
	game.call("_on_start_new_game",20261210,0)
	root.set_disable_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for index in 5:
		root.get_node("GameState").global_seed = 20261210 + index*917
		game.call("_load_floor",7,"COMMERCIAL")
		for i in 8:
			await physics_frame
			await process_frame
		var built := game.get("_current_scene") as Node3D
		var bp: FloorBlueprint = built.get("blueprint")
		var art := built.get_node_or_null("DreamEcology_COMMERCIAL/ServiceKitchen")
		_test(art != null and art.has_node("Overhead/Extraction/VentilatedHood"), "mounted extractor under ceiling")
		if not art: continue
		var region := built.get("nav_region") as NavigationRegion3D
		var nav_map := region.get_navigation_map()
		var start := bp.cell_to_world(bp.spawn_cell,.04)
		var space := built.get_world_3d().direct_space_state
		var units := bp.furniture.filter(func(f): return f.kind == "kitchen_unit")
		var batches := art.find_children("FittedBay","MeshInstance3D",true,false)
		_test(units.size() == batches.size(), "actual visible stations match collision plan")
		_test(art.get_node("Overhead") in built.get("_dream_overhead"), "cutaway registered")
		for unit in units:
			var front := Basis(Vector3.UP,unit.rot_y).z
			var goal: Vector3 = unit.pos + front*1.15 + Vector3.UP*.04
			var route := NavigationServer3D.map_get_path(nav_map,start,goal,true)
			var usable := route.size() > 1 and route[-1].distance_to(goal) < .67
			_test(usable,"walkable 3D approach: %d %s" % [bp.global_seed,unit.kitchen_role])
			if usable: paths += 1
			var body := space.intersect_ray(PhysicsRayQueryParameters3D.create(unit.pos+Vector3.UP*2.24,unit.pos+Vector3.UP*.13,1))
			_test(not body.is_empty() and absf(body.position.y-unit.height)<.05,"collision height at "+str(unit.kitchen_role))
	game.queue_free()
	await process_frame
	for voice in root.get_node("AudioManager").get_children():
		if voice.has_method("stop"): voice.stop()
	await create_timer(.19,true).timeout
	print("SERVICE KITCHEN %d/%d: 160 layouts, %d stations, %d live routes" % [checks-errors,checks,stations,paths])
	quit(0 if errors == 0 else 1)
