extends RefCounted
## Places cabinets against real walls, with a clear approach and prize area.
## Nothing about the arcade consumes external accounts, money, or network access.

const TOKEN := "night_token"
const LASER := "night_laser"
const STAMP := "arcade_id"
const SIDES := [Vector2i(0,1),Vector2i(1,0),Vector2i(0,-1),Vector2i(-1,0)]

static func plan(bp: FloorBlueprint) -> Dictionary:
	if bp.theme_id not in ["SAFE_FLOOR","COMMERCIAL"]:
		return {}
	var rng := SeedRNG.new(bp.global_seed,bp.floor_number,bp.generator_version,19519)
	# First safe floor introduces the machine; subsequent spawns remain chance-based.
	if not (bp.theme_id=="SAFE_FLOOR" and bp.floor_number==5) and rng.randf()>= (0.78 if bp.theme_id=="SAFE_FLOOR" else 0.64):
		return {}
	var sites: Array[Dictionary]=[]
	for room in bp.rooms:
		var tag:=str(room.get("room_type",""))
		if tag not in ["safe_lounge","supply_warehouse","cafeteria","restaurant","dining_room","canteen"]:
			continue
		if room.get("is_exit",false) or not str(room.get("locked_key_id","")).is_empty():
			continue
		var box: Rect2i=room.rect
		var rid:=int(room.id)
		for y in range(box.position.y,box.end.y):
			for x in range(box.position.x,box.end.x):
				if bp.get_room_at(x,y)!=rid or bp.get_cell(x,y)!=FloorBlueprint.CellType.FLOOR:
					continue
				for dir: Vector2i in SIDES:
					if bp.get_cell(x-dir.x,y-dir.y)!=FloorBlueprint.CellType.WALL:
						continue
					if bp.get_room_at(x+dir.x,y+dir.y)!=rid or not bp.is_walkable(x+dir.x,y+dir.y):
						continue
					var forward:=Vector3(dir.x,0,dir.y)
					var pos:=bp.cell_to_world(Vector2i(x,y))-forward*(bp.cell_size*0.5-0.39)
					if not _site_clear(bp,pos,forward,rid):
						continue
					sites.append({"position":pos,"forward":forward,"room_id":rid,"yaw":atan2(forward.x,forward.z)})
	if sites.is_empty():
		return {}
	return rng.pick(sites)

static func _site_clear(bp:FloorBlueprint,pos:Vector3,fwd:Vector3,rid:int)->bool:
	for cell in [bp.spawn_cell,bp.exit_cell]:
		if pos.distance_to(bp.cell_to_world(cell))<3.4:
			return false
	for door in bp.doors:
		if pos.distance_to(bp.cell_to_world(door.cell))<2.45:
			return false
	var approach:=pos+fwd*1.07
	for item in bp.items:
		if int(item.get("room_id",-1))==rid and Vector3(item.pos).distance_to(approach)<1.05:
			return false
	for prop in bp.interactables:
		if int(prop.get("room_id",-1))==rid and Vector3(prop.pos).distance_to(approach)<1.32:
			return false
	for prop in bp.furniture:
		if int(prop.get("room_id",-1))!=rid or Vector3(prop.pos).y>0.65:
			continue
		var xy:=Vector2(prop.pos.x,prop.pos.z)
		var footprint:Vector2=prop.get("size",Vector2.ONE)
		var yaw:=float(prop.get("rot_y",0.0))
		for offset in [0.0,0.55,1.17,1.66]:
			var point:=pos+fwd*float(offset)
			var local: Vector2 = (Vector2(point.x,point.z)-xy).rotated(yaw)
			if absf(local.x)<footprint.x*.5+.74 and absf(local.y)<footprint.y*.5+.62:
				return false
	return true

