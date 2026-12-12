extends SceneTree
## A single owner for the annex throat across actual loaded game floors.
## Never advances via autosave or alters the active save slot.
var stairs
var checks := 0
var failures := 0
var actual := 0
var capture_dir := ""
var game: Node3D

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 20:
			printerr("STAIR VISIBILITY: ",what)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stairproof=/tmp/") and DisplayServer.get_name() != "headless":
			capture_dir=arg.trim_prefix("--stairproof=")
			DirAccess.make_dir_recursive_absolute(capture_dir)
	stairs=load("res://src/world/PhysicalStairwell.gd")
	game=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	current_scene=game
	await process_frame
	var state:=root.get_node("GameState")
	if game.get_node_or_null("Player")==null:
		printerr("Main did not construct Player; aborting this geometry audit")
		quit(2)
		return
	game._on_start_new_game(770100,1)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	# Real Main -> FloorGenerator -> FloorBuilder. A mixture of dimensions,
	# orientations, special branches, seeded wall cells and a fabricated view
	# position only for the line-of-sight proof, not for generation.
	for spec in [[770100,1,"OFFICE"],[770112,4,"OFFICE"],[241814,3,"GREENHOUSE"],
			[583291,7,"POOL"],[319808,6,"DATACENTER"],[532810,11,"SURREAL"],
			[321974,13,"ARCHIVE"],[770103,5,"SAFE_FLOOR"],[770100,10,"BOSS_FLOOR"],
			[77603,3,"SUBMERGED"],[123436,12,"COMMERCIAL"],[775123,17,"MAINTENANCE"]]:
		state.global_seed=spec[0]
		game._load_floor(spec[1],spec[2],false,true)
		for i in range(4):
			await physics_frame
		var floor_node=game._current_scene
		var wall: Node = floor_node.nav_region.get_node("FloorWallCol")
		var traced := 0
		for child in wall.get_children():
			if child is CollisionShape3D and String(child.name).begins_with("StairFlankBacking"):
				traced += 1
		check(wall.find_children("FireDoorWallCut","MeshInstance3D",false,false).is_empty(),
			"no competing building wall mesh in the replaced wall cell")
		for stair in [floor_node.stairwell,floor_node.arrival_stair]:
			if not is_instance_valid(stair):
				continue
			check(not stair.door_open and stair._door_body.visible,"door leaf exists and starts closed")
			var leaf: Node3D=stair._door_body
			check(absf(stair.to_local(leaf.global_position).z-stairs.DOOR_TRACK_Z)<.004,"door leaf seats behind the frame")
			check(leaf.has_node("FrostedPane") and leaf.has_node("VestibuleFrostedPane"),
				"distinct hardware visible on both sides")
			for side: float in [-1.0,1.0]:
				var hit := ray(stair,Vector3(0,1.02,stairs.DOOR_TRACK_Z+side*1.24),Vector3(0,1.02,stairs.DOOR_TRACK_Z-side*1.24))
				check(not hit.is_empty() and hit.collider==leaf,"first solid surface at doorway is the same leaf from each side: "+str(spec))
			if stair.throat_depth>0.0:
				actual+=1
				var flanks: Array[Node]=[]
				for child in stair.get_children():
					if String(child.name).begins_with("StairPortalFace"):
						flanks.append(child)
				check(flanks.size()==2 and traced>=2 and stair.has_node("StairPortalLintel"),
					"annex owns the visible wall flanks and lintel")
				var along: float = stair.throat_depth*.65
				for side: float in [-1.0,1.0]:
					var hit := ray(stair,Vector3(0,1.3,along),Vector3(side*1.35,1.3,along))
					check(not hit.is_empty() and String(hit.collider.name).begins_with("StairEnclosureSide"),
						"walkable throat ends at the real annex shell, not a second building wall")
				for flank in flanks:
					var g:Node3D=flank
					var mesh: BoxMesh=g.get_child(1).mesh
					check(absf(g.position.z+mesh.size.z*.5)<.001, "facade ends where inside shell begins, no coplanar area")
			if spec[1]==1 and not capture_dir.is_empty():
				if stair.arrival_only:
					await photo(stair,"arrival-from-stair",Vector3(-.15,1.46,2.63))
					await photo(stair,"arrival-from-office",Vector3(.33,1.46,-2.47))
				else:
					var zone:=floor_node._exit_stair_plan.get("inside",Vector2i.ZERO) as Vector2i
					floor_node.reveal_room(floor_node.blueprint.get_room_at(zone.x,zone.y))
					await photo(stair,"exit-from-office",Vector3(.33,1.48,-2.47))
					await photo(stair,"exit-from-stair",Vector3(-.15,1.48,2.63))
	check(actual>=20,"enough physical exterior throats were exercised")
	print("STAIR VISIBILITY %d/%d; %d exterior throats" % [checks-failures,checks,actual])
	game.queue_free()
	var audio := root.get_node("AudioManager")
	for child in audio.get_children():
		if child.has_method("stop"):
			child.stop()
	await process_frame
	audio.queue_free()
	await process_frame
	await create_timer(.25,true).timeout
	quit(0 if failures==0 else 1)

func ray(stair: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var trace:=PhysicsRayQueryParameters3D.create(stair.to_global(from),stair.to_global(to),1,[game._player.get_rid()])
	return stair.get_world_3d().direct_space_state.intersect_ray(trace)

func photo(stair: Node3D, label: String, at: Vector3) -> void:
	var lens := Camera3D.new()
	game.add_child(lens)
	lens.position = stair.to_global(at)
	lens.look_at(stair.to_global(Vector3(0,1.45,stairs.DOOR_TRACK_Z)))
	lens.fov=63.0
	lens.near=.034
	lens.make_current()
	game._player.hide()
	for i in range(7):
		await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(capture_dir.path_join(label+".png"))==OK,"rendered "+label)
	game._camera_rig.get_camera().make_current()
	game._player.show()
	lens.queue_free()
	await process_frame
