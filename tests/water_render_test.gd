extends SceneTree
## F5 scene material/wake checks. Optional native snapshots and warm render timing.
var checks:=0
var errors:=0
var app
var player
var out_dir:=""
func _initialize()->void: run.call_deferred()
func expect(v:bool,k:String)->void:
	checks+=1
	if not v:errors+=1;printerr("FAIL ",k)
func frames(n:int)->void:
	for i in n:await process_frame
func photo(name:String)->void:
	if out_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await frames(4)
	await RenderingServer.frame_post_draw
	print("WATER_FX_SCREEN ",root.get_texture().get_image().save_png(out_dir.path_join(name+".png"))," ",name)
func timings(title:String)->float:
	if out_dir.is_empty() or DisplayServer.get_name()=="headless":return 0.0
	var series:Array[float]=[]
	await frames(20)
	for i in 75:
		await RenderingServer.frame_post_draw
		var at:=Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		series.append((Time.get_ticks_usec()-at)*.001)
	series.sort()
	print("WATER_FX_TIMING ",title," median_ms=",snappedf(series[series.size()/2],.01)," p90_ms=",snappedf(series[int(series.size()*.9)],.01))
	return series[series.size()/2]
func run()->void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--water-fx-dir=/tmp/"):
			out_dir=a.trim_prefix("--water-fx-dir=")
			DirAccess.make_dir_recursive_absolute(out_dir)
	var audio:=root.get_node("AudioManager")
	for folder in ["ambient","sfx","footsteps"]:
		var dir:="res://assets/audio/"+str(folder)
		for name in DirAccess.get_files_at(dir):
			if name.ends_with(".wav"):audio._sfx_cache[dir+"/"+name]=null
	app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(app);current_scene=app
	await frames(4)
	app._on_start_new_game(77603,0)
	app._load_floor(4,"POOL")
	await frames(4)
	player=app._player
	player.set_physics_process(false)
	var pool=app._current_scene
	var blueprint:FloorBlueprint=app._current_blueprint
	var manager=app._anomaly_mgr
	manager.set_process(false)
	var pool_sheet:=pool.get_node_or_null("MM_Water") as MultiMeshInstance3D
	expect(is_instance_valid(pool_sheet) and pool.water_materials.size()==1,"pool has existing instanced shallow water")
	if not is_instance_valid(pool_sheet):quit(1);return
	var mm:=pool_sheet.multimesh
	var rims:=0
	var interior:=0
	for i in mm.instance_count:
		var bits:=mm.get_instance_custom_data(i)
		if bits.r+bits.g+bits.b+bits.a==0.0:interior+=1
		else:rims+=1
	if DisplayServer.get_name()=="headless":
		# DummyRenderer exposes setup flags but has no readable instance buffer.
		expect(mm.use_custom_data,"shallow pool configures per-tile side channels")
	else:
		expect(interior>0 and rims>0,"pool rim channels do not stamp seams on interior tiles")
	var grid:Array[Vector2i]=[]
	for z in blueprint.grid_h:
		for x in blueprint.grid_w:
			if blueprint.get_cell(x,z)==FloorBlueprint.CellType.WATER:
				grid.append(Vector2i(x,z))
	expect(not grid.is_empty(),"seeded genuine pool tile")
	if grid.is_empty():quit(1);return
	var water_cell:=grid[0]
	var best_score:=-1
	for cell in grid:
		var score:=0
		for dy in range(-2,3):
			for dx in range(-2,3):
				var v=blueprint.get_cell(cell.x+dx,cell.y+dy)
				if v==FloorBlueprint.CellType.WATER:score+=2
				if v==FloorBlueprint.CellType.WALL or v==FloorBlueprint.CellType.VOID:score-=1
		if score>best_score:
			water_cell=cell;best_score=score
	var water_center:=blueprint.cell_to_world(water_cell)
	expect(manager._standing_in_pool(water_center) and not manager._standing_in_pool(water_center+Vector3.UP*1.1),"foot ripples only accept shallow water contact")
	manager.spawn_water_ripple(water_center)
	manager._process(.59)
	var ring_data:PackedVector4Array=pool.water_materials[0].get_shader_parameter("ripples")
	expect(ring_data.size()==8 and ring_data[0].w>.58,"GPU material sees updated real ripple")
	var inspect:=Camera3D.new();app.add_child(inspect)
	inspect.fov=61.0;inspect.near=.05
	inspect.global_position=water_center+Vector3(1.4,2.6,3.0)
	inspect.look_at(water_center+Vector3(-.1,.05,-.70))
	inspect.make_current()
	player.global_position=water_center+Vector3(-1.0,.04,-.8)
	app._ui.hide_dialogue()
	await photo("01_shallow_depth_and_contact")
	await timings("shallow")
	pool_sheet.hide()
	await timings("same_view_without_shallow")
	pool_sheet.show()
	app._load_floor(3,"SUBMERGED")
	await frames(6)
	var flood=app._current_scene.submerged_field
	expect(app._current_scene.water_materials.is_empty() and manager._shallow_blueprint==null,"flood and shallow use separate renderer feeds")
	expect(manager._ripples[0].w<0.0,"transition clears shallow ripple buffer")
	expect(flood.get_node_or_null("ProjectedWaterCaustics")!=null and flood.get_node_or_null("MovingWaterline")!=null,"flood floor and waterline each render through one MultiMesh")
	flood._mark_water(app._current_blueprint.cell_to_world(app._current_blueprint.spawn_cell))
	flood._tick_surface(.38)
	var wake:PackedVector4Array=flood.surface_material.get_shader_parameter("ripples")
	expect(wake.size()==8 and wake[0].w>.38,"surface ripple fed by real flooding controller")
	# Locate the inspection lens at an actual tall room with water below its roof.
	var well:Vector3=app._current_blueprint.cell_to_world(app._current_blueprint.spawn_cell)
	inspect.global_position=well+Vector3(1.6,1.19,4.8)
	inspect.look_at(well+Vector3(0,1.46,-1.5))
	inspect.make_current()
	player.global_position=well+Vector3(.8,.12,1.15)
	app._ui.hide_dialogue()
	flood.update_effects(16.2,20.0,true,true,inspect)
	for i in 30:flood.update_effects(16.2,20.0,true,true,inspect)
	await photo("02_flood_waterline_and_bed")
	await timings("flood")
	flood.get_node("ProjectedWaterCaustics").hide()
	flood.get_node("MovingWaterline").hide()
	flood.screen.hide()
	await timings("same_view_without_flood_water")
	app._load_floor(4,"OFFICE")
	await frames(5)
	expect(app._current_scene.water_materials.is_empty(),"dry office allocates no water material")
	print("WATER_FX ",checks-errors,"/",checks)
	app.queue_free();await process_frame
	quit(1 if errors else 0)
