extends SceneTree
## Regression: fixed architecture and clues must not create new obstacles.
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func run() -> void:
	var main := (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	main._on_start_new_game(20261210, 0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var rooms := 0
	var doors := 0
	var boards := 0
	var good_paths := 0
	for index in range(3):
		root.get_node("GameState").global_seed=20261210+index*73
		main._load_floor(3, "OFFICE")
		for j in 10:
			await physics_frame
			await process_frame
		var floor = main._current_scene
		var bp: FloorBlueprint=floor.blueprint
		var art: Node=floor.get_node("DreamEcology_OFFICE")
		var wayfinding:=art.find_children("OfficeDoorMarker*", "Node3D", true, false)
		var wall_badges:=art.find_children("OfficeRoomMarker*", "Node3D", true, false)
		var department_boards:=art.find_children("DepartmentNoticeBoard*", "Node3D", true, false)
		rooms+=wall_badges.size()
		doors+=wayfinding.size()
		boards+=department_boards.size()
		check(art.find_children("*","CollisionObject3D",true,false).is_empty(),"Office dressing adds no collision shape")
		check(not wall_badges.is_empty() and not department_boards.is_empty(),"Real department faces are built")
		for sign in wayfinding:
			var cell: Vector2i=sign.get_meta("door_cell")
			check(bp.get_cell(cell.x,cell.y)==FloorBlueprint.CellType.DOOR and sign.position.y-.12>2.25,"Corridor signs follow actual door cells and stay above heads")
		var exit_point := bp.cell_to_world(bp.exit_cell,.04)
		var nav_path := NavigationServer3D.map_get_path(floor.nav_region.get_navigation_map(),floor.spawn_position,exit_point,true)
		var reachable := nav_path.size()>1 and nav_path[-1].distance_to(exit_point)<1.6
		check(reachable,"Office spawn-to-exit route survives decoration")
		if reachable: good_paths+=1
		if index==0 and "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
			await capture(floor,department_boards,wayfinding)
	check(doors>=3 and rooms>=3 and boards>=3,"Independent procedural offices contain localized points of reference")
	main._load_floor(5,"SAFE_FLOOR")
	await process_frame
	var safe: Node = main._current_scene
	check(safe.find_children("OfficeRoomMarker*","Node3D",true,false).is_empty() and safe.find_children("NoticeLamp*","Light3D",true,false).is_empty(),"Office dressing does not leak into safe rooms")
	main.queue_free()
	await process_frame
	for o in root.get_node("AudioManager").get_children():
		if o.has_method("stop"): o.stop()
	await create_timer(.16,true).timeout
	print("OFFICE ATMOSPHERE %d/%d | %d room markers, %d door markers, %d department boards, %d actual nav routes" %[checks-failures,checks,rooms,doors,boards,good_paths])
	quit(0 if failures==0 else 1)

func capture(floor: Node, boards: Array[Node], wayfinding: Array[Node]) -> void:
	var cam:=Camera3D.new()
	cam.fov=68
	cam.near=.08
	floor.add_child(cam)
	cam.make_current()
	var hud_layers: Array[CanvasLayer]=[]
	for node in current_scene.get_children():
		if node is CanvasLayer and node.visible:
			node.hide()
			hud_layers.append(node)
	paused=true
	var items: Array[Node3D]=[boards[0]]
	if not wayfinding.is_empty(): items.append(wayfinding[0])
	for i in items.size():
		var art:=items[i]
		var z:=art.global_basis.z
		var x:=art.global_basis.x
		cam.global_position=art.global_position+z*(2.22 if i==0 else 1.86)+x*(-.64 if i==0 else .28)
		cam.global_position.y=1.68
		cam.look_at(art.global_position+Vector3.DOWN*(.08 if i==0 else .24))
		for tick in 5: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/disinfest-office-variety-%d.png" % i)
	for hud in hud_layers: hud.show()
	cam.queue_free()
	paused=false
