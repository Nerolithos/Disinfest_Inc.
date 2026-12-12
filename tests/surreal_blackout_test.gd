extends SceneTree
const SHADE:=preload("res://shaders/surreal_decay.gdshader")
var checks:=0
var fails:=0
func _initialize()->void:
	run.call_deferred()
func check(ok:bool,reason:String)->void:
	checks+=1
	if not ok:
		fails+=1
		push_error(reason)
func run()->void:
	var g=(load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	current_scene=g
	g._on_start_new_game(77613,3)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	for n in 12:
		await physics_frame
		await process_frame
	var floor=g._current_scene
	var bp:FloorBlueprint=floor.blueprint
	check(bp.theme_id=="SURREAL","Use the actual title preset")
	var look=floor.surreal_blackout
	if look==null:
		check(false,"Missing blackout node")
		quit(1)
		return
	look.set_process(false)
	var walls:ShaderMaterial=floor.get_node("FloorNavigation/MM_Walls").material_override
	var ground:ShaderMaterial=floor.get_node("FloorNavigation/MM_Floor").material_override
	var roof:ShaderMaterial=floor.get_node("MM_Ceiling").material_override
	check(walls.shader==SHADE and ground.shader==SHADE and roof.shader==SHADE,"Concrete and ceramic use actual architectural surfaces")
	check(walls.get_shader_parameter("surface_kind")==0 and ground.get_shader_parameter("surface_kind")==2 and roof.get_shader_parameter("surface_kind")==1,"No old lit optics or marble material survives on architecture")
	var env:WorldEnvironment=floor.find_children("*","WorldEnvironment",false,false)[0]
	var sun:DirectionalLight3D=floor.find_children("*","DirectionalLight3D",false,false)[0]
	check(env.environment.ambient_light_energy<.025 and sun.light_energy==0.0 and floor.floor_lights.is_empty(),"No ambient wash, sunlight or permanently operating overhead fixtures")
	check(look.lamps.size()>=1 and look.lamps.size()<=2 and look.failures.size()>=3,"Only a small subset of dead fixtures can spark")
	check(look.find_children("ExposedRebarVoid*","Node3D",false,false).size()>=2,"Actual multi-mesh spalled concrete shells with metal")
	check(look.find_children("*","CollisionObject3D",true,false).is_empty(),"Effects introduce no room collider")
	for lamp in look.lamps: lamp.next=look.clock+1.0
	look.tick_faults(.5)
	check(not look.lamps[0].shower.visible and look.lamps[0].light.light_energy==0.0,"Default fixture wholly dead")
	look.tick_faults(.51)
	check(look.lamps[0].shower.visible and look.lamps[0].light.light_energy>0.0 and look.lamps[0].light.omni_range<2.3,"Momentary local fault and visible falling sparks")
	look.tick_faults(1.0)
	check(not look.lamps[0].shower.visible and look.lamps[0].light.light_energy==0.0,"Local fault shuts down again")
	var puzzle:Node=floor.get_node("DreamEcology_SURREAL/AnomalousOptics")
	for lamp in puzzle.lights: check(lamp.light_energy==0.0,"Phase console is dark until lit by the torch")
	var goal:=bp.cell_to_world(bp.exit_cell,.04)
	var route:=NavigationServer3D.map_get_path(floor.nav_region.get_navigation_map(),floor.spawn_position,goal,true)
	check(route.size()>1 and route[-1].distance_to(goal)<1.65,"Original route and doors remain")
	check(not floor.stairwell.door_open,"Original lock is still closed")
	g.queue_free()
	await process_frame
	for a in root.get_node("AudioManager").get_children():
		if a.has_method("stop"): a.stop()
	await create_timer(.18,true).timeout
	print("SURREAL BLACKOUT %d/%d | real preview seed, dead fixtures, ephemeral sparks, tile floor, rebar geometry, original route" %[checks-fails,checks])
	quit(0 if fails==0 else 1)
