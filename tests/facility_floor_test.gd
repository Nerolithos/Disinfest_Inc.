extends SceneTree
## Generation and actual native builders; ensure fixture recipe isn't only a label.
const LAYOUT := preload("res://src/pcg/FacilityLayout.gd")
const DRESS := preload("res://src/pcg/DreamRoomLayout.gd")
var checks := 0
var missed := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, msg: String) -> void:
	checks+=1
	if not ok:
		missed+=1
		if missed<14: printerr(msg)

func _run() -> void:
	# The shared score autoload is unrelated to geometry. Stop its playback
	# in this process so dummy audio doesn't carry an active MP3 at teardown.
	var music := root.get_node_or_null("AudioManager/OfficeScore/UnifiedBGM") as AudioStreamPlayer
	if music:
		music.stop()
		music.stream=null
	var totals: Dictionary = {}
	var featured: Dictionary = {}
	var natural: Dictionary = {"RESEARCH":0,"INTERROGATION":0}
	for theme: String in ["OFFICE","COMMERCIAL","POOL","SUBMERGED","RESEARCH","INTERROGATION"]:
		totals[theme]=0
		for i in 17:
			var bp:=FloorGenerator.generate_floor(5819+i,3+i%4,"1.0.0",theme)
			check(bp.theme_id==theme and bp.verification.bfs_ok and bp.verification.key_order_valid and bp.verification.spawn_safe, "illegal route " + theme)
			if theme in natural:
				var needed: Array = ["research_lab","isolation_suite","instrument_room"] if theme=="RESEARCH" else ["interrogation_room","morgue","observation_room"]
				for role in needed.slice(0,2 if bp.rooms.size()==4 else 3):
					var matches:=bp.rooms.filter(func(r:Dictionary)->bool: return r.room_type==role and not r.is_spawn and not r.is_exit)
					check(not matches.is_empty(),"missing signature "+theme+" / "+role)
					if not matches.is_empty():
						var room: Dictionary= matches[0]
						check(int(room.get("facility_fixtures",0))>=2,"room too sparse "+theme+" / "+role)
				for f in bp.furniture:
					if LAYOUT.SIZES.has(f.kind):
						totals[theme]+=1
			else:
				for f in bp.furniture:
					if f.kind!="load_column": continue
					totals[theme]+=1
					var room: Dictionary=bp.rooms[f.room_id]
					var cell:=bp.world_to_cell(f.pos)
					check(f.pos.is_equal_approx(bp.cell_to_world(cell)) and f.size.x==f.size.y and f.rot_y==0., "unaligned pillar")
					check(Rect2i(room.rect).grow(-1).has_point(cell) and not room.is_exit and room.room_type!="restroom","outer/wrong room pillar")
					var box:=DRESS.footprint(f.pos,f.size,f.rot_y)
					for other in bp.furniture:
						if other.room_id==f.room_id and other.kind!=f.kind and Vector3(other.pos).y<.25:
							check(not box.intersects(DRESS.footprint(other.pos,other.size,other.rot_y)), "pillar clips furniture")
					for d in bp.doors:
						check(Vector2(cell-d.cell).length()*bp.cell_size>1.6,"pillar blocks a doorway")
			if not featured.has(theme) or (theme=="SUBMERGED" and not featured[theme].furniture.any(func(f:Dictionary)->bool: return f.kind=="load_column")):
				featured[theme]=bp
		check(int(totals[theme])>2,"theme has no additions "+theme)
	for i in 100:
		var schedule:=FloorThemes.early_expedition_schedule(4325+i,"1.0.0")
		for theme in schedule:
			if natural.has(theme): natural[theme]+=1
	check(natural.RESEARCH>10 and natural.INTERROGATION>10,"new floor rotation not naturally reached")
	# Exercise rendering code with real ArrayMeshes and collapse/ceil-dependent collision.
	for theme in ["RESEARCH","INTERROGATION","SUBMERGED"]:
		var world: Node3D=load("res://src/pcg/FloorBuilder.gd").new()
		root.add_child(world)
		world.name="FacilityFloor"
		var player:=CharacterBody3D.new()
		root.add_child(player)
		world.build_from_blueprint(featured[theme],player,false)
		await process_frame
		if theme in natural:
			var visual_count:=0
			for n in world.get_children():
				if not n.has_meta("facility_kind"): continue
				visual_count+=1
				check(n.get_child_count()>0 and n.get_child(n.get_child_count()-1) is MeshInstance3D,"fixture lacks native geometry")
				var inst:=n.get_child(n.get_child_count()-1) as MeshInstance3D
				if inst: check(inst.mesh.get_surface_count()>=3,"fixture missing detailed finishes")
			check(visual_count>4 and world.has_node("FacilityWallPass"),"runtime props/wall pass absent")
		else:
			var ncol:=0
			for child in world.nav_region.get_children():
				if child.has_meta("support_column"):
					ncol+=1
					for shape in child.find_children("*","CollisionShape3D",false,false):
						check(is_equal_approx(shape.shape.size.y,featured[theme].ceiling_height),"pillar collider doesn't span submerged floor")
			check(ncol>=1,"floor missing physical support")
		world.queue_free()
		player.queue_free()
		await process_frame
	print("FACILITY & STRUCTURE %d/%d; 102 seeds by theme; instances=%s; natural=%s" % [checks-missed,checks,totals,natural])
	quit(0 if missed==0 else 1)
