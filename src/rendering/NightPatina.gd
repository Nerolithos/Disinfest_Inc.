extends RefCounted
## Workday histories, deterministic and independent of the run RNG. A bay has
## just one owner: the existing signage/interaction layer, a view, a wall
## fitting or a small patch of wear. Never change a serialized blueprint.
const FRONT := preload("res://src/rendering/NightFrontage.gd")
const STOCK := preload("res://src/rendering/NightStock.gd")
const SURFACE := preload("res://shaders/night_patina.gdshader")
const ROOMS := ["OFFICE","SAFE_FLOOR","COMMERCIAL","ARCHIVE","MAINTENANCE","DATACENTER","POOL"]
const KEEP := ["restroom","armoury","service_kitchen","boss_arena","supply_warehouse","water_treatment","pool_basin"]
const FIXED := ["ARCHIVE","MAINTENANCE"]
var windows := 0
var oxide := 0
var furnishings := 0
var _points := PackedVector3Array()
var _normal := PackedVector3Array()
var _uv := PackedVector2Array()
var _info := PackedVector2Array()
var _indices := PackedInt32Array()
static var _coat: ShaderMaterial

static func _eligible(bp: FloorBlueprint, room: Dictionary) -> bool:
	return bp.theme_id in ROOMS and not room.is_exit and room.room_type not in KEEP and not room.get("service_kitchen",false) and not room.has("armoury")

# Reservation is based on the built faces (doors and stair cuts are absent),
# not a guessed wall rectangle. Also protect each room's fixed notices and
# the department plate beside the closest doorway.
static func available(bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary]) -> Array[int]:
	var free: Array[int] = []
	if not _eligible(bp,room):
		return free
	var skip := [0,2,walls.size()-1,walls.size()*2/3]
	if room.room_type=="cafeteria":
		skip.append_array(STOCK._service_wall(bp,room,walls))
	if bp.theme_id=="OFFICE" and not room.is_spawn:
		var best:=INF
		var closest:=0
		for d in bp.doors:
			if d.room_a!=room.id and d.room_b!=room.id:
				continue
			var center:=bp.cell_to_world(d.cell)
			for k in walls.size():
				var dist:=center.distance_squared_to(walls[k].at)
				if dist<best:
					best=dist
					closest=k
		skip.append(closest)
	for j in walls.size():
		if j in skip:
			continue
		var w := walls[j]
		var b := Basis(Vector3.UP,float(w.yaw))
		var at: Vector3 = w.at-b.z*.048
		var adjacent := bp.world_to_cell(at+b.z*.22)
		if not bp.is_walkable(adjacent.x,adjacent.y) or bp.get_room_at(adjacent.x,adjacent.y)!=room.id:
			continue
		if not STOCK._clear(bp,room,at,b,bp.cell_size):
			continue
		var ok:=true
		for door in bp.doors:
			if bp.cell_to_world(door.cell).distance_to(at)<bp.cell_size*1.28:
				ok=false
				break
		for fixture in bp.cctv_nodes:
			if Vector3(fixture.pos).distance_to(at+Vector3.UP*(bp.ceiling_height-.25))<bp.cell_size*.6:
				ok=false
				break
		if ok:
			free.append(j)
	return free

func dress_room(parent: Node3D, bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary], overhead: Array[Node3D]) -> void:
	var free:=available(bp,room,walls)
	if free.is_empty():
		return
	var roll:=RandomNumberGenerator.new()
	roll.seed=hash([bp.seed_hash,room.id,"occupancy"])
	if windows<FRONT.LIMIT and (windows==0 or roll.randf()<.60):
		var run:=FRONT.select_run(bp,room,walls,free)
		if not run.is_empty():
			FRONT.install(parent,bp,room,walls,run,overhead)
			for j in run:
				free.erase(j)
				walls[j].story_bay=true
			windows+=1
	# Hand-drawn set pieces keep every panel of their stations, regardless
	# of puzzle state. Only floor-level traces belong on their walls.
	var low_only:=bp.theme_id in FIXED
	var count:=clampi(free.size()/9,1,2)
	if not low_only and bp.theme_id not in ["DATACENTER","POOL"]:
		var concept:=posmod(hash([bp.seed_hash,room.id,"post"]),4)
		for k in mini(count,free.size()):
			if furnishings==9:
				break
			var j: int=free.pop_at(roll.randi_range(0,free.size()-1))
			var type:=posmod(concept+k,4)
			if room.room_type=="cafeteria":
				type=1 if k==0 else 2
			var prop:=STOCK.new()
			prop.fit_bay(parent,walls[j],int(room.id),type,roll)
			walls[j].story_bay=true
			furnishings+=1
			if type==2:
				_patch(walls[j],Vector2(.051,1.707),Vector2(1.29,.88),1,roll)
	if bp.theme_id in ["OFFICE","SAFE_FLOOR","COMMERCIAL"] and room.room_type!="cafeteria":
		var ink:=posmod(hash([bp.seed_hash,room.id,"paint"]),3)+5
		var height:=1.08 if bp.theme_id=="COMMERCIAL" else .91
		for face in walls:
			var axes:=Basis(Vector3.UP,float(face.yaw))
			var foot: Vector3=face.at+axes*Vector3(0.,.5*(height+.140),-.046)
			_card(foot,axes,Vector2(bp.cell_size-.001,height-.138),ink,roll.randf_range(1.,96.))
		if free.size()>=5 and (room.is_spawn or roll.randf()<.52):
			var j:=_blank_slot(walls,free,bp.cell_size)
			walls[j].story_bay=true
			free.erase(j)
			_print(parent,walls[j],int(room.id),roll)
	var home: bool=room.room_type in ["cafeteria","pantry","safe_lounge"]
	var detail_count:=mini(free.size(),clampi(free.size()/4+1,1,6))
	for k in detail_count:
		var j: int=free.pop_at(roll.randi_range(0,free.size()-1))
		walls[j].story_bay=true
		var style:=roll.randi_range(0,2)
		var dx:=roll.randf_range(-.21,.21)
		if low_only or (style==2 and not home):
			_patch(walls[j],Vector2(dx,roll.randf_range(.39,.56)),Vector2(roll.randf_range(.63,1.45),.33),3,roll)
		elif k==1 and oxide<2 and not home and not room.is_spawn and bp.theme_id in ["OFFICE","DATACENTER"] and roll.randf()<.6:
			_patch(walls[j],Vector2(dx,1.482),Vector2(1.13,.86),2,roll)
			oxide+=1
		elif style==1:
			var h:=roll.randf_range(.65,1.38)
			_patch(walls[j],Vector2(dx,bp.ceiling_height-.5*h-.045),Vector2(roll.randf_range(.71,1.43),h),1,roll)
		else:
			var sy:=roll.randf_range(.59,1.24)
			_patch(walls[j],Vector2(dx,roll.randf_range(1.192+sy*.5,bp.ceiling_height-.15-sy*.5)),Vector2(roll.randf_range(.83,1.48),sy),0,roll)
	_finish(parent,"Patina_%02d" % room.id,24.)

