extends RefCounted
## Deterministic room dressing. Rooms retain their authored anchors; new furniture
## may occupy service bands and clusters but never reserved routes or interaction space.
const FACILITY := ["research_lab","isolation_suite","instrument_room","interrogation_room","morgue","observation_room","evidence_room"]
const FUNCTIONAL := preload("res://src/pcg/FunctionalFurnishing.gd")
const GRID := 0.65
const AISLE := 0.57

static func enrich(bp: FloorBlueprint) -> void:
	for room in bp.rooms:
		if room["is_exit"] or str(room["room_type"]) in ["boss_arena", "breaker_alcove", "service_kitchen"] + FACILITY:
			continue
		_dress(bp, room)


static func footprint(pos: Vector3, size: Vector2, yaw: float) -> Rect2:
	var ext := Vector2(absf(cos(yaw)) * size.x + absf(sin(yaw)) * size.y,
		absf(sin(yaw)) * size.x + absf(cos(yaw)) * size.y)
	return Rect2(Vector2(pos.x, pos.z) - ext * 0.5, ext)


static func _dress(bp: FloorBlueprint, room: Dictionary) -> void:
	var rid := int(room["id"])
	var rect: Rect2i = room["rect"]
	var bounds := Rect2(Vector2(rect.position) * bp.cell_size, Vector2(rect.size) * bp.cell_size).grow(-0.48)
	if bounds.size.x < 3.5 or bounds.size.y < 3.5:
		return
	var center := bounds.get_center()
	var blocked: Array[Rect2] = []
	var access: Array[Vector2] = [center]
	var doors: Array[Vector2] = []
	var interact: Array[Vector2] = []
	var candidates: Array[Dictionary] = []
	var rtype := str(room["room_type"])
	var rng := SeedRNG.new(bp.seed_hash, bp.floor_number, bp.generator_version, 12007 + rid * 157)
	var fallback := { "office_desk": Vector2(1.55, 0.86), "storage_rack": Vector2(1.45, 0.70) }
	for f in bp.furniture:
		if int(f["room_id"]) != rid:
			continue
		var pos: Vector3 = f["pos"]
		var size: Vector2 = f["size"]
		if pos.y < 0.25 and f.get("solid", true):
			blocked.append(footprint(pos, size, float(f["rot_y"])))
	for door in bp.doors:
		var door_pos := _xz(bp.cell_to_world(door["cell"]))
		if bounds.grow(2.35).has_point(door_pos):
			doors.append(door_pos)
			access.append(_clamp_to(bounds.grow(-0.23), door_pos))
	# BSP corridors can meet a room without a gated Door record.
	# Reserve its real wall opening as well as explicitly authored doors.
	for opening in _openings(bp, rect, rid):
		doors.append(opening)
		access.append(_clamp_to(bounds.grow(-0.23), opening))
	for item in bp.interactables + bp.items:
		if int(item.get("room_id", -1)) == rid:
			var target := _xz(item["pos"])
			interact.append(target)
			access.append(_clamp_to(bounds.grow(-0.23), target))
	for enemy in bp.enemies:
		var target := _xz(enemy["pos"])
		if bounds.has_point(target):
			interact.append(target)
	if bool(room["is_spawn"]):
		var spawn := _xz(bp.cell_to_world(bp.spawn_cell))
		interact.append(spawn)
		access.append(_clamp_to(bounds.grow(-0.23), spawn))
	if rtype == "restroom":
		# The starter generator doesn't know this function and emits a generic
		# lounge and printer. Replace those, but do not alter room/encounter RNG.
		if _furnish_restroom(bp, rid, bounds, access, doors, interact, rng):
			return
	var aisles := _reserve_aisles(bounds, access, blocked)
	if rtype in FUNCTIONAL.OFFICE_ROLES:
		_furnish_office(bp, rid, bounds, blocked, aisles, doors, interact, rtype, rng)
		return
	var theme := bp.theme_id
	var w := bounds.size.x
	var h := bounds.size.y
	# Coordinates are measured from the center and the two actual wall axes.
	# Rigid furniture is proposed as functional islands, not scattered randomly.
	match rtype:
		"conference_room", "reading_room", "cafeteria", "safe_lounge":
			for zf: float in [-0.33, 0.33]:
				var p := center + Vector2(w * 0.25, zf * h)
				_add(candidates, "conference_table", "conference_table", p, Vector2(2.08, 1.10), 0.77, 0.0)
				for side: float in [-1.0, 1.0]:
					for dx: float in [-0.53, 0.53]:
						_add(candidates, "lounge_chair", "chair" if rtype != "safe_lounge" else "lounge_chair",
							p + Vector2(dx, 0.94 * side), Vector2(0.57, 0.65), 0.92, 0.0 if side < 0 else PI)
			_add(candidates, "filing_cabinet", "side_table", center + Vector2(-w * 0.42, h * 0.31), Vector2(0.76, 0.42), 0.84)
		"archive_stacks", "storage_room", "supply_warehouse", "boiler_bay", "pipe_corridor":
			for dir: float in [-1.0, 1.0]:
				for zf: float in [-0.36, -0.17, 0.17, 0.36]:
					_add(candidates, "storage_rack", "archive_shelf", center + Vector2(dir * w * 0.41, h * zf), Vector2(1.44, 0.55), 1.70, dir * PI * 0.5)
				_add(candidates, "filing_cabinet", "archive_crate", center + Vector2(dir * w * 0.27, h * 0.38), Vector2(0.72, 0.65), 0.53)
		"server_hall", "electrical_room", "control_room":
			for dir: float in [-1.0, 1.0]:
				for zf: float in [-0.35, -0.16, 0.13, 0.32]:
					_add(candidates, "server_rack", "server_rack", center + Vector2(dir * w * 0.38, h * zf), Vector2(0.92, 0.72), 1.94, dir * PI * 0.5)
				_add(candidates, "office_desk", "", center + Vector2(dir * w * 0.17, h * 0.38), fallback["office_desk"], 0.78, PI)
		"conservatory_bed", "hydroponics", "botanical_lab":
			for dir: float in [-1.0, 1.0]:
				for zf: float in [-0.36, -0.20, 0.0, 0.20, 0.36]:
					var pos := center + Vector2(w * 0.31 * dir, h * zf)
					var flower := "plant_fern" if posmod(roundi(zf * 100.0) + rid, 2) == 0 else "plant_leafy"
					_add(candidates, "potted_plant", flower, pos, Vector2(0.92, 0.84), 0.78 + absf(zf) * 1.15, dir * PI * 0.5)
					_add(candidates, "potted_plant", "plant_pachira", pos + Vector2(dir * 1.20, 0.42), Vector2(0.71, 0.64), 1.48, dir)
			_add(candidates, "office_desk", "planter_box", center + Vector2(0.0, h * 0.36), Vector2(1.66, 0.64), 0.62)
		"water_treatment":
			# The pump skid gets a true floor-backed service bay instead of a
			# scattered waiting-room bench. Structural pillars remain intact.
			pass
		"locker_room", "pool_basin", "flooded_hall":
			for dir: float in [-1.0, 1.0]:
				for zf: float in [-0.31, 0.0, 0.31]:
					var locker := rtype == "locker_room" and dir > 0
					var model := "locker_bank" if locker else "pool_bench"
					var base := "filing_cabinet" if locker else "lounge_chair"
					_add(candidates, base, model, center + Vector2(dir * w * 0.41, h * zf), Vector2(1.14, 0.48), 1.55 if locker else 0.82, dir * PI * 0.5)
			if rtype == "locker_room":
				_add(candidates, "lounge_chair", "pool_bench", center + Vector2(0, h * 0.39), Vector2(1.40, 0.55), 0.54)
			elif rtype == "pool_basin":
				_add(candidates, "lounge_chair", "pool_chair", center + Vector2(w * 0.34, h * 0.34), Vector2(0.66, 1.72), 0.77, PI * 0.5)
		"pantry":
			for xf: float in [-0.27, 0.0, 0.27]:
				_add(candidates, "office_desk", "archive_cabinet", center + Vector2(w * xf, h * 0.41), Vector2(1.80, 0.57), 0.92)
			_add(candidates, "filing_cabinet", "trash_can", center + Vector2(w * 0.37, h * 0.30), Vector2(0.44, 0.42), 0.70)
			_add(candidates, "conference_table", "coffee_table", center + Vector2(w * -0.28, h * -0.15), Vector2(1.27, 0.68), 0.50, PI * 0.5)
		"anomaly_chamber", "mirror_hall":
			_add(candidates, "conference_table", "hotel_bed", center + Vector2(w * -0.26, h * -0.19), Vector2(2.17, 0.96), 1.07, PI * 0.5)
			_add(candidates, "filing_cabinet", "side_table", center + Vector2(w * -0.26 + 1.25, h * -0.19), Vector2(0.58, 0.56), 0.62)
			_add(candidates, "lounge_chair", "lounge_chair", center + Vector2(w * 0.29, h * 0.23), Vector2(0.88, 0.82), 0.91, PI)
		"retail_gallery", "atrium_lounge":
			for dir: float in [-1.0, 1.0]:
				var x := dir * w * 0.30
				_add(candidates, "conference_table", "coffee_table", center + Vector2(x, 0), Vector2(0.88, 1.17), 0.49)
				for zf: float in [-0.24, 0.24]:
					_add(candidates, "lounge_chair", "lounge_chair", center + Vector2(x, h * zf), Vector2(0.91, 0.86), 0.92, PI if zf > 0 else 0.0)
				_add(candidates, "potted_plant", "plant_pachira", center + Vector2(dir * w * 0.42, -h * 0.36), Vector2(0.83, 0.80), 1.74)
		_:
			for dir: float in [-1.0, 1.0]:
				_add(candidates, "lounge_chair", "lounge_chair", center + Vector2(dir * w * 0.31, h * 0.18), Vector2(0.86, 0.82), 0.91, dir)
				_add(candidates, "filing_cabinet", "filing_cabinet", center + Vector2(dir * w * 0.43, -h * 0.29), Vector2(0.75, 0.51), 1.36, dir * PI * 0.5)

	FUNCTIONAL.order_existing_candidates(candidates, rtype, rng)
	var seed_value := floori(float(posmod(bp.seed_hash + rid * 1949, 509)))
	var accepted := 0
	var limit := clampi(roundi(w * h / 18.0), 5, 13)
	if theme == "GREENHOUSE":
		limit = mini(16, limit + 4)
	if bool(room["is_spawn"]):
		limit = mini(limit, 6)
	for item in candidates:
		if accepted >= limit:
			break
		var base_pos: Vector2 = item["at"]
		var size: Vector2 = item["size"]
		var yaw: float = item["yaw"]
		for step in range(4):
			var phase := float(posmod(seed_value + accepted * 17 + step * 43, 359)) * PI / 180.0
			var offset := Vector2.from_angle(phase) * float(step) * 0.27
			var point := base_pos + offset
			var pos := Vector3(point.x, 0.0, point.y)
			var area := footprint(pos, size, yaw)
			if not bounds.encloses(area) or not _on_solid_floor(bp, area):
				continue
			if _halts_access(area, blocked, aisles, doors, interact):
				continue
			var target_asset := str(item["asset"])
			bp.furniture.append({
				"kind": item["kind"], "asset_id": target_asset, "pos": pos, "size": size, "height": item["height"],
				"rot_y": yaw, "room_id": rid, "is_mimic_candidate": false, "dress_plan": true,
			})
			blocked.append(area)
			accepted += 1
			break


