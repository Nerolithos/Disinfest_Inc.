extends RefCounted
## Art beats for the procedural ecologies. Decorative trim never adds collision.
const PATINA := preload("res://src/rendering/NightPatina.gd")
const NIGHT := preload("res://src/rendering/NightShiftEcologies.gd")
const VELDT := preload("res://shaders/night_meadow_soil.gdshader")
const WIND := preload("res://shaders/night_meadow.gdshader")
const FIXTURES := preload("res://src/rendering/AfterHoursFixtures.gd")
const PROPS := preload("res://src/rendering/OfficePropLibrary.gd")
const SETPIECE := preload("res://src/rendering/DreamFloorSetpiece.gd")
const SCREEN_SHADER := preload("res://shaders/meadow_broadcast.gdshader")
const MEADOW_PATH := "res://assets/textures/dream_themes/meadow_broadcast.jpg"
# Muted tags echo actual destinations, never a hidden key or enemy location.
const OFFICE_LOCATIONS := {
	"cubicle_bullpen": ["OPERATIONS", Color("#79a399"), "END OF SHIFT / 09:17"],
	"executive_office": ["DIRECTOR", Color("#ba8f68"), "CORRESPONDENCE / INTERNAL"],
	"conference_room": ["CONFERENCE", Color("#929ebc"), "NEXT MEETING / PENDING"],
	"pantry": ["BREAK ROOM", Color("#c0a77c"), "PLEASE SWITCH OFF THE LIGHT"],
	"restroom": ["RESTROOM", Color("#99bab0"), "FACILITIES"],
	"stairwell": ["STAIR ACCESS", Color("#95bca5"), "AUTHORIZED PERSONNEL"],
}
const SIGNS := {
	"OFFICE": ["ADMINISTRATION / 09:17", "PLEASE REMAIN AT YOUR DESK"],
	"ARCHIVE": ["RECORDS / B-000", "RETURN TO ORIGINAL ORDER"],
	"DATACENTER": ["COOLING SERVICE", "HUMAN TEMPERATURE UNAUTHORIZED"],
	"COMMERCIAL": ["THE LATE LUNCH", "SERVICE WILL RESUME AT NOON"],
	"POOL": ["THERAPY POOL", "LANE 00 / PLEASE WALK"],
	"GREENHOUSE": ["CONSERVATORY  06:51", "EXTERIOR CONDITIONS ARE SIMULATED"],
	"MAINTENANCE": ["MECHANICAL ACCESS", "THE NOISE IS NORMAL"],
	"SURREAL": ["THIS SIDE UP", "YOU ARE STILL IN YOUR OFFICE"],
	"SAFE_FLOOR": ["REST STATION", "THE LIGHT STAYS ON"],
	"BOSS_FLOOR": ["CENTRAL AUDIT", "NO WITNESS REQUIRED"]
}
const TINTS := {
	"OFFICE": Color(0.66, 0.63, 0.54), "ARCHIVE": Color(0.62, 0.49, 0.34),
	"DATACENTER": Color(0.35, 0.58, 0.63), "COMMERCIAL": Color(0.65, 0.48, 0.51),
	"POOL": Color(0.38, 0.62, 0.65), "GREENHOUSE": Color(0.55, 0.65, 0.42),
	"MAINTENANCE": Color(0.66, 0.51, 0.33), "SURREAL": Color(0.53, 0.45, 0.60),
	"SAFE_FLOOR": Color(0.66, 0.64, 0.45), "BOSS_FLOOR": Color(0.58, 0.40, 0.43),
}

