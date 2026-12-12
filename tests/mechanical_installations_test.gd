extends SceneTree
## Stress actual generated floor placements (not a handcrafted showroom),
## then inspect real Main loading, anchor geometry and the baked navigation.
const KIT := preload("res://src/rendering/MechanicalInstallations.gd")
var count := 0
var failed := 0
var found_pool := 0
var found_data := 0
var connected_racks := 0
var open_pumps := 0
var natural: Array[Dictionary] = []
var capture_dir := ""
var game: Node3D

func _initialize() -> void:
	call_deferred("_run")

func verify(passed:bool, msg:String)->void:
	count+=1
	if not passed:
		failed+=1
		if failed<12:printerr("MECHANICAL: ",msg)

func _run() -> void:
	capture_dir=OS.get_environment("DISINFEST_MEP_CAPTURE")
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	for s in range(90):
		for n in [2,3,7]:
			var seed_value := 720903+s*8131
			var bp := FloorGenerator.generate_floor(seed_value,n)
			if bp.theme_id not in ["DATACENTER","POOL"]:
				continue
			verify(bp.verification.bfs_ok and bp.verification.key_order_valid,"natural floor retains route and keys")
			var stage := Node3D.new()
			var nav := Node3D.new()
			stage.add_child(nav)
			KIT.populate(stage,bp,nav,[])
			if bp.theme_id=="DATACENTER":
				var cable:=stage.get_node_or_null("SuspendedServiceTrays")
				verify(cable!=null and int(cable.get_meta("tray_runs",0))>=2 and int(cable.get_meta("physical_anchors",0))>=4,
					"anchored racks over natural data floor %d/%d" % [seed_value,n])
				found_data+=1
				connected_racks+=int(cable.get_meta("connected_racks",0))
			else:
				var mech:=stage.get_node_or_null("WaterTreatmentServices")
				verify(mech!=null and int(mech.get_meta("wall_runs",0))>=2 and int(mech.get_meta("reservoirs",0))>=1
					and int(mech.get_meta("pumps",0))>=1 and nav.get_child_count()>=1,
					"wall lines plus colliding tank and pump in natural pool %d/%d" % [seed_value,n])
				found_pool+=1
				open_pumps+=int(mech.get_meta("metering_pumps",0))
			if not natural.any(func(k:Dictionary): return k.theme==bp.theme_id):
				natural.append({"seed":seed_value,"floor":n,"theme":bp.theme_id})
			stage.free()
	verify(found_data>20 and found_pool>20,"stress multiple seeded natural ecologies")
	verify(connected_racks>100 and open_pumps>=15,"actual rack end drops and credited CC0 pump attachments are present")
	game=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	if DisplayServer.get_name()!="headless":
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	for room_spec in natural:
		game._on_start_new_game(room_spec.seed,room_spec.floor)
		await physics_frame
		await process_frame
		await physics_frame
		await _live_audit(game._current_scene,room_spec.theme)
	game._load_floor(9,"SUBMERGED")
	await physics_frame
	await process_frame
	verify(game._current_scene.get_node_or_null("WaterTreatmentServices")==null and game._current_scene.submerged_field!=null,
		"fully submerged scenario is unaffected")
	print("MECHANICAL: %d/%d | %d natural machine rooms and %d natural water plants | %d linked racks and %d CC0 pump attachments" % [count-failed,count,found_data,found_pool,connected_racks,open_pumps])
	game.queue_free()
	var audio:=root.get_node("AudioManager")
	for x in audio.get_children():
		if x.has_method("stop"):x.stop()
	await process_frame
	if is_instance_valid(audio):audio.queue_free()
	await create_timer(.24,true).timeout
	quit(0 if failed==0 else 1)