static func _furnish_restroom(bp: FloorBlueprint, rid: int, bounds: Rect2, access: Array[Vector2],
		doors: Array[Vector2], anchors: Array[Vector2], rng: SeedRNG) -> bool:
	for row in FUNCTIONAL.restroom_rows(bounds, doors, rng):
		if not _group_fits(bp, row.parts, bounds, [], [], doors, anchors, true):
			continue
		var occupied := _group_regions(row.parts)
		var row_targets := access.duplicate()
		# Put actual standing points between the toilet and its inward-swing
		# door on the graph, not just a route past the outside of the stall row.
		for piece in row.parts:
			if piece.role == "pan":
				row_targets.append(Vector2(piece.at) + Vector2(row.normal) * .77)
		for bank in FUNCTIONAL.restroom_vanities(bounds, row, doors, rng):
			if not _group_fits(bp, bank.parts, bounds, occupied, [row.clear], doors, anchors, true):
				continue
			var usable := true
			for area in occupied:
				if area.intersects(bank.clear):
					usable = false
					break
			if not usable:
				continue
			var full: Array[Rect2] = occupied.duplicate()
			full.append_array(_group_regions(bank.parts))
			var targets: Array[Vector2] = row_targets.duplicate()
			for piece in bank.parts:
				if piece.role == "sink":
					var n := Vector2(sin(piece.yaw), cos(piece.yaw))
					targets.append(Vector2(piece.at) + n * .83)
			if not _sanitary_connected(bounds, targets, full):
				continue
			for i in range(bp.furniture.size() - 1, -1, -1):
				if int(bp.furniture[i]["room_id"]) == rid:
					bp.furniture.remove_at(i)
			_commit_group(bp, rid, row.parts, "stall_row", 0)
			_commit_group(bp, rid, bank.parts, "wash_zone", 1)
			if _group_fits(bp, [bank.bin], bounds, full, [row.clear, bank.clear], doors, anchors, true):
				full.append_array(_group_regions([bank.bin]))
				if _sanitary_connected(bounds, targets, full):
					_commit_group(bp, rid, [bank.bin], "wash_zone", 2)
			return true
	return false