static func populate(floor: Node3D, bp: FloorBlueprint, reserved_walls: Array[Vector2i] = [], player: Node3D = null) -> Array[Node3D]:
	var overhead: Array[Node3D] = []
	if bp.theme_id == "GREENHOUSE":
		_meadow_verges(floor,bp.cell_size)
	var suite := Node3D.new()
	suite.name = "DreamEcology_" + bp.theme_id
	FIXTURES.dress_models(floor,bp)
	floor.add_child(suite)
	var histories := PATINA.new()
	histories.dress_surfaces(floor,suite,bp)
	var data: Array = SIGNS.get(bp.theme_id, SIGNS["OFFICE"])
	var tint: Color = TINTS.get(bp.theme_id, TINTS["OFFICE"])
	var metal := _finish(Color(0.14, 0.15, 0.15), 0.71)
	var count := 0
	var puzzle_rooms: Array[Dictionary] = []
	for room in bp.rooms:
		var rd: Rect2i = room["rect"]
		var center := bp.cell_to_world(room["center"])
		var walls := _wall_positions(bp, rd, reserved_walls)
		if walls.is_empty():
			continue
		if room["is_spawn"]:
			var plate := walls[-1] if SETPIECE.supports(bp.theme_id) else walls[0]
			_sign(suite, plate["at"], plate["yaw"], str(data[0]), str(data[1]), tint,2.07,bp.theme_id=="SURREAL")
		if bp.theme_id == "OFFICE" and not room["is_spawn"]:
			_office_room_marker(suite, bp, room, walls)
		if bp.theme_id == "BOSS_FLOOR" and room.room_type == "boss_arena":
			FIXTURES.audit_columns(suite,bp,walls)
		if room["is_exit"]:
			continue
		if room.get("service_kitchen", false):
			preload("res://src/rendering/ServiceKitchen.gd").dress(suite, bp, room, walls, overhead)
			continue
		if SETPIECE.supports(bp.theme_id) and room["room_type"] != "restroom":
			var entry := {"id": room["id"], "walls": walls}
			if room["is_spawn"]: puzzle_rooms.push_front(entry)
			else: puzzle_rooms.append(entry)
		if room["room_type"] == "restroom":
			_restroom_tile(suite, bp, walls)
			continue
		histories.dress_room(suite,bp,room,walls,overhead)
		if bp.theme_id == "COMMERCIAL" and room.room_type == "cafeteria":
			NIGHT.canteen(suite,bp,room,walls,overhead)
		else:
			FIXTURES.dress_walls(suite, bp, room, walls)
		if bp.theme_id == "SAFE_FLOOR" and room.room_type == "supply_warehouse":
			NIGHT.warehouse(suite,bp,room,walls,overhead)
		_small_story_props(suite, bp, room, walls)
		match bp.theme_id:
			"GREENHOUSE":
				if bp.ceiling_height >= 3.6:
					_broadcast_room(suite, bp, room, walls, tint)
					count += 1
			"DATACENTER":
				_wall_bus(suite, walls, bp, tint, metal, bp.ceiling_height - 0.56, true)
				for wall in walls.slice(2, 8):
					var led_at: Vector3 = wall["at"]
					led_at.y = 1.93
					_box(suite, led_at, Vector3(0.070, 0.10, 0.036), float(wall["yaw"]), _glow(tint, 0.22))
			"ARCHIVE":
				_wall_bus(suite, walls, bp, tint, metal, 1.42, false)
				if not room["is_spawn"]:
					_sign(suite, walls[0]["at"], walls[0]["yaw"], "ACCESSION " + ("%04d" % int(room["id"])),
						"FILE UNDER YESTERDAY", tint)
			"COMMERCIAL":
				_wall_bus(suite, walls, bp, tint, metal, 1.08, false)
				if not room["is_spawn"] and int(room["id"]) % 2 == 1:
					_sign(suite, walls[0]["at"], walls[0]["yaw"], "LUNCH / 12:00", "ALWAYS OPEN / NO SERVICE", tint)
			"POOL":
				_wall_bus(suite, walls, bp, tint, metal, 0.73, false)
				if not room["is_spawn"]:
					_sign(suite, walls[0]["at"], walls[0]["yaw"], "DEPTH  0.0 m", "THE FLOOR IS BELOW THE WATER", tint)
			"MAINTENANCE":
				_wall_bus(suite, walls, bp, tint, metal, bp.ceiling_height - 0.46, true)
			"SURREAL":
				var prop := PROPS.instantiate("chair", Vector2(0.67, 0.54), 1.02)
				if prop:
					prop.name = "CeilingSeating"
					prop.position = center + Vector3(-1.6, bp.ceiling_height - 0.09, 1.45)
					prop.rotation = Vector3(0, float(room["id"]) * 0.48, PI)
					suite.add_child(prop)
					overhead.append(prop)
			"SAFE_FLOOR":
				_wall_bus(suite, walls, bp, tint, metal, 0.92, false)
			"BOSS_FLOOR":
				if not room["is_spawn"]:
					_wall_bus(suite, walls, bp, tint, metal, 1.78, true)
			"OFFICE":
				_wall_bus(suite, walls, bp, tint, metal, 0.91, false)
				if str(room["room_type"]) in ["cubicle_bullpen", "executive_office", "conference_room"]:
					_office_partition(suite, walls, room)
			_:
				_wall_bus(suite, walls, bp, tint, metal, 0.91, false)
	# Ensure one broadcast room exists even for tiny/special generated layouts.
	if bp.theme_id == "GREENHOUSE" and count == 0 and not bp.rooms.is_empty():
		var rr: Dictionary = bp.rooms[0]
		_broadcast_room(suite, bp, rr, _wall_positions(bp, rr["rect"], reserved_walls), tint)
	if bp.theme_id == "OFFICE":
		_office_door_markers(suite, bp)
	if not puzzle_rooms.is_empty() and is_instance_valid(player):
		var vignette := SETPIECE.new()
		vignette.name = "AnomalousOptics" if bp.theme_id == "SURREAL" else "LogisticsDispatch"
		suite.add_child(vignette)
		vignette.build(bp,puzzle_rooms,player)
	return overhead


