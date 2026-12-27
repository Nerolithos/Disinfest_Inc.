extends RefCounted
## Shared anchor validation for dedicated suites and permanent structural bays.
const DRESS := preload("res://src/pcg/DreamRoomLayout.gd")
const COLUMN_THEMES := ["OFFICE","COMMERCIAL","SUBMERGED","POOL"]
const ROOM_KINDS := {
	"research_lab": ["lab_bench","sample_tower","lab_console","isolation_vessel"],
	"isolation_suite": ["isolation_vessel","sample_tower","lab_console"],
	"instrument_room": ["lab_console","sample_tower","lab_bench"],
	"interrogation_room": ["interview_desk","recording_rack","evidence_cabinet"],
	"morgue": ["cold_drawers","exam_trolley","utility_sink"],
	"evidence_room": ["evidence_cabinet","recording_rack","interview_desk"],
	"observation_room": ["recording_rack","interview_desk","evidence_cabinet"],
}
const SIZES := {
	"lab_bench": Vector2(2.35,.88), "sample_tower": Vector2(.84,.62),
	"lab_console": Vector2(1.60,.83), "isolation_vessel": Vector2(1.22,1.17),
	"interview_desk": Vector2(2.25,1.85), "recording_rack": Vector2(.86,.74),
	"evidence_cabinet": Vector2(1.30,.55), "cold_drawers": Vector2(2.13,1.01),
	"exam_trolley": Vector2(1.10,2.13), "utility_sink": Vector2(1.51,.76),
}
const COLUMN_SIZE := Vector2(.78,.78)

static func assign_signature_rooms(bp: FloorBlueprint) -> void:
	if bp.theme_id not in ["RESEARCH","INTERROGATION"]:
		return
	var signature: Array = ["research_lab","isolation_suite","instrument_room"] if bp.theme_id=="RESEARCH" else ["interrogation_room","morgue","observation_room"]
	var names := {
		"research_lab":"实验室", "isolation_suite":"样本隔离室", "instrument_room":"精密仪器室",
		"interrogation_room":"审讯室", "morgue":"停尸房", "observation_room":"观察记录室"
	}
	var rooms := bp.rooms.filter(func(room: Dictionary) -> bool: return not room.is_spawn and not room.is_exit)
	rooms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.rect.get_area()==b.rect.get_area(): return a.id < b.id
		return a.rect.get_area()>b.rect.get_area())
	for i in mini(signature.size(),rooms.size()):
		var r: Dictionary = rooms[i]
		var role: String = signature[i]
		r.room_type=role
		r.name="%s #%02d" % [names[role],int(r.id)+1]

static func install_facilities(bp: FloorBlueprint) -> void:
	for room in bp.rooms:
		var role := str(room.room_type)
		if room.is_exit or room.is_spawn or not ROOM_KINDS.has(role):
			continue
		var plan := _plan_room(bp,room)
		var bounds: Rect2 = plan.bounds
		var anchor := bounds.get_center()
		var lineup: Array = ROOM_KINDS[role]
		var accepted := 0
		for j in lineup.size() + 2:
			var asset: String = lineup[j % lineup.size()]
			var size: Vector2 = SIZES[asset]
			var attempt := _try_fixture(bp,room,plan,anchor,asset,size,j)
			if not attempt:
				continue
			accepted+=1
		room.facility_fixtures=accepted

static func _try_fixture(bp: FloorBlueprint, room: Dictionary, plan: Dictionary,
		center: Vector2, asset: String, size: Vector2, index: int) -> bool:
	var b: Rect2=plan.bounds
	# Candidate bands against each of four walls. Faces point in the room; actual
	# building openings and key routes were sampled independently, not guessed.
	var shift := posmod(int(room.id)+index*3,4)
	for j in 24:
		var face := posmod(j+shift,4)
		var fraction: float = [-.28,.28,0.,-.39,.39,.15][j/4]
		var local := Vector2.ZERO
		var yaw := face*PI*.5
		match face:
			0: local=Vector2(b.size.x*fraction,-b.size.y*.5+size.y*.5+.19)
			1: local=Vector2(-b.size.x*.5+size.y*.5+.19,b.size.y*fraction)
			2: local=Vector2(b.size.x*fraction,b.size.y*.5-size.y*.5-.19)
			_: local=Vector2(b.size.x*.5-size.y*.5-.19,b.size.y*fraction)
		var p:=center+local
		var pos:=Vector3(p.x,0,p.y)
		var box:=DRESS.footprint(pos,size,yaw)
		if not _eligible(bp,room,plan,box,false):
			continue
		_add(bp,room,asset,pos,size,yaw)
		plan.blocked.append(box)
		return true
	return false

