extends SceneTree
## Run with an isolated project copy, the production Main scene and no save loads.
## Geometry/visibility guardrails complement the fixed Metal views in visual_tour.
var scene_art: GDScript
const SEED := 20261210
var checks := 0
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(what)

func _run() -> void:
	seed(SEED)
	AudioServer.set_bus_mute(0,true)
	# The score player lives one level beneath the audio autoload.
	# Stop its loop while this visual-only test still has frames to flush.
	for voice in root.get_node("AudioManager").find_children("*","AudioStreamPlayer",true,false):
		voice.stop()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var game := current_scene
	scene_art = load("res://src/rendering/DreamThemeArt.gd")
	game.call("_on_start_new_game",SEED,0)
	root.set_disable_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for spec in [[6,"GREENHOUSE"],[7,"COMMERCIAL"],[5,"SAFE_FLOOR"],[3,"SURREAL"]]:
		game.call("_load_floor",spec[0],spec[1])
		for i in 4:
			await physics_frame
		var built := game.get("_current_scene") as Node3D
		var bp: FloorBlueprint = built.get("blueprint")
		var art := built.get_node("DreamEcology_"+bp.theme_id)
		check(bp.verification.bfs_ok and bp.verification.key_order_valid, "Routes and key ordering: "+bp.theme_id)
		var overhead: Array = built.get("_dream_overhead")
		var practicals := art.find_children("PracticalSpill*","SpotLight3D",true,false)
		var safe_lighting := true
		for light in practicals:
			safe_lighting = safe_lighting and not light.shadow_enabled and light.spot_range < 2.7 and light.distance_fade_enabled
		check(safe_lighting, "Short-range illumination must not take shadow slots")
		match bp.theme_id:
			"GREENHOUSE":
				_field(art,bp)
				for kind in ["grass","dirt"]:
					var patch := built.get_node("FloorNavigation/MM_WalkSurface_"+kind)
					check(patch.material_override.shader == scene_art.VELDT, "Actual surface keeps its physical tile: "+kind)
			"COMMERCIAL":
				var room_sets := art.find_children("AfterLunch_*","MeshInstance3D",true,false)
				check(not room_sets.is_empty(), "Mounted food service")
				check(not art.find_children("PendantPair*","MeshInstance3D",true,false).is_empty(), "Lights over a real table")
				check(not practicals.is_empty() and practicals.size() <= 2*room_sets.size(),"At most one table and one hatch spill per cafeteria")
				_check_table_mesh(built,room_sets)
			"SAFE_FLOOR":
				var signboard := art.get_node_or_null("SaveStationLightbox")
				var bay := art.get_node_or_null("DistributionBay") as MeshInstance3D
				check(bay != null and bay.mesh.get_surface_count() == 1, "One batch for floor paint, clerestory and stored goods")
				check(is_instance_valid(signboard) and signboard in overhead,"Sign hidden with ceiling")
				check(practicals.size() == 1,"One spill at the save desk")
			"SURREAL":
				check(practicals.is_empty() and built.get("floor_lights").is_empty(), "Blackout receives no light")
				continue
		check(art.find_children("*","CollisionObject3D",true,false).is_empty(),"No new collisions or pickups: "+bp.theme_id)
		built.call("update_fog_of_war",built.get("spawn_position"),true)
		check(overhead.all(func(node): return not node.visible), "Tactical cutaway hides overhead fixtures")
		built.call("update_fog_of_war",built.get("spawn_position"),false)
		check(overhead.all(func(node): return node.visible), "Return to the shoulder camera restores overhead fixtures")
	game.queue_free()
	await process_frame
	for channel in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for voice in root.get_node("AudioManager").find_children("*",channel,true,false):
			voice.stop()
			voice.stream = null
	# Audio mixing is wall-clock driven even with a fixed simulation step.
	for tick in 14:
		OS.delay_msec(12)
		await process_frame
	print("NIGHT SHIFT ECOLOGIES %d/%d" % [checks-errors,checks])
	quit(1 if errors else 0)

func _field(art: Node, bp: FloorBlueprint) -> void:
	var fields := art.find_children("*","MultiMeshInstance3D",true,false)
	var grounded := true
	var first_room := 0
	var expected := 0
	# The dummy headless rasterizer returns identity for every transform.
	# Check the actual placement input, then verify GPU data on a renderer.
	for room in bp.rooms:
		if room.is_exit or room.room_type == "restroom" or scene_art._wall_positions(bp,room.rect).is_empty():
			continue
		var seed_rng := RandomNumberGenerator.new()
		seed_rng.seed = bp.seed_hash ^ (int(room.id)*9817+611383)
		var patch: Array = scene_art._meadow_points(bp,room,seed_rng)
		expected += patch.size()+floori(float(patch.size())/7.0)
		if room.is_spawn:
			first_room = patch.size()
		for p in patch:
			var cell := bp.world_to_cell(p)
			grounded = grounded and is_zero_approx(p.y) and bp.get_cell(cell.x,cell.y) == FloorBlueprint.CellType.FLOOR
	var count := 0
	for child in fields:
		if child.material_override == null or child.material_override.shader != scene_art.WIND:
			continue
		var field: MultiMesh = child.multimesh
		count += field.instance_count
		if DisplayServer.get_name() == "headless":
			continue
		for i in field.instance_count:
			var p := field.get_instance_transform(i).origin
			var cell := bp.world_to_cell(p)
			grounded = grounded and is_zero_approx(p.y) and bp.get_cell(cell.x,cell.y) == FloorBlueprint.CellType.FLOOR
	check(count == expected,"Rendered batches correspond to generated roots")
	check(grounded,"No roots above the ground, in doors or corridors")
	check(first_room > 160,"Arrival bed is planted")
	check(count <= 2286*bp.rooms.size(),"Bounded plant count")
	var room: Dictionary = bp.rooms[0]
	var r := RandomNumberGenerator.new()
	r.seed = bp.seed_hash
	var one: Array = scene_art._meadow_points(bp,room,r)
	r.seed = bp.seed_hash
	check(one == scene_art._meadow_points(bp,room,r),"Deterministic local scatter")

func _check_table_mesh(built: Node, sets: Array) -> void:
	# Only tableware has vertices this far from the walls at seated height.
	# Verify the low ceramic/linen geometry sits on a registered physical top.
	var accepted := 0
	var supported := true
	for chosen in sets:
		var room_id := int(str(chosen.name).get_slice("_",1))
		var bp: FloorBlueprint = built.get("blueprint")
		var rect: Rect2i = bp.rooms[room_id].rect
		var inside := Rect2(Vector2(rect.position)*bp.cell_size,Vector2(rect.size)*bp.cell_size).grow(-.30)
		var verts: PackedVector3Array = chosen.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p in verts:
			if p.y < .75 or p.y > .91 or not inside.has_point(Vector2(p.x,p.z)):
				continue
			var surface: Dictionary = built.call("_placement_surface_at",p,room_id,.01)
			if surface.is_empty():
				supported = false
				continue
			accepted += 1
			supported = supported and p.y >= float(surface.height)-.001 and p.y <= float(surface.height)+.14
	check(accepted > 100 and supported,"Cup and tray heights use the actual GLB table planes")