func _live_audit(node, theme:String) -> void:
	var bp: FloorBlueprint=node.blueprint
	verify(bp.theme_id==theme,"real Main loads the same natural ecology as the generator")
	var plumbing:=node.get_node_or_null("WaterTreatmentServices") as Node3D
	var raceway:=node.get_node_or_null("SuspendedServiceTrays") as Node3D
	var space:PhysicsDirectSpaceState3D=node.get_world_3d().direct_space_state
	if theme=="DATACENTER":
		verify(raceway!=null and raceway.visible,"real Main renders the cable kit")
		var endpoints: Array[Vector3]=raceway.get_meta("ceiling_origins")
		for p in endpoints:
			var tile:=bp.world_to_cell(p)
			verify(absf(p.y-(bp.ceiling_height-.012))<.006 and bp.is_walkable(tile.x,tile.y),"hanger plates physically reach a real roof cell")
		var origin:Vector3=bp.cell_to_world(bp.spawn_cell,.1)
		node.update_fog_of_war(origin,true)
		verify(not raceway.visible,"standard isometric roof cutaway also clears the new ceiling kit")
		node.update_fog_of_war(origin,false)
		verify(raceway.visible,"first-person restores the actual overhead install")
		if not capture_dir.is_empty():
			var first := endpoints[0]
			var room: Dictionary=bp.rooms[bp.get_room_at(bp.world_to_cell(first).x,bp.world_to_cell(first).y)]
			var center:=bp.cell_to_world(room.center,1.55)
			await _capture("data-center-cable-trays",center+Vector3(.14,0,-1.45),Vector3(first.x,2.56,first.z))
	else:
		verify(plumbing!=null and int(plumbing.get_meta("reservoirs",0))>0,"real Main builds the service room")
		var mounts:Array[Vector3]=plumbing.get_meta("wall_origins")
		var flush:=0
		for point in mounts:
			for dir:Vector3 in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
				var query:=PhysicsRayQueryParameters3D.create(point-dir*.045,point+dir*.19,1)
				var hit:=space.intersect_ray(query)
				if not hit.is_empty() and hit.collider.name=="FloorWallCol":
					flush+=1
					break
		verify(flush==mounts.size() and flush>=4,"wall-pipe backplates are supported by the actual physical wall")
		var pads: Array[Vector3]=plumbing.get_meta("skid_sites")
		for p in pads:
			var cast:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.79,p+Vector3.DOWN*.22,1)
			var h:=space.intersect_ray(cast)
			verify(not h.is_empty() and String(h.collider.name).contains("ReservoirSkidCollision"),"pump skid has actual collision and is not ghost scenery")
		var nav_map:RID=node.nav_region.get_navigation_map()
		# Region registration is deferred; a fixed-fps stress run can outrun
		# one physics frame while a newly replaced floor syncs to the map.
		var has_route := false
		for frame in range(90):
			await physics_frame
			await process_frame
			if NavigationServer3D.map_get_iteration_id(nav_map) == 0:
				continue
			var path := NavigationServer3D.map_get_path(nav_map,bp.cell_to_world(bp.spawn_cell),bp.cell_to_world(bp.exit_cell),true)
			has_route = path.size()>=2 and path[-1].distance_to(bp.cell_to_world(bp.exit_cell))<2.0
			if has_route:
				break
		verify(has_route,"baked navmesh still routes between arrival and exit")
		if not capture_dir.is_empty():
			var p:=pads[0]
			var rb:Node3D=node.nav_region.find_child("ReservoirSkidCollision",true,false)
			var front:=rb.global_basis.z.normalized()
			var side:=rb.global_basis.x.normalized()
			await _capture("water-treatment-plant",p+front*3.1-side*.23+Vector3.UP*1.58,p+Vector3.UP*.95)

func _capture(name:String, at:Vector3, look:Vector3)->void:
	var cam:=Camera3D.new()
	game.add_child(cam);cam.position=at;cam.look_at(look);cam.fov=66;cam.make_current()
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	verify(root.get_texture().get_image().save_png(capture_dir.path_join(name+".png"))==OK,"capture "+name)
	cam.clear_current();cam.queue_free()
	game.get_node("CameraRig").get_camera().make_current()
	await process_frame
