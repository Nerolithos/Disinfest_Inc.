extends RefCounted
## A real back-of-house room on restaurant floors. Do not change the room
## graph or consume draws from the generator's encounter/progression stream.
const LAYOUT := preload("res://src/pcg/DreamRoomLayout.gd")
const PRIORITY := ["pantry", "retail_gallery", "atrium_lounge", "cafeteria", "restroom"]
const BAY := Vector2(1.98, 0.86)
const STATIONS := ["range", "wash", "prep", "cold", "pass", "supply"]

static func place(bp: FloorBlueprint) -> void:
	if bp.theme_id != "COMMERCIAL":
		return
	# The generic foyer is an office reception. In the canteen it puts
	# a workstation in front of the shutters; keep plants and chairs.
	for i in range(bp.furniture.size() - 1, -1, -1):
		var f := bp.furniture[i]
		if bp.rooms[f.room_id].room_type == "cafeteria" and f.kind in ["office_desk", "laptop", "desk_lamp", "printer_unit", "filing_cabinet"]:
			bp.furniture.remove_at(i)
	var candidates: Array[Dictionary] = []
	for room in bp.rooms:
		if not room.is_spawn and not room.is_exit and room.room_type in PRIORITY:
			candidates.append(room)
	candidates.sort_custom(func(a, b):
		if a.room_type != b.room_type:
			return PRIORITY.find(a.room_type) < PRIORITY.find(b.room_type)
		var l := Rect2i(a.rect).get_area()
		var r := Rect2i(b.rect).get_area()
		return l < r if l != r else a.depth < b.depth)
	# Prefer a pantry with a continuous cook line. Do not clear any furniture
	# until a valid solution exists, even in a cramped, heavily pierced room.
	var best: Array[Dictionary] = []
	for room in candidates:
		var bays := _plan(bp, room)
		if bays.size() > best.size():
			best = bays
		if best.size() >= 5:
			break
	if best.size() < 3:
		return
	var id := int(best[0].room_id)
	var kitchen := bp.rooms[id]
	kitchen["service_kitchen"] = true
	kitchen["room_type"] = "service_kitchen"
	kitchen["name"] = "员工后厨 (Service Kitchen)"
	bp.furniture = bp.furniture.filter(func(f): return int(f.room_id) != id)
	bp.furniture.append_array(best)


static func _plan(bp: FloorBlueprint, room: Dictionary) -> Array[Dictionary]:
	var rect: Rect2i = room.rect
	var rid := int(room.id)
	var bounds := Rect2(Vector2(rect.position)*bp.cell_size, Vector2(rect.size)*bp.cell_size)
	var doors := LAYOUT._openings(bp, rect, rid)
	var access: Array[Vector2] = [bounds.get_center()]
	for opening in doors:
		access.append(LAYOUT._clamp_to(bounds.grow(-.59), opening))
	for door in bp.doors:
		doors.append(LAYOUT._xz(bp.cell_to_world(door.cell)))
	var fixtures: Array[Vector2] = [LAYOUT._xz(bp.cell_to_world(room.center))]
	for item in bp.items + bp.interactables + bp.enemies:
		if int(item.get("room_id", -1)) != rid:
			continue
		# A terminal must never lose its authored support.
		if item.get("kind", "") == "office_terminal":
			return []
		var p := LAYOUT._xz(item.pos)
		fixtures.append(p)
		for patrol in item.get("patrol_points", []):
			fixtures.append(LAYOUT._xz(patrol))
		access.append(LAYOUT._clamp_to(bounds.grow(-.59), p))
	var empty: Array[Rect2] = []
	var runs: Array[Array] = []
	# Scan only continuous, backed wall spans. Starting side varies by floor.
	var compass := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for side in 4:
		var out: Vector2i = compass[posmod(bp.seed_hash + rid + side, 4)]
		var normal := Vector3(-out.x, 0, -out.y)
		var yaw := atan2(normal.x, normal.z)
		var first := rect.position
		if out.x > 0: first.x = rect.end.x - 1
		if out.y > 0: first.y = rect.end.y - 1
		var run: Array[Dictionary] = []
		for i in (rect.size.x if out.y != 0 else rect.size.y):
			var cell := first + Vector2i(absi(out.y), absi(out.x))*i
			var wall := cell + out
			var at := bp.cell_to_world(cell) - normal*(bp.cell_size*.5 - BAY.y*.5 - .04)
			var area := LAYOUT.footprint(at, BAY, yaw)
			if bp.get_cell(wall.x, wall.y) != FloorBlueprint.CellType.WALL \
					or not LAYOUT._on_solid_floor(bp, area) \
					or LAYOUT._halts_access(area, empty, empty, doors, fixtures):
				if not run.is_empty():
					runs.append(run)
					run = []
				continue
			run.append({"pos": at, "rot_y": yaw, "room_id": rid, "size": BAY,
				"kind": "kitchen_unit", "solid": true, "is_mimic_candidate": false})
		if not run.is_empty():
			runs.append(run)
	runs.sort_custom(func(a, b): return a.size() > b.size())
	var used: Array[Rect2] = []
	var result: Array[Dictionary] = []
	for run in runs:
		for station: Dictionary in run:
			var area := LAYOUT.footprint(station.pos, BAY, station.rot_y)
			if LAYOUT._halts_access(area, used, empty, doors, fixtures):
				continue
			var role: String = STATIONS[result.size()]
			station["kitchen_role"] = role
			station["height"] = 2.12 if role in ["cold", "supply"] else .94
			result.append(station)
			used.append(area)
			access.append(LAYOUT._xz(station.pos + Basis(Vector3.UP, station.rot_y).z*1.15))
			if result.size() == STATIONS.size():
				break
		if result.size() == STATIONS.size():
			break
	if result.size() < 3 or not LAYOUT._sanitary_connected(bounds.grow(-.39), access, used):
		return []
	_islands(bp, rid, bounds, access, fixtures, doors, used, result)
	return result


# Standalone butcher-block work tables only on wide plans, with at least
# 1.45 m between stations and a clear route to every door and work surface.
static func _islands(bp: FloorBlueprint, rid: int, bounds: Rect2, access: Array[Vector2],
		fixtures: Array[Vector2], doors: Array[Vector2], used: Array[Rect2], result: Array[Dictionary]) -> void:
	var count := clampi(floori(bounds.get_area()/63.), 0, 4)
	if count == 0:
		return
	var empty: Array[Rect2] = []
	var axes := Basis(Vector3.UP, result[0].rot_y)
	var center := bounds.get_center()
	var edges := Vector3(center.x, 0, center.y)
	var staged: Array[Dictionary] = []
	var solids := used.duplicate()
	for dx: float in [-2.2, 2.2, -5.92, 5.92]:
		for dz: float in [0., 2.75, -2.75]:
			var at := edges + axes*Vector3(dx, 0, dz)
			var area := LAYOUT.footprint(at, BAY, result[0].rot_y)
			if not bounds.grow(-1.65).encloses(area) or not LAYOUT._on_solid_floor(bp, area):
				continue
			if LAYOUT._halts_access(area, empty, empty, doors, fixtures) or solids.any(func(hull): return area.grow(1.45).intersects(hull)):
				continue
			var island := result[0].duplicate()
			island.pos = at
			island.kitchen_role = "island"
			staged.append(island)
			solids.append(area)
			if staged.size() >= count:
				break
		if staged.size() >= count:
			break
	if not staged.is_empty() and LAYOUT._sanitary_connected(bounds.grow(-.39), access, solids):
		result.append_array(staged)