func dress_surfaces(floor_node: Node3D, parent: Node3D, bp: FloorBlueprint) -> void:
	STOCK.exchange(floor_node,bp)
	if bp.theme_id not in ROOMS or not floor_node.has_method("_placement_surface_at"):
		return
	# Read the registered physical surface of a fitted desk. No bounds inferred
	# from its collider; skip missing, unsupported, moving or curved surfaces.
	for f in bp.furniture:
		if f.kind!="office_desk" or f.get("asset_id","") not in ["","office_desk_alt"]:
			continue
		var room: Dictionary=bp.rooms[f.room_id]
		if not _eligible(bp,room):
			continue
		var info: Dictionary=floor_node.call("_placement_surface_at",f.pos,int(f.room_id),.18)
		if info.is_empty() or not Transform3D(info.frame).origin.is_equal_approx(f.pos):
			continue
		var table: AABB=info.bounds
		var rng:=RandomNumberGenerator.new()
		rng.seed=hash([bp.seed_hash,f.pos,"veneer"])
		if rng.randf()>.78:
			continue
		var plane: Transform3D=info.frame
		var here:=plane*table.get_center()
		here.y=float(info.height)+.0016
		var axes:=plane.basis*Basis(Vector3.UP,PI)*Basis(Vector3.RIGHT,-PI*.5)
		_card(here,axes,Vector2(table.size.x-.047,table.size.z-.012),4,rng.randf_range(1.,96.))
	_finish(parent,"DeskVeneer",29.)

# Stock and clocks are already fixed. Find the widest uninterrupted gap
# for the framed print, preferring walls not already occupied by windows.
static func _blank_slot(walls: Array[Dictionary], free: Array[int], cs: float) -> int:
	var best: int=free[0]
	var score: float=-INF
	for j in free:
		var w:=walls[j]
		var centre: Vector3=w.at
		var margin:=6.*cs
		for k in walls.size():
			if k in free and is_equal_approx(walls[k].yaw,w.yaw):
				continue
			margin=minf(centre.distance_to(walls[k].at),margin)
		if margin>score:
			score=margin
			best=j
	return best

func _print(parent: Node3D, wall: Dictionary, rid: int, roll: RandomNumberGenerator) -> void:
	var axes:=Basis(Vector3.UP,float(wall.yaw))
	var at: Vector3=wall.at+Vector3.UP*1.788-axes.z*.048
	var moulding:=STOCK.new()
	moulding._block(at+axes.z*.027,Vector3(1.682,1.044,.056),STOCK.BROWN,0.,axes)
	moulding._block(at+axes.z*.058,Vector3(1.589,.972,.016),STOCK.BRASS,0.,axes)
	_card(at+axes.z*.068,axes,Vector2(1.557,.943),roll.randi_range(8,9),roll.randf_range(1.,44.))
	STOCK._mount(parent,moulding._bake(),"VisitorPrint_%02d" % rid,24.)

func _patch(wall: Dictionary, center: Vector2, size: Vector2, kind: int, rng: RandomNumberGenerator) -> void:
	var axes:=Basis(Vector3.UP,float(wall.yaw))
	var at: Vector3=wall.at+axes*Vector3(center.x,center.y,-.044)
	_card(at,axes,size,kind,rng.randf_range(1.,96.))

func _card(at: Vector3, basis: Basis, span: Vector2, kind: int, scatter: float) -> void:
	var start:=_points.size()
	for uv: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
		var p:=(uv-Vector2(.5,.5))*span
		_points.append(at+basis*Vector3(p.x,-p.y,0))
		_normal.append(basis.z)
		_uv.append(uv)
		_info.append(Vector2(kind,scatter))
	_indices.append_array([start,start+1,start+2,start,start+2,start+3])

func _finish(parent: Node3D, title: String, distance: float) -> void:
	if _points.is_empty():
		return
	if not _coat:
		_coat=ShaderMaterial.new()
		_coat.shader=SURFACE
	var data: Array=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=_points
	data[Mesh.ARRAY_NORMAL]=_normal
	data[Mesh.ARRAY_TEX_UV]=_uv
	data[Mesh.ARRAY_TEX_UV2]=_info
	data[Mesh.ARRAY_INDEX]=_indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(0,_coat)
	STOCK._mount(parent,mesh,title,distance)
	_points.clear()
	_normal.clear()
	_indices.clear()
	_info.clear()
	_uv.clear()