static func install_columns(bp: FloorBlueprint) -> void:
	if bp.theme_id not in COLUMN_THEMES:
		return
	for r in bp.rooms:
		var rect: Rect2i = r.rect
		if r.is_exit or r.is_spawn or r.room_type in ["restroom","pantry","locker_room","service_kitchen"] or r.get("service_kitchen",false):
			continue
		if rect.size.x < 5 or rect.size.y < 5 or rect.get_area() < 31:
			continue
		var plan := _plan_room(bp,r)
		var center: Vector2i = r.center
		var here: Array[Vector2i] = []
		# Fixed room-center axes and mirrored spans. Prefer pairs or a symmetric
		# corner grid; never scatter columns randomly between rooms.
		var patterns := [
			[Vector2i(-2,-2),Vector2i(2,-2),Vector2i(-2,2),Vector2i(2,2)],
			[Vector2i(-2,0),Vector2i(2,0)],[Vector2i(0,-2),Vector2i(0,2)],
			[Vector2i(-1,-1),Vector2i(1,-1)],[Vector2i(-1,1),Vector2i(1,1)],
			[Vector2i(-1,-1),Vector2i(-1,1)],[Vector2i(1,-1),Vector2i(1,1)]
		]
		for pattern in patterns:
			var trial: Array[Vector2i] = []
			for offset in pattern:
				var cell: Vector2i = center+offset
				if _column_ok(bp,r,plan,rect,cell):
					trial.append(cell)
			if trial.size() == pattern.size():
				here=trial; break
		if here.is_empty():
			for offset: Vector2i in [Vector2i(-1,-1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(1,1),Vector2i(-2,0),Vector2i(2,0),Vector2i(0,-2),Vector2i(0,2)]:
				var cell:=center+offset
				if _column_ok(bp,r,plan,rect,cell):
					here.append(cell); break
		for c in here:
			_add(bp,r,"load_column",bp.cell_to_world(c),COLUMN_SIZE,0.0)
		r.load_columns=here

static func _column_ok(bp: FloorBlueprint, room: Dictionary, plan: Dictionary, rect: Rect2i, cell: Vector2i) -> bool:
	if not rect.grow(-1).has_point(cell) or bp.get_cell(cell.x,cell.y) == FloorBlueprint.CellType.DOOR:
		return false
	var pos := bp.cell_to_world(cell)
	return _eligible(bp,room,plan,DRESS.footprint(pos,COLUMN_SIZE,0.0),true)

static func _add(bp: FloorBlueprint, room: Dictionary, asset: String, at: Vector3, size: Vector2, yaw: float) -> void:
	bp.furniture.append({"kind":asset,"pos":at,"rot_y":yaw,"size":size,"room_id":room.id,"is_mimic_candidate":false})

static func _plan_room(bp: FloorBlueprint, room: Dictionary) -> Dictionary:
	var rect: Rect2i=room.rect
	var bounds := Rect2(Vector2(rect.position)*bp.cell_size,Vector2(rect.size)*bp.cell_size).grow(-.38)
	var blocked: Array[Rect2]=[]
	var doors: Array[Vector2]=DRESS._openings(bp,rect,int(room.id))
	var interaction: Array[Vector2]=[]
	var access: Array[Vector2]=[bounds.get_center()]
	for f in bp.furniture:
		if f.room_id==room.id and Vector3(f.pos).y<.25 and f.get("solid",true):
			blocked.append(DRESS.footprint(f.pos,f.size,float(f.rot_y)))
	for door in bp.doors:
		var at := DRESS._xz(bp.cell_to_world(door.cell))
		if bounds.grow(bp.cell_size*.9).has_point(at): doors.append(at)
	for anchor in bp.interactables+bp.items+bp.enemies:
		var at:=DRESS._xz(anchor.pos)
		if bounds.has_point(at): interaction.append(at)
		if bounds.has_point(at) and not anchor.has("patrol_points"): access.append(at)
	for at in doors:
		access.append(DRESS._clamp_to(bounds.grow(-.25),at))
	var lanes := DRESS._reserve_aisles(bounds,access,blocked)
	return {"bounds":bounds,"blocked":blocked,"doors":doors,"interaction":interaction,"lanes":lanes}

static func _eligible(bp: FloorBlueprint, room: Dictionary, plan: Dictionary, box: Rect2, wet: bool) -> bool:
	if not Rect2(plan.bounds).encloses(box):
		return false
	if not wet and not DRESS._on_solid_floor(bp,box):
		return false
	for p: Vector2 in [box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]:
		var c:=bp.world_to_cell(Vector3(p.x,0,p.y))
		if not bp.is_walkable(c.x,c.y) or bp.get_room_at(c.x,c.y)!=room.id:
			return false
	# Buoyant props can drift by up to 0.27 m. Keep a little more air
	# around columns without moving their centers off the loadbearing grid.
	var pad := .19 if wet and bp.theme_id=="SUBMERGED" else 0.
	return not DRESS._halts_access(box.grow(pad),plan.blocked,plan.lanes,plan.doors,plan.interaction)