static func _restroom_tile(parent: Node3D, bp: FloorBlueprint, walls: Array[Dictionary]) -> void:
	# A muted, lighter glazed wainscot marks the wet area. Stay flush with the
	# original wall and leave the real door openings and navigation untouched.
	var wash := CelMaterialFactory.make_arch_material("pool_tile", Color("#b9c4bb"),
		Color(0.32, 0.37, 0.39), Vector2(1.07, 1.07), false)
	var cap := _finish(Color("#7b8d84"), .54)
	for piece in walls:
		var yaw: float = piece.yaw
		var at: Vector3 = piece.at
		var normal := Vector3(sin(yaw), 0, cos(yaw))
		_box(parent, at + Vector3.UP * .70 + normal * .003, Vector3(bp.cell_size+.003, 1.40, .019), yaw, wash)
		_box(parent, at + Vector3.UP * 1.42 + normal * .012, Vector3(bp.cell_size+.004, .041, .033), yaw, cap)


static func _office_context(room: Dictionary) -> Array:
	if room["is_exit"]:
		return OFFICE_LOCATIONS["stairwell"]
	return OFFICE_LOCATIONS.get(room["room_type"], ["ADMINISTRATION", Color("#aaa99a"), "INTERNAL USE ONLY"])


static func _office_marker(parent: Node3D, at: Vector3, yaw: float, title: String, tag: String, accent: Color, width: float, thin: bool) -> void:
	var badge := Node3D.new()
	badge.name = "OfficeDoorMarker" if thin else "OfficeRoomMarker"
	badge.position = at
	badge.rotation.y = yaw
	parent.add_child(badge)
	var height := .24 if thin else .36
	_box(badge, Vector3.ZERO, Vector3(width, height, .038), 0, _finish(Color("#242c2a"),.75))
	_box(badge, Vector3(-width*.5+.06,0,.026), Vector3(.032,height-.045,.013), 0, _glow(accent,.3))
	var title_label := _office_label(badge,title,Vector3(.035,.031,.028),.0046 if thin else .0048,26,Color("#edf1db"))
	title_label.outline_size=2
	_office_label(badge,tag,Vector3(.035,-.057,.029),.0032 if thin else .00355,22,accent.lightened(.18))


