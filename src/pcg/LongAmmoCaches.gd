extends RefCounted
## Small optional logistics caches, independent of the regular drop and encounter RNG.
## Their props are existing non-solid pickups; only the standing space is reserved here.
const LAYOUT := preload("res://src/pcg/DreamRoomLayout.gd")
const CHANCE := 0.42 # One optional cache per floor; equal chance of each type.
const CACHE_SALT := 19913
const GRENADE_SALT := 28741
const WALL_OFFSETS := [0.0,-0.55,0.55]
const DIRECTIONS := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const SERVICE_ROLES := ["storage_room","locker_room","electrical_room","control_room","pantry","supply_warehouse"]

static func place(bp: FloorBlueprint) -> void:
	if bp.floor_number <= 0:
		return
	var rng := SeedRNG.new(bp.seed_hash,bp.floor_number,bp.generator_version,CACHE_SALT)
	if rng.randf() >= CHANCE:
		return
	var rifle := rng.randi_range(0,1) == 0
	_place_pickup(bp, rng, {
		"item_id": "ammo_rifle" if rifle else "ammo_shotgun",
		"name": "狙击备弹" if rifle else "霰弹补给",
		"count": 3 if rifle else 4, "category": "ammo",
		"desc": "密封的水下应急补给。" if bp.theme_id == "SUBMERGED" else "墙边遗留的小份补给。",
		"reserve_cache": true,
	})


static func place_grenade(bp: FloorBlueprint) -> void:
	if bp.floor_number <= 0:
		return
	# Different stream; neither original ammo nor room layout is rerolled.
	var rng := SeedRNG.new(bp.seed_hash, bp.floor_number, bp.generator_version, GRENADE_SALT)
	if rng.randf() >= CHANCE:
		return
	_place_pickup(bp, rng, {
		"item_id": "grenade", "name": "手榴弹", "count": 1,
		"category": "utility", "desc": "[8] 装备，左键投掷。红灯加速后自动爆炸。",
	})


static func _place_pickup(bp: FloorBlueprint, rng: SeedRNG, pickup: Dictionary) -> void:
	var open_cells := _cells_without_unlocking(bp)
	var service: Array[Dictionary] = []
	var others: Array[Dictionary] = []
	for room in bp.rooms:
		var role := str(room.room_type)
		# Keep supplies on the arrival side of the boss room.
		if bp.theme_id == "BOSS_FLOOR" and role == "boss_arena":
			service.append(room)
			continue
		if room.is_spawn or room.is_exit or room.has("armoury") or role in ["restroom", "water_treatment"]:
			continue
		if role in SERVICE_ROLES:
			service.append(room)
		else:
			others.append(room)
	rng.shuffle(service)
	rng.shuffle(others)
	for room in service + others:
		var site := _shelf_side(bp, room, open_cells, rng)
		if not site.is_empty():
			pickup.merge({"pos": site.at, "room_id": room.id, "cache_approach": site.approach})
			bp.items.append(pickup)
			return


static func _shelf_side(bp: FloorBlueprint, room: Dictionary, open_cells: Dictionary, rng: SeedRNG) -> Dictionary:
	var rid := int(room.id)
	var rect: Rect2i = room.rect
	var center_cell: Vector2i = room.center
	var walls: Array[Array] = []
	for out: Vector2i in DIRECTIONS:
		if bp.theme_id=="BOSS_FLOOR" and out!=Vector2i.DOWN:
			continue
		var edge_length := rect.size.x if out.y != 0 else rect.size.y
		# No corners: approach from the open side of a straight closed wall.
		for along in range(1,edge_length-1):
			var cell := rect.position + Vector2i(along if out.y != 0 else (rect.size.x-1 if out.x > 0 else 0),
				along if out.x != 0 else (rect.size.y-1 if out.y > 0 else 0))
			var outer := cell+out
			if bp.get_cell(outer.x,outer.y) != FloorBlueprint.CellType.WALL:
				continue
			if not open_cells.has(cell) or not _room_support_tile(bp,cell,rid):
				continue
			walls.append([cell,out])
	rng.shuffle(walls)
	var hulls: Array[Rect2] = []
	for f in bp.furniture:
		var p: Vector3=f.pos
		if int(f.room_id)==rid and p.y<.25 and str(f.kind)!="laptop" and f.get("solid",true):
			hulls.append(LAYOUT.footprint(p,f.size,float(f.rot_y)).grow(.42))
	var neighbours: Array[Vector3] = []
	for entry in bp.items+bp.interactables+bp.enemies:
		if int(entry.get("room_id",-1))==rid:
			neighbours.append(entry.pos)
	for wall in walls:
		var cell: Vector2i=wall[0]
		var direction: Vector2i=wall[1]
		var out := Vector3(direction.x,0,direction.y)
		var along := Vector3(-out.z,0,out.x)
		var edge := bp.cell_to_world(cell)+out*(bp.cell_size*.5)
		for offset: float in WALL_OFFSETS:
			var at := edge + along*offset - out*.56
			var approach := at-out*.96
			var inward := bp.world_to_cell(approach-out*.42)
			if inward==center_cell or not _room_support_tile(bp,inward,rid) or not open_cells.has(inward):
				continue
			var clear := true
			for p in neighbours:
				if Vector2(p.x-at.x,p.z-at.z).length_squared()<1.24*1.24 \
					or Vector2(p.x-approach.x,p.z-approach.z).length_squared()<1.12*1.12:
					clear=false
					break
			if not clear:
				continue
			# Reserve the whole touch/approach line, not just the visible prop's point.
			for i in 5:
				var p := at.lerp(approach-out*.40,float(i)*.25)
				for hull in hulls:
					if hull.has_point(Vector2(p.x,p.z)):
						clear=false
						break
				if not clear:
					break
			if clear:
				return {"at":at,"approach":approach}
	return {}

static func _room_support_tile(bp: FloorBlueprint, p: Vector2i, rid: int) -> bool:
	var tile := bp.get_cell(p.x,p.y)
	# Ordinary pool caches stay on dry tiles. A fully submerged floor may
	# still have a solid seabed, which FloorBuilder already anchors loot to.
	return bp.get_room_at(p.x,p.y)==rid and (tile==FloorBlueprint.CellType.FLOOR
		or (tile==FloorBlueprint.CellType.WATER and bp.theme_id=="SUBMERGED"))

static func _cells_without_unlocking(bp: FloorBlueprint) -> Dictionary:
	var locked := {}
	for door in bp.doors:
		if not str(door.get("locked_key_id","")).is_empty():
			locked[door.cell]=true
	var seen := {bp.spawn_cell:true}
	var queue: Array[Vector2i] = [bp.spawn_cell]
	var head := 0
	while head<queue.size():
		var at := queue[head]
		head+=1
		for d: Vector2i in DIRECTIONS:
			var n:=at+d
			if not seen.has(n) and not locked.has(n) and bp.is_walkable(n.x,n.y):
				seen[n]=true
				queue.append(n)
	return seen