static func _sanitary_connected(bounds: Rect2, goals: Array[Vector2], solid: Array[Rect2]) -> bool:
	var step := 0.33
	var origin := bounds.position + Vector2.ONE * step*.5
	var dims := Vector2i(floori(bounds.size.x/step), floori(bounds.size.y/step))
	var allowed := {}
	for j in range(dims.y):
		for i in range(dims.x):
			var p := origin + Vector2(i,j)*step
			var can_walk := true
			for area in solid:
				if area.grow(.37).has_point(p):
					can_walk = false
					break
			if can_walk:
				allowed[Vector2i(i,j)] = true
	if allowed.is_empty():
		return false
	var nearest: Array[Vector2i] = []
	for p in goals:
		var loc := _nearest_sample_at_step(p, origin, allowed, step)
		if p.distance_to(origin + Vector2(loc)*step) > .66:
			return false
		nearest.append(loc)
	var done := {nearest[0]:true}
	var todo: Array[Vector2i] = [nearest[0]]
	var tail := 0
	while tail < todo.size():
		var p := todo[tail]
		tail += 1
		for v in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q: Vector2i = p+v
			if allowed.has(q) and not done.has(q):
				todo.append(q)
				done[q] = true
	for p in nearest:
		if not done.has(p):
			return false
	return true