static func _office_room_marker(parent: Node3D, bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary]) -> void:
	var info := _office_context(room)
	var anchor := walls[0]
	# Choose the adjacent wall nearest the real entry where possible. Door and
	# stair wall cells are already excluded by the architecture's wall list.
	var rid := int(room["id"])
	var best := INF
	for door in bp.doors:
		if door["room_a"] != rid and door["room_b"] != rid:
			continue
		var door_pos := bp.cell_to_world(door["cell"])
		for wall in walls:
			var at: Vector3 = wall["at"]
			var d := at.distance_squared_to(door_pos)
			if d < best:
				best=d
				anchor=wall
	var yaw: float=anchor["yaw"]
	var at: Vector3=anchor["at"]+Vector3(sin(yaw),0,cos(yaw))*.028+Vector3.UP*2.14
	_office_marker(parent,at,yaw,str(info[0]),"%s  /  %02d" % [bp.displayed_floor_label,rid+1],info[1],1.54,false)
	parent.get_child(-1).set_meta("room_id",rid)


static func _office_door_markers(parent: Node3D, bp: FloorBlueprint) -> void:
	for door in bp.doors:
		if not str(door.locked_key_id).is_empty():
			continue # The stair-access portal carries its own two-sided EXIT box.
		var tile: Vector2i=door["cell"]
		var along := Vector2i.DOWN if door["horizontal"] else Vector2i.RIGHT
		# Corridor-facing signs only. Not a directional guess at an invisible
		# point: the neighbouring walkable grid must be this actual room.
		for side: int in [-1,1]:
			var inner:=tile+along*side
			var outer:=tile-along*side
			if not bp.is_walkable(outer.x,outer.y): continue
			var rid:=bp.get_room_at(inner.x,inner.y)
			if rid<0 or rid>=bp.rooms.size() or bp.get_room_at(outer.x,outer.y)>=0: continue
			var room:=bp.rooms[rid]
			if int(room["id"])!=rid or not (Rect2i(room["rect"]).has_point(inner)): continue
			var data := _office_context(room)
			var normal := -Vector3(along.x,0,along.y)*float(side)
			var door_pos:=bp.cell_to_world(tile,bp.ceiling_height-.40) + normal*.16
			_office_marker(parent,door_pos,atan2(normal.x,normal.z),str(data[0]),"%02d / %s"%[rid+1,bp.displayed_floor_label],data[1],1.57,true)
			parent.get_child(-1).set_meta("door_cell",tile)


static func _office_label(parent: Node3D, value: String, at: Vector3, px: float, size: int, ink: Color) -> Label3D:
	var label := Label3D.new()
	label.text=value
	label.pixel_size=px
	label.font_size=size
	label.outline_size=0
	label.modulate=ink
	label.shaded=false
	label.position=at
	parent.add_child(label)
	return label


static func _office_partition(parent: Node3D, walls: Array[Dictionary], room: Dictionary) -> void:
	# Back wall of each office gets one distinctive administrative artifact, not
	# repeated identical panels. Body is mounted on an existing solid cell.
	var rid := int(room["id"])
	var info := _office_context(room)
	var accent: Color = info[1]
	var slot := walls[mini(walls.size()-1,walls.size()*2/3)]
	var yaw: float = slot["yaw"]
	var normal := Vector3(sin(yaw),0,cos(yaw))
	var center: Vector3 = slot["at"] + normal*.055 + Vector3.UP*1.62
	var board := Node3D.new()
	board.name="DepartmentNoticeBoard"
	board.position=center
	board.rotation.y=yaw
	board.set_meta("room_id",rid)
	parent.add_child(board)
	var wood:=CelMaterialFactory.make_arch_material("wood_walnut",Color("#877765"),Color("#42352c"),Vector2(.62,.60),false)
	var felt:=CelMaterialFactory.make_arch_material("office_carpet",accent.darkened(.36),Color("#39463d"),Vector2(.59,.66),false)
	var enamel:=_finish(Color("#d5cdb0"),.83)
	var clip:=_finish(Color("#6e7470"),.61)
	var paper_ink:=Color("#403e37")
	_box(board,Vector3.ZERO,Vector3(1.74,1.02,.077),0,wood)
	_box(board,Vector3(0,0,.043),Vector3(1.65,.93,.026),0,felt)
	_box(board,Vector3(0,.325,.062),Vector3(1.44,.22,.015),0,_finish(Color("#313e3c"),.74))
	_office_label(board,str(info[2]),Vector3(0,.326,.074),.0047,22,accent.lightened(.30))
	var notes := ["SHIFT RECORD","ALL STAFF","08:57 — 09:17"]
	if room["room_type"]=="conference_room":
		notes=["ROLL CALL","MINUTES","NO SHOW"]
	elif room["room_type"]=="executive_office":
		notes=["SIGN OFF","DO NOT FILE","RETURN / 09:17"]
	for i in 3:
		var x := -0.49 + float(i)*.48
		var y := -.12 + sin(float(rid + 3*i))*.025
		_box(board,Vector3(x,y,.066),Vector3(.32,.45,.015),0,enamel)
		_box(board,Vector3(x,y+.202,.083),Vector3(.057,.045,.018),0,clip)
		_office_label(board,notes[i],Vector3(x,y+.112,.079),.00226,18,paper_ink)
		for line in 3:
			_box(board,Vector3(x-.009,y-.010-float(line)*.054,.078),
				Vector3(.23-float((i+line)%3)*.036,.009,.002),0,clip)
	# Warm, restrained lamp accent. No shadow map, no extra physics, no effect on
	# room visibility or navigation. Mount is an existing credited CC0 model.
	_extra(board,"industrial_sconce",Vector3(0,.61,.028),0,Vector2(.31,.18),.27)
	var pool := OmniLight3D.new()
	pool.name="NoticeLamp"
	pool.position=Vector3(0,.54,.19)
	pool.omni_range=2.2
	pool.omni_attenuation=1.8
	pool.light_color=Color("#e8cfa6")
	pool.light_energy=.45
	pool.shadow_enabled=false
	board.add_child(pool)


