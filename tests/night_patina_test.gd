extends SceneTree
## Run with an isolated project name. No run loads, saves, screenshots or input.
## 100 layouts per window-compatible floor, then actual Main with all themes.
const SEED:=20261210
const SHOTS:={"OFFICE":1,"POOL":2,"SURREAL":3,"DATACENTER":4,"SAFE_FLOOR":5,
	"GREENHOUSE":6,"COMMERCIAL":7,"ARCHIVE":8,"MAINTENANCE":9,"BOSS_FLOOR":10,"SUBMERGED":11}
var art: GDScript
var history: GDScript
var view: GDScript
var checks:=0
var failures:=0

func _initialize() -> void:
	_trial.call_deferred()

func check(condition: bool, why: String) -> void:
	checks+=1
	if not condition:
		failures+=1
		if failures<16: push_error(why)

func _trial() -> void:
	seed(SEED)
	AudioServer.set_bus_mute(0,true)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var game:=current_scene
	root.set_disable_input(true)
	art=load("res://src/rendering/DreamThemeArt.gd")
	history=load("res://src/rendering/NightPatina.gd")
	view=load("res://src/rendering/NightFrontage.gd")
	for theme in ["OFFICE","COMMERCIAL","SAFE_FLOOR"]:
		_sweep(theme)
	game.call("_on_start_new_game",SEED,0)
	var models:={}
	var masks:={}
	var glazed_count:=0
	for theme in SHOTS:
		game.call("_load_floor",SHOTS[theme],theme)
		for i in 2: await physics_frame
		var floor_node:Node3D=game.get("_current_scene")
		var bp:FloorBlueprint=floor_node.get("blueprint")
		var suite:=floor_node.get_node("DreamEcology_"+theme)
		check(bp.verification.key_order_valid and bp.verification.bfs_ok,theme+": routes/keys")
		var glass:=suite.find_children("WorkingLate_*","Node3D",true,false)
		check(glass.size()<=view.LIMIT,theme+": window cap")
		if theme not in ["OFFICE","COMMERCIAL","SAFE_FLOOR"]:
			check(glass.is_empty(),theme+": windows forbidden")
		for g in glass:
			glazed_count+=1
			var spill:SpotLight3D=g.get_node("ColdFrontage")
			check(spill.distance_fade_enabled and not spill.shadow_enabled and spill.spot_range<=4.15+.001,"Light budget")
			check(g.get_node("LastTrainHome").mesh.material.shader==view.VIEW,"Opaque parallax rather than a hole")
			check(g.find_children("*","CollisionObject3D",true,false).is_empty(),"No window obstacles")
			check(g in floor_node.get("_dream_overhead"),"Tactical cutaway owns the entire opening")
		for node in suite.get_children():
			if node.name!="DeskVeneer" and not str(node.name).begins_with("Patina_"):
				continue
			var arrays: Array=node.mesh.surface_get_arrays(0)
			var positions:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var channels:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
			for j in range(0,positions.size(),4):
				var kind:=roundi(channels[j].x)
				masks[kind]=masks.get(kind,0)+1
				if kind==4:
					var p:=(positions[j]+positions[j+2])*.5
					var supported:=false
					for desk in floor_node.get("_placement_tops"):
						var inv:=Transform3D(desk.frame).affine_inverse()
						var world:=Transform3D(desk.frame).origin
						if world.distance_to(p)>1.1 or absf(p.y-float(desk.height)-.0016)>.001:
							continue
						var ok:=true
						for i in 4:
							var pt:=inv*positions[j+i]
							var r:AABB=desk.bounds
							if pt.x<r.position.x or pt.x>r.end.x or pt.z<r.position.z or pt.z>r.end.z:
								ok=false
						supported=supported or ok
					check(supported,"Every nick lies on a registered tabletop")
		for variant in ["ColdDrinks","ListeningStation","CorrespondenceIndex"]:
			for detail in floor_node.find_children(variant,"MeshInstance3D",true,false):
				check(not detail.get_parent().get_node("Model").visible,"One visible design per hull")
				var box:AABB=detail.transform*detail.mesh.get_aabb()
				var extent:Vector3=detail.get_meta("original_extent")
				check(absf(box.position.y)<.001 and box.end.y<extent.y+.002 and box.size.x<=extent.x+.002 and box.size.z<=extent.z+.002,
					variant+": no penetration past replaced asset "+str(box)+" vs "+str(extent))
				models[variant]=models.get(variant,0)+1
		floor_node.call("update_fog_of_war",floor_node.get("spawn_position"),true)
		check(glass.all(func(g): return not g.visible),"No floating windows in cutaway")
		floor_node.call("update_fog_of_war",floor_node.get("spawn_position"),false)
		check(glass.all(func(g): return g.visible),"Return to shoulder view")
	check(models.size()>=2 and glazed_count>0 and masks.has(4) and masks.has(0),"Representative floor sweep")
	print("MAIN designs=",models," masks=",masks," windows=",glazed_count)
	game.queue_free()
	await process_frame
	for channel in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for voice in root.get_node("AudioManager").find_children("*",channel,true,false):
			voice.stop()
			voice.stream=null
	for i in 14:
		OS.delay_msec(12)
		await process_frame
	print("NIGHT PATINA %d/%d" % [checks-failures,checks])
	quit(0 if failures==0 else 1)