static func _furnish_office(bp: FloorBlueprint, rid: int, bounds: Rect2, blocked: Array[Rect2], lanes: Array[Rect2],
		doors: Array[Vector2], anchors: Array[Vector2], role: String, rng: SeedRNG) -> void:
	var groups := 0
	var used := {"bank": 0, "team": 0, "visitor": 0}
	var limits := {"bank": 4, "team": 2, "visitor": 1}
	var cap := clampi(roundi(bounds.get_area() / 16.0), 2, 6)
	if role == "executive_office":
		limits = {"bank": 2, "team": 1, "visitor": 2}
		cap = mini(cap, 4)
	for pick in FUNCTIONAL.office(bounds, role, rng):
		var style: String = pick.role
		if used[style] >= limits[style]:
			continue
		if not _group_fits(bp, pick.parts, bounds, blocked, lanes, doors, anchors):
			continue
		_commit_group(bp, rid, pick.parts, style, groups)
		blocked.append_array(_group_regions(pick.parts))
		used[style] += 1
		groups += 1
		if groups == cap:
			break


static func _group_fits(bp: FloorBlueprint, parts: Array, bounds: Rect2, blocked: Array[Rect2], lanes: Array[Rect2],
		doors: Array[Vector2], anchors: Array[Vector2], sanitary: bool = false) -> bool:
	for part in parts:
		var p: Vector2 = part.at
		var y: float = part.y
		var a := footprint(Vector3(p.x, y, p.y), part.size, part.yaw)
		if not bounds.encloses(a) or not _on_solid_floor(bp, a):
			return false
		if bool(part.solid) and _halts_access(a, blocked, lanes, doors, anchors, sanitary):
			return false
	return true


static func _group_regions(parts: Array) -> Array[Rect2]:
	var output: Array[Rect2] = []
	for part in parts:
		if bool(part.solid):
			var p: Vector2 = part.at
			output.append(footprint(Vector3(p.x, float(part.y), p.y), part.size, part.yaw))
	return output


static func _commit_group(bp: FloorBlueprint, rid: int, parts: Array, group: String, index: int) -> void:
	for part in parts:
		var p: Vector2 = part.at
		bp.furniture.append({
			"kind":part.kind, "asset_id":part.asset, "pos":Vector3(p.x, float(part.y), p.y), "size":part.size,
			"height":part.height, "rot_y":part.yaw, "room_id":rid, "solid":part.solid, "is_mimic_candidate":false,
			"dress_plan":true, "function_group":group, "function_index":index, "function_role":part.role,
		})


static func _openings(bp: FloorBlueprint, rect: Rect2i, room_id: int) -> Array[Vector2]:
	var output: Array[Vector2] = []
	for x in range(rect.position.x, rect.end.x):
		_record_opening(bp, Vector2i(x, rect.position.y), Vector2i.UP, room_id, output)
		_record_opening(bp, Vector2i(x, rect.end.y - 1), Vector2i.DOWN, room_id, output)
	for y in range(rect.position.y, rect.end.y):
		_record_opening(bp, Vector2i(rect.position.x, y), Vector2i.LEFT, room_id, output)
		_record_opening(bp, Vector2i(rect.end.x - 1, y), Vector2i.RIGHT, room_id, output)
	return output