static func _small_story_props(parent: Node3D, bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary]) -> void:
	var id := int(room["id"])
	var kind := str(room["room_type"])
	if not walls.is_empty():
		var wall: Dictionary = walls[mini(walls.size() - 1, 2)]
		var p: Vector3 = wall["at"]
		var yaw: float = wall["yaw"]
		var normal := Vector3(sin(yaw), 0.0, cos(yaw))
		if kind == "locker_room":
			_extra(parent, "hand_dryer", p + normal * 0.032 + Vector3.UP * 1.10, yaw, Vector2(0.30, 0.15), 0.29)
		elif bp.theme_id in ["OFFICE", "COMMERCIAL", "SAFE_FLOOR"]:
			_extra(parent, "wall_clock", p - normal * 0.020 + Vector3.UP * minf(2.18, bp.ceiling_height - 0.54), yaw, Vector2(0.32, 0.075), 0.33)
		elif bp.theme_id in ["MAINTENANCE", "DATACENTER"]:
			_extra(parent, "control_switches", p + normal * 0.021 + Vector3.UP * 1.3, yaw, Vector2(0.42, 0.13), 0.39)
		elif bp.theme_id == "GREENHOUSE" and not room["is_spawn"]:
			var pt := bp.cell_to_world(room["center"]) + Vector3(-2.2, 0.03, -1.8)
			_extra(parent, "plant_broadleaf", pt, 0.20, Vector2(0.71, 0.72), 0.84)
	var staged := 0
	for f in bp.furniture:
		if int(f["room_id"]) != id or str(f["kind"]) not in ["office_desk", "conference_table"]:
			continue
		if kind == "cafeteria" and f.get("asset_id", "") == "conference_table":
			continue
		if float(f.get("height", 0.78)) < 0.58 or str(f.get("asset_id", "")) in ["hotel_bed", "planter_box", "coffee_table"]:
			continue
		var at: Vector3 = f["pos"]
		if at.y > 0.02:
			continue
		var model := "office_notepads" if staged % 2 == 0 else "office_book"
		if bp.theme_id == "DATACENTER":
			model = "circuit_board" if staged % 2 == 0 else "office_notepads"
		elif bp.theme_id == "GREENHOUSE":
			model = "plant_leafy"
		var offset := Vector3(0.40, 0, -0.10).rotated(Vector3.UP, float(f["rot_y"]))
		at += offset
		var floor := parent.get_parent()
		if not floor.has_method("_placement_surface_at"):
			continue
		var support: Dictionary = floor.call("_placement_surface_at",at,id,.09)
		if support.is_empty():
			continue
		at.y = float(support.height) + .001
		_extra(parent, model, at, float(f["rot_y"]) + 0.12 * staged, Vector2(0.24, 0.19), 0.29 if model == "plant_leafy" else 0.046)
		staged += 1
		if staged >= 4:
			break