func _sweep(theme: String) -> void:
	var spans:={}
	var coverage:=0
	var planner: GDScript=load("res://src/pcg/FloorBuilder.gd")
	var generate: GDScript=load("res://src/pcg/FloorGenerator.gd")
	for i in 100:
		var bp: FloorBlueprint=generate.generate_floor(SEED+i*109,SHOTS[theme],"1.0.0",theme)
		var structure:=planner.new() as Node3D
		structure.set("blueprint",bp)
		structure.call("_plan_stairs",true)
		var stairs:Array[Vector2i]=structure.call("_placement_wall_exclusions")
		structure.free()
		var seen:=false
		check(bp.verification.key_order_valid and bp.verification.bfs_ok,"Seed "+str(bp.global_seed)+" route")
		var frozen:=hash([bp.rooms,bp.cells,bp.furniture,bp.interactables,bp.items,bp.doors])
		for room in bp.rooms:
			var walls:Array[Dictionary]=art._wall_positions(bp,room.rect,stairs)
			var free:Array[int]=history.available(bp,room,walls)
			var span:Array[int]=view.select_run(bp,room,walls,free)
			check(span==view.select_run(bp,room,walls,free),"Unstable wall selection")
			if span.is_empty():
				continue
			seen=true
			spans[span.size()]=spans.get(span.size(),0)+1
			check(span.size()<=3 and not room.is_exit and not room.get("service_kitchen",false),"Invalid facade room or size")
			var first:=walls[span[0]]
			var b:=Basis(Vector3.UP,float(first.yaw))
			for j in span.size():
				var target:=walls[span[j]]
				var p:Vector3=target.at
				var outer:=bp.world_to_cell(p-b.z*.22)
				check(outer not in stairs and bp.get_cell(outer.x,outer.y)==FloorBlueprint.CellType.WALL,"Stair or opening")
				check(p.distance_to(first.at+b.x*bp.cell_size*j)<.002 and is_equal_approx(target.yaw,first.yaw),"Gapped casement")
				for depth in range(1,maxi(bp.grid_h,bp.grid_w)+1):
					var cell:=bp.world_to_cell(p-b.z*(depth+.5)*bp.cell_size)
					if not bp.in_bounds(cell.x,cell.y):
						break
					check(not bp.is_walkable(cell.x,cell.y),"Looking through an interior bay")
				for depth in [.5,1.5]:
					var inside:=bp.world_to_cell(p+b.z*float(depth)*bp.cell_size)
					check(bp.is_walkable(inside.x,inside.y) and bp.get_room_at(inside.x,inside.y)==room.id,"Floor spill leaves the room")
		if seen: coverage+=1
		check(frozen==hash([bp.rooms,bp.cells,bp.furniture,bp.interactables,bp.items,bp.doors]),"Planner modified gameplay data")
	check(coverage>75,theme+" visibility too rare")
	print("PLANS ",theme," eligible floors=",coverage,"/100 contiguous spans=",spans)

