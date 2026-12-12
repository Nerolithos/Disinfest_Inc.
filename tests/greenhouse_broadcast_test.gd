extends SceneTree
## Actual generated greenhouse: visuals use the same walls, holes and roof as
## the navigable floor. Neither television static nor screen trim owns collision.
const Broadcast := preload("res://shaders/meadow_broadcast.gdshader")
var total := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _test(ok: bool, label: String) -> void:
	total += 1
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	var main := (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	main._on_start_new_game(20261210, 0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main._load_floor(6, "GREENHOUSE")
	for _i in 5:
		await physics_frame
		await process_frame
	var floor = main._current_scene
	var bp: FloorBlueprint = floor.blueprint
	var wall_mesh := floor.get_node("FloorNavigation/MM_Walls") as MultiMeshInstance3D
	var ceil_mesh := floor.get_node("MM_Ceiling") as MultiMeshInstance3D
	var walls := wall_mesh.material_override as ShaderMaterial
	var roof := ceil_mesh.material_override as ShaderMaterial
	_test(walls.shader == Broadcast and roof.shader == Broadcast, "All wall and ceiling cells use shared projection")
	_test(not walls.get_shader_parameter("sky_ceiling") and roof.get_shader_parameter("sky_ceiling"), "Ceiling identified separately for tactical cutaway and time offsets")
	_test(walls.get_shader_parameter("broadcast") == roof.get_shader_parameter("broadcast"), "Corner joins sample the same licensed sky photograph")
	_test((walls.get_shader_parameter("broadcast") as Texture2D).get_size() == Vector2(2048,1024), "Original panorama stays local and retains its size")
	_test(wall_mesh.multimesh.instance_count > 80 and ceil_mesh.multimesh.instance_count > 80, "Full floor coverage, not just a room prop")
	var walkable := floor.get_node("FloorNavigation/FloorWalkableCol") as StaticBody3D
	_test(walkable.get_child_count() >= ceil_mesh.multimesh.instance_count, "Ceiling panels neither replace nor extend walkable ground")
	var art: Node = floor.get_node("DreamEcology_GREENHOUSE")
	_test(not art.find_children("UnderstoryClusters","MultiMeshInstance3D",true,false).is_empty(), "Existing real grass clusters remain visible")
	_test(art.find_children("*","CollisionObject3D",true,false).is_empty(), "The projection and plants add no extra collision")
	_test(bp.verification["bfs_ok"] and bp.verification["key_order_valid"], "Generated routes and key ordering remain valid")
	var goal := bp.cell_to_world(bp.exit_cell, .04)
	var nav_path := NavigationServer3D.map_get_path(floor.nav_region.get_navigation_map(), floor.spawn_position, goal, true)
	_test(nav_path.size() > 1 and nav_path[-1].distance_to(goal) < 1.5, "Actual baked nav connects spawn to exit")

	# Ray-test the unchanged physical wall and a clear ordinary doorway.
	var world: PhysicsDirectSpaceState3D = floor.get_world_3d().direct_space_state
	var wall_body := floor.get_node("FloorNavigation/FloorWallCol") as StaticBody3D
	var sample := wall_body.get_child(0) as CollisionShape3D
	var w := sample.global_position
	var ray := PhysicsRayQueryParameters3D.create(w + Vector3.UP * bp.ceiling_height, w, 1)
	_test(world.intersect_ray(ray).get("collider") == wall_body, "An actual wall remains solid under the display")
	var open_count := 0
	for door in bp.doors:
		if not str(door["locked_key_id"]).is_empty():
			continue
		var center := bp.cell_to_world(door["cell"], 1.20)
		var axis := Vector3.BACK if door["horizontal"] else Vector3.RIGHT
		var r := PhysicsRayQueryParameters3D.create(center-axis*.42,center+axis*.42,1,[(main._player as CharacterBody3D).get_rid()])
		if world.intersect_ray(r).is_empty():
			open_count += 1
	_test(open_count > 0, "Door opening is a real unblocked volume, not overdrawn by the field")
	_test(is_instance_valid(floor.stairwell) and not floor.stairwell.door_open, "Physical stair gate is still present and closed")
	main.queue_free()
	await process_frame
	var am := root.get_node("AudioManager")
	for child in am.get_children():
		if child.has_method("stop"):
			child.stop()
	await create_timer(.16,true).timeout
	print("GREENHOUSE BROADCAST %d/%d | full façade and roof, original meadow, real wide door, existing collision and nav" % [total-failures,total])
	quit(0 if failures==0 else 1)