static func _record_opening(bp: FloorBlueprint, p: Vector2i, step: Vector2i, room_id: int, output: Array[Vector2]) -> void:
	var neighbor := p + step
	if bp.get_room_at(neighbor.x, neighbor.y) != room_id and bp.is_walkable(neighbor.x, neighbor.y):
		var center := bp.cell_to_world(p)
		output.append(Vector2(center.x, center.z) + Vector2(step) * bp.cell_size * 0.5)


static func _add(out: Array[Dictionary], kind: String, asset: String, at: Vector2, size: Vector2, height: float, yaw: float = 0.0) -> void:
	out.append({"kind": kind, "asset": asset, "at": at, "size": size, "height": height, "yaw": yaw})


static func _halts_access(area: Rect2, blocked: Array[Rect2], lanes: Array[Rect2], doors: Array[Vector2], features: Array[Vector2], sanitary: bool = false) -> bool:
	for door in doors:
		var lip := 0.98 if sanitary else 1.32
		var threshold := 1.51 if sanitary else 2.02
		if area.grow(lip).has_point(door) or area.get_center().distance_to(door) < threshold:
			return true
	for destination in features:
		if area.grow(.85 if sanitary else 1.02).has_point(destination):
			return true
	for other in blocked:
		if other.grow(0.24).intersects(area):
			return true
	for lane in lanes:
		if lane.intersects(area):
			return true
	return false


static func _on_solid_floor(bp: FloorBlueprint, area: Rect2) -> bool:
	for p in [area.position, Vector2(area.end.x, area.position.y), Vector2(area.position.x, area.end.y), area.end, area.get_center()]:
		var cell := bp.world_to_cell(Vector3(p.x, 0, p.y))
		var val := bp.get_cell(cell.x, cell.y)
		if val != FloorBlueprint.CellType.FLOOR and val != FloorBlueprint.CellType.ANOMALY:
			return false
	return true


static func _reserve_aisles(bounds: Rect2, targets: Array[Vector2], blocked: Array[Rect2]) -> Array[Rect2]:
	# BFS on local metric samples. Reserve paths from the first reachable point
	# to doors, keys and control panels around the *existing* anchor furniture.
	var result: Array[Rect2] = []
	if targets.size() < 2:
		return result
	var origin := bounds.position + Vector2.ONE * GRID * 0.5
	var dims := Vector2i(floori(bounds.size.x / GRID), floori(bounds.size.y / GRID))
	var passable: Dictionary = {}
	for y in range(dims.y):
		for x in range(dims.x):
			var c := Vector2i(x, y)
			var pt := origin + Vector2(c) * GRID
			var clear := true
			for region in blocked:
				if region.grow(AISLE).has_point(pt):
					clear = false
					break
			if clear:
				passable[c] = true
	if passable.is_empty():
		return result
	var start := _nearest_sample(targets[0], origin, passable)
	var from := {start: start}
	var todo: Array[Vector2i] = [start]
	var head := 0
	while head < todo.size():
		var c := todo[head]
		head += 1
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + step
			if passable.has(n) and not from.has(n):
				from[n] = c
				todo.append(n)
	var reserved: Dictionary = {}
	for j in range(1, targets.size()):
		var tail := _nearest_sample(targets[j], origin, from)
		var point := origin + Vector2(tail) * GRID
		var goal := targets[j]
		result.append(Rect2(point.min(goal), (point - goal).abs()).grow(AISLE))
		while not reserved.has(tail):
			reserved[tail] = true
			var here := origin + Vector2(tail) * GRID
			result.append(Rect2(here - Vector2.ONE * AISLE, Vector2.ONE * (AISLE * 2.0)))
			var prev: Vector2i = from[tail]
			if prev == tail:
				break
			tail = prev
	return result


static func _nearest_sample(pt: Vector2, origin: Vector2, allowed: Dictionary) -> Vector2i:
	return _nearest_sample_at_step(pt, origin, allowed, GRID)


static func _nearest_sample_at_step(pt: Vector2, origin: Vector2, allowed: Dictionary, stride: float) -> Vector2i:
	var best := INF
	var cell := Vector2i.ZERO
	for candidate: Vector2i in allowed:
		var score := pt.distance_squared_to(origin + Vector2(candidate) * stride)
		if score < best:
			best = score
			cell = candidate
	return cell


static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


static func _clamp_to(box: Rect2, point: Vector2) -> Vector2:
	return point.clamp(box.position, box.end)