static func _extra(parent: Node3D, id: String, at: Vector3, yaw: float, size: Vector2, height: float) -> void:
	var prop := PROPS.instantiate(id, size, height)
	if prop == null:
		return
	prop.name = "Detail_" + id
	prop.position = at
	prop.rotation.y = yaw
	parent.add_child(prop)


static func _wall_positions(bp: FloorBlueprint, rect: Rect2i, reserved_walls: Array[Vector2i] = []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var cs := bp.cell_size
	for x in range(rect.position.x, rect.end.x):
		for direction: int in [-1, 1]:
			var outside := rect.position.y - 1 if direction < 0 else rect.end.y
			if bp.get_cell(x, outside) != FloorBlueprint.CellType.WALL or Vector2i(x, outside) in reserved_walls:
				continue
			var z := float(rect.position.y if direction < 0 else rect.end.y) * cs - direction * 0.048
			result.append({"at": Vector3((float(x) + 0.5) * cs, 0, z), "yaw": 0.0 if direction < 0 else PI})
	for z in range(rect.position.y, rect.end.y):
		for direction: int in [-1, 1]:
			var outside := rect.position.x - 1 if direction < 0 else rect.end.x
			if bp.get_cell(outside, z) != FloorBlueprint.CellType.WALL or Vector2i(outside, z) in reserved_walls:
				continue
			var x := float(rect.position.x if direction < 0 else rect.end.x) * cs - direction * 0.048
			result.append({"at": Vector3(x, 0, (float(z) + 0.5) * cs), "yaw": PI * 0.5 if direction < 0 else -PI * 0.5})
	return result


## Assigned to actual architecture, not rectangular wallpaper hung over walls:
## corridor cells, corners, stair flanks and roof cells share the projection.
static func greenhouse_surface(bp: FloorBlueprint, is_ceiling: bool) -> ShaderMaterial:
	var display := ShaderMaterial.new()
	display.shader = SCREEN_SHADER
	display.set_shader_parameter("broadcast", load(MEADOW_PATH))
	display.set_shader_parameter("cell_width", bp.cell_size)
	display.set_shader_parameter("ceiling_height", bp.ceiling_height)
	display.set_shader_parameter("phase", float(posmod(bp.seed_hash, 1009)))
	display.set_shader_parameter("sky_ceiling", is_ceiling)
	return display


static func _broadcast_room(parent: Node3D, bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary], tint: Color) -> void:
	if not walls.is_empty() and not room.is_spawn:
		_sign(parent, walls[0]["at"], walls[0]["yaw"], "MEADOW SERVICE   CH 00", "RECORDED WEATHER / LIVE SOIL", tint, 0.61)
	_plants(parent, bp, room)


# Reuse the existing floor multimeshes and exact footstep texture pair.
# No raised overlay, coplanar decal or second set of ground coordinates.
static func _meadow_verges(floor_node: Node3D, cell_size: float) -> void:
	for kind in ["grass","dirt"]:
		var bed := floor_node.get_node_or_null("FloorNavigation/MM_WalkSurface_" + kind) as MultiMeshInstance3D
		if not bed:
			continue
		var ground := ShaderMaterial.new()
		ground.shader = VELDT
		ground.set_shader_parameter("cell_size",cell_size)
		ground.set_shader_parameter("grassy",kind == "grass")
		ground.set_shader_parameter("soil",preload("res://assets/textures/player_surfaces/dirt.png"))
		ground.set_shader_parameter("turf",preload("res://assets/textures/player_surfaces/grass.png"))
		bed.material_override = ground