static func add_token(bp:FloorBlueprint,cabinet:Dictionary,was_picked:bool)->void:
	if was_picked or bp.theme_id=="BOSS_FLOOR":
		return
	var rng:=SeedRNG.new(bp.global_seed,bp.floor_number,bp.generator_version,57827)
	if cabinet.is_empty() and rng.randf()>=0.44:
		return
	var rid:=int(cabinet.get("room_id",-1))
	if not cabinet.is_empty():
		var cabinet_at:Vector3=cabinet.position
		var fwd:Vector3=cabinet.forward
		bp.items.append(_token(cabinet_at+fwd*1.68+Vector3(fwd.z,0,-fwd.x)*.25,rid))
		return
	var candidate_items:Array[Dictionary]=[]
	for item in bp.items:
		var tag:=str(bp.rooms[int(item.room_id)].get("room_type","")) if int(item.get("room_id",-1))>=0 and int(item.room_id)<bp.rooms.size() else ""
		if item.get("item_id")=="ration" and tag not in ["restroom","bathroom","toilet"]:
			candidate_items.append(item)
	if not candidate_items.is_empty():
		# Alternate one of the previous food drops with a token; old rations still work.
		var target:Dictionary=rng.pick(candidate_items)
		var replacement:=_token(target.pos,int(target.room_id))
		target.merge(replacement,true)
		return
	# A coin may also sit on a vetted quiet floor tile, never on a stair or a key.
	for room in bp.rooms:
		if room.get("is_spawn",false) or room.get("is_exit",false) or str(room.get("room_type","")) in ["restroom","bathroom","toilet"]:
			continue
		var sites:=FloorGenerator._encounter_sites(bp,room,bp.cell_to_world(bp.spawn_cell))
		if sites.is_empty():
			continue
		bp.items.append(_token(rng.pick(sites),int(room.id)))
		break

static func _token(pos:Vector3,rid:int)->Dictionary:
	return {"item_id":TOKEN,"name":"夜班游戏币","count":1,"category":"token","desc":"仅限车间娱乐。1 枚可拉 3 次摇杆。","pos":pos,"room_id":rid,STAMP:"coin"}

static func apply_swarm(bp:FloorBlueprint)->bool:
	if bp.theme_id in ["SAFE_FLOOR","BOSS_FLOOR"] or bp.enemies.is_empty():
		return false
	var originals:=bp.enemies.duplicate(true)
	var occupied:Array[Vector3]=[]
	for enemy in originals:
		occupied.append(enemy.pos)
	var sites:Array[Dictionary]=[]
	var spawn:=bp.cell_to_world(bp.spawn_cell)
	for room in bp.rooms:
		if room.get("is_spawn",false) or room.get("is_exit",false):continue
		for p in FloorGenerator._encounter_sites(bp,room,spawn):
			sites.append({"p":p,"rid":int(room.id)})
	var rng:=SeedRNG.new(bp.global_seed,bp.floor_number,bp.generator_version,88301)
	rng.shuffle(sites)
	var additional:Array[Dictionary]=[]
	for i in range(originals.size()*2):
		var source:Dictionary=originals[i%originals.size()]
		var chosen:Dictionary={}
		var best_score:=-INF
		for site in sites:
			var nearest:=100.0
			for used in occupied:
				nearest=minf(nearest,Vector3(site.p).distance_to(used))
			if nearest<1.45:continue
			var score:=minf(nearest,8.0)+(1.5 if site.rid==source.room_id else 0.0)
			if score>best_score:
				chosen=site
				best_score=score
		if chosen.is_empty():
			return false
		var p:Vector3=chosen.p
		occupied.append(p)
		var patrol:Array[Vector3]=[p]
		for site in sites:
			if site.rid==chosen.rid and p.distance_to(site.p)>2.2:
				patrol.append(site.p)
				if patrol.size()==3:break
		additional.append({"kind":source.kind,"pos":p,"room_id":chosen.rid,"patrol_points":patrol})
	bp.enemies.append_array(additional)
	return true