# Keep a winding open lane through the turf. Exclude doors, solid furniture,
# equipment and pickups up front; there is no per-frame scattering or physics.
static func _meadow_points(bp: FloorBlueprint, room: Dictionary, rng: RandomNumberGenerator) -> Array[Vector3]:
	var rect: Rect2i = room.rect
	var size := Vector2(rect.size)*bp.cell_size
	var middle := (Vector2(rect.position)+.5*Vector2(rect.size))*bp.cell_size
	var blocks: Array[Rect2] = []
	for obj in bp.furniture + bp.items + bp.interactables:
		if int(obj.get("room_id",-1)) != int(room.id):
			continue
		var p := Vector2(obj.pos.x,obj.pos.z)
		var d: Vector2 = obj.get("size",Vector2(.56,.56))
		var extent := maxf(d.x,d.y)*.5+.20
		blocks.append(Rect2(p-Vector2.ONE*extent,Vector2.ONE*2.0*extent))
	var points: Array[Vector3] = []
	var bed: bool = room.room_type == "conservatory_bed"
	var tries := mini(500,ceili(size.x*size.y*2.3))
	if bed:
		tries = mini(2000 if room.is_spawn else 950,ceili(size.x*size.y*12.0))
	var phase := rng.randf_range(0.0,TAU)
	for i in tries:
		var r := Vector2(rng.randf()-.5,rng.randf()-.5)*(size-Vector2.ONE*1.65)
		var aisle := absf(r.x - .60*sin(.64*r.y+phase))
		if aisle < .62 + .23*sin(.92*r.y) or (absf(r.y)<.65 and absf(r.x)>size.x*.31):
			continue
		var p := r+middle
		var cell := bp.world_to_cell(Vector3(p.x,0,p.y))
		if bp.get_cell(cell.x,cell.y) != FloorBlueprint.CellType.FLOOR or bp.get_room_at(cell.x,cell.y) != int(room.id):
			continue
		var occupied := false
		for box in blocks:
			if box.has_point(p):
				occupied = true
				break
		if not occupied:
			points.append(Vector3(p.x,0,p.y))
	return points

static func _plants(parent: Node3D, bp: FloorBlueprint, room: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = bp.seed_hash ^ (int(room["id"]) * 9817 + 611383)
	var points := _meadow_points(bp,room,rng)
	if points.is_empty():
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in 5:
		var phi := float(n)*2.399963
		var along := Vector3(cos(phi),0.0,sin(phi))
		var turn := Vector3(-sin(phi),0.0,cos(phi))
		var base := along*rng.randf_range(.018,.092)
		var length := rng.randf_range(.21,.36)
		var bend := base + along*.033 + Vector3.UP*length*.49
		var arc := base + along*.088 + Vector3.UP*length*.81
		var tip := base + along*rng.randf_range(.15,.27) + Vector3.UP*length
		var width := turn*rng.randf_range(.012,.022)
		var root := width*.72
		var narrow := width*.62
		for vert in [base-root,base+root,bend+width,base-root,bend+width,bend-width,
			bend-width,bend+width,arc+narrow,bend-width,arc+narrow,arc-narrow,arc-narrow,arc+narrow,tip]:
			surface.set_color(Color("#646955").lerp(Color("#e3dfbf"),minf(1.0,float(vert.y)*3.0)).srgb_to_linear())
			surface.add_vertex(vert)
	surface.generate_normals()
	var wind := ShaderMaterial.new()
	wind.shader = WIND
	var grass := MultiMesh.new()
	grass.mesh = surface.commit()
	grass.transform_format = MultiMesh.TRANSFORM_3D
	grass.use_colors = true
	grass.instance_count = points.size()
	for i in points.size():
		var p := points[i]
		var patch := .5+.25*sin(p.x*1.68+.78*p.z)+.25*sin(p.z*2.03-.67*p.x)
		var scale := .64+.91*patch+rng.randf_range(-.18,.28)
		var axes := Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled(Vector3.ONE*scale)
		grass.set_instance_transform(i,Transform3D(axes,p))
		grass.set_instance_color(i,Color("#66806c").lerp(Color("#b5b77e"),.42*rng.randf()+.58*patch).srgb_to_linear())
	var instance := MultiMeshInstance3D.new()
	instance.name = "UnderstoryClusters"
	instance.multimesh = grass
	instance.material_override = wind
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = 35.0
	instance.extra_cull_margin = .28
	parent.add_child(instance)
	_small_blooms(parent,points,rng,wind)


static func _small_blooms(parent: Node3D, points: Array[Vector3], rng: RandomNumberGenerator, wind: ShaderMaterial) -> void:
	if points.size() < 7:
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown := Vector3(.039,.378,.028)
	for strip: float in [0.0,PI*.5]:
		var edge := Vector3(cos(strip),0,sin(strip))*.004
		surface.set_color(Color("#506f45").srgb_to_linear())
		for v in [-edge,edge,crown+edge,-edge,crown+edge,crown-edge]:
			surface.add_vertex(v)
	for i in 7:
		var angle := TAU*float(i)/7.0
		var radial := Vector3(cos(angle),0.0,sin(angle))
		var side := Vector3(-radial.z,0,radial.x)
		var head := crown+radial*.052+Vector3.UP*(.012+radial.z*.023)
		var throat := crown+radial*.016+Vector3.UP*.006
		surface.set_color(Color("#e1a64c").srgb_to_linear())
		for pt in [crown+Vector3.UP*.013,throat+side*.009,throat-side*.009]:
			surface.add_vertex(pt)
		surface.set_color(Color("#fff8e0").lerp(Color("#edc9aa"),float(i%2)).srgb_to_linear())
		for pt in [throat,throat.lerp(head,.61)-side*.018,head,throat,head,throat.lerp(head,.61)+side*.018]:
			surface.add_vertex(pt)
	surface.generate_normals()
	var blooms := MultiMesh.new()
	blooms.mesh = surface.commit()
	blooms.transform_format = MultiMesh.TRANSFORM_3D
	blooms.use_colors = true
	blooms.instance_count = floori(float(points.size())/7.0)
	for i in blooms.instance_count:
		var tilt := Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled(Vector3.ONE*rng.randf_range(.86,1.49))
		blooms.set_instance_transform(i,Transform3D(tilt,points[7*i]))
		var petal := Color("#ffdf99") if i % 4 == 0 else Color("#fffdf2")
		blooms.set_instance_color(i,petal.srgb_to_linear())
	var flower_field := MultiMeshInstance3D.new()
	flower_field.name = "WildflowerClusters"
	flower_field.multimesh = blooms
	flower_field.material_override = wind
	flower_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flower_field.visibility_range_end = 29.0
	flower_field.extra_cull_margin = .28
	parent.add_child(flower_field)


static func _wall_bus(parent: Node3D, walls: Array[Dictionary], bp: FloorBlueprint, tint: Color, metal: StandardMaterial3D, y: float, conduit: bool) -> void:
	var strip := _finish(tint.darkened(0.31), 0.84)
	for i in range(walls.size()):
		var wall := walls[i]
		var at: Vector3 = wall["at"]
		at.y = y
		_box(parent, at, Vector3(bp.cell_size, 0.104 if conduit else 0.064, 0.066), float(wall["yaw"]), metal if conduit else strip)
		if conduit and i % 3 == 0:
			_box(parent, at + Vector3.DOWN * 0.15, Vector3(0.22, 0.26, 0.096), float(wall["yaw"]), strip)


static func _sign(parent: Node3D, at: Vector3, yaw: float, header: String, subline: String, tint: Color, height: float = 2.07, shaded: bool = false) -> void:
	var at_y := Vector3(at.x, height, at.z)
	var n := Vector3(sin(yaw), 0.0, cos(yaw))
	_box(parent, at_y + n * 0.026, Vector3(2.24, 0.40, 0.055), yaw, _finish(Color(0.09, 0.10, 0.10), 0.82))
	var label := Label3D.new()
	label.text = header + "\n" + subline
	label.pixel_size = 0.0044
	label.font_size = 25
	label.outline_size = 0
	label.modulate = tint.lightened(0.25)
	label.shaded = shaded
	label.position = at_y + n * 0.069
	label.rotation.y = yaw
	parent.add_child(label)


static func _box(parent: Node3D, at: Vector3, dim: Vector3, yaw: float, mat: Material) -> void:
	var n := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = dim
	n.mesh = b
	n.position = at
	n.rotation.y = yaw
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)


static func _finish(tint: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	return mat


static func _glow(tint: Color, energy: float) -> StandardMaterial3D:
	var mat := _finish(tint, 0.68)
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = energy
	return mat

