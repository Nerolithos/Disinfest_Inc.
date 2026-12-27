class_name FloorGenerator
extends RefCounted
## Layered deterministic procedural building floor generator:
## 1. Theme selection (ecologies + Safe Floor every 5th + Boss Floor every 10th)
## 2. BSP spatial partitioning & functional room assignment
## 3. Room adjacency graph -> Prim MST + extra tactical loops
## 4. Corridor carving & door placement
## 5. Topological BFS depth -> Key-before-Lock gating
## 6. Local Cellular Automata / noise pass for water basins & anomaly pockets
## 7. Constraint-validated furniture & prop layout (no blocked paths / overlaps)
## 8. Tile-level BFS Flood Fill reachability & spawn safety verification (+ auto-retry)

const MAX_RETRIES := 8
const FACILITY_LAYOUT := preload("res://src/pcg/FacilityLayout.gd")
const DREAM_LAYOUT = preload("res://src/pcg/DreamRoomLayout.gd")
const LONG_AMMO := preload("res://src/pcg/LongAmmoCaches.gd")
# Utility rooms are rooms, not small models in an office hall.
const ROOM_MAX_CELLS := {
	"pantry": Vector2i(4, 4), "restroom": Vector2i(3, 4),
	"executive_office": Vector2i(4, 5), "electrical_room": Vector2i(4, 4),
	"control_room": Vector2i(5, 4), "locker_room": Vector2i(5, 4),
	"storage_room": Vector2i(5, 5), "pipe_corridor": Vector2i(4, 5),
}


static func generate_floor(global_seed: int, floor_number: int, version: String = "1.0.0", forced_theme: String = "", legacy_rotation := false) -> FloorBlueprint:
	var t0 := Time.get_ticks_usec()
	var last_bp: FloorBlueprint = null
	var early_theme := ""
	if forced_theme.is_empty() and floor_number>=1 and floor_number<=10:
		early_theme = FloorThemes.early_expedition_schedule(global_seed,version,legacy_rotation)[floor_number]

	for attempt in range(MAX_RETRIES):
		var rng := SeedRNG.new(global_seed, floor_number, version, attempt * 9973)
		var theme_id := forced_theme if forced_theme != "" else FloorThemes.pick_theme_for_floor(floor_number, rng, legacy_rotation)
		# Keep the historical draw accounting on the layout RNG; changing the
		# announced theme or retrying the geometry must not reroll the lineup.
		if not early_theme.is_empty():
			theme_id = early_theme
		var bp := _generate_attempt(global_seed, floor_number, version, theme_id, rng)
		bp.verification["retries"] = attempt
		if bp.verification["bfs_ok"] and bp.verification["exit_reachable"] and bp.verification["key_order_valid"] and bp.verification["spawn_safe"]:
			LONG_AMMO.place(bp)
			LONG_AMMO.place_grenade(bp)
			bp.verification["generation_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
			return bp
		last_bp = bp

	# Fallback repair: ensure connectivity via direct corridor if all retries somehow failed
	if last_bp != null:
		_emergency_connect(last_bp)
		_verify_blueprint(last_bp)
		LONG_AMMO.place(last_bp)
		LONG_AMMO.place_grenade(last_bp)
		last_bp.verification["generation_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	return last_bp


static func _generate_attempt(global_seed: int, floor_number: int, version: String, theme_id: String, rng: SeedRNG) -> FloorBlueprint:
	var bp := FloorBlueprint.new()
	bp.floor_number = floor_number
	bp.global_seed = global_seed
	bp.seed_hash = rng.combined_seed
	bp.generator_version = version
	bp.theme_id = theme_id
	bp.displayed_floor_label = "%02dF" % floor_number

	var theme := FloorThemes.get_theme(theme_id)
	bp.ceiling_height = float(theme.get("ceiling_height", 3.4))
	bp.cell_size = float(theme.get("cell_size_m", 2.5))

	if theme_id == "SAFE_FLOOR":
		_build_safe_floor_layout(bp, rng)
		DREAM_LAYOUT.enrich(bp)
		_verify_blueprint(bp)
		return bp
	elif theme_id == "BOSS_FLOOR":
		_build_boss_floor_layout(bp, rng)
		_verify_blueprint(bp)
		return bp

	# Standard procedural tower floor (scales subtly with depth)
	var size_bonus := clampi(floor_number / 4, 0, 6)
	bp.init_grid(28 + size_bonus, 28 + size_bonus, bp.cell_size)

	# 1. Select active anomalies (1-2 composable rules per floor)
	var anomaly_pool: Array = theme.get("anomalies", [])
	if not anomaly_pool.is_empty():
		var a1 = rng.pick(anomaly_pool)
		if a1 != null:
			bp.active_anomalies.append(str(a1))
		if floor_number >= 3 and anomaly_pool.size() > 1 and rng.randf() < 0.55:
			var a2 = rng.pick(anomaly_pool)
			if a2 != null and not bp.active_anomalies.has(str(a2)):
				bp.active_anomalies.append(str(a2))

	if bp.active_anomalies.has("WRONG_FLOOR_NUMBER"):
		var fake_num: int = floor_number + int(rng.pick([-3, 4, 11, 88, -1]))
		bp.displayed_floor_label = "%02dF" % max(1, fake_num)

	# 2. BSP Space Partitioning
	var root_rect := Rect2i(2, 2, bp.grid_w - 4, bp.grid_h - 4)
	var leaves: Array[Rect2i] = []
	_bsp_split(root_rect, leaves, rng, 0)

	var room_types: Array = theme.get("room_types", ["cubicle_bullpen"])
	for i in range(leaves.size()):
		var leaf := leaves[i]
		var rw := rng.randi_range(maxi(4, leaf.size.x - 3), maxi(4, leaf.size.x - 1))
		var rh := rng.randi_range(maxi(4, leaf.size.y - 3), maxi(4, leaf.size.y - 1))
		rw = mini(rw, leaf.size.x - 1)
		rh = mini(rh, leaf.size.y - 1)
		if rw < 4 or rh < 4:
			continue
		var rx := leaf.position.x + rng.randi_range(0, maxi(0, leaf.size.x - rw - 1))
		var ry := leaf.position.y + rng.randi_range(0, maxi(0, leaf.size.y - rh - 1))
		var r := Rect2i(rx, ry, rw, rh)
		var rid := bp.rooms.size()
		var rtype := str(room_types[rid % room_types.size()])
		if rid > 0 and rng.randf() < 0.5:
			rtype = str(rng.pick(room_types))
		if rid > 0 and ROOM_MAX_CELLS.has(rtype):
			var room_cap: Vector2i = ROOM_MAX_CELLS[rtype]
			var tightened := Vector2i(mini(r.size.x, room_cap.x), mini(r.size.y, room_cap.y))
			r = Rect2i(r.position + (r.size - tightened) / 2, tightened)
		bp.rooms.append({
			"id": rid,
			"rect": r,
			"center": Vector2i(r.position.x + r.size.x / 2, r.position.y + r.size.y / 2),
			"room_type": rtype,
			"name": _pretty_room_name(rtype, rid),
			"depth": 0,
			"is_spawn": false,
			"is_exit": false,
			"locked_key_id": "",
		})
		for y in range(r.position.y, r.position.y + r.size.y):
			for x in range(r.position.x, r.position.x + r.size.x):
				bp.set_cell(x, y, FloorBlueprint.CellType.FLOOR)
				bp.set_room_at(x, y, rid)

	if bp.rooms.size() < 4:
		return bp

	# 3. Room Relation Graph: Prim's MST + extra loop edges
	_build_room_graph(bp, rng)

	# 4. Carve 2-tile corridors along graph edges
	for edge in bp.graph_edges:
		var ra: Dictionary = bp.rooms[edge["a"]]
		var rb: Dictionary = bp.rooms[edge["b"]]
		_carve_corridor(bp, ra["center"], rb["center"], rng)

	# 5. Pick Spawn & Farthest Exit Room via Room Graph BFS
	bp.rooms[0]["is_spawn"] = true
	bp.spawn_cell = bp.rooms[0]["center"]
	var depths := _compute_room_depths(bp, 0)
	var farthest_id := 0
	var max_d := -1
	for i in range(bp.rooms.size()):
		bp.rooms[i]["depth"] = depths[i]
		if depths[i] > max_d:
			max_d = depths[i]
			farthest_id = i
	bp.rooms[farthest_id]["is_exit"] = true
	bp.rooms[farthest_id]["room_type"] = "stairwell_exit"
	bp.rooms[farthest_id]["name"] = "上行楼梯间 (Exit Stairwell)"
	bp.exit_cell = bp.rooms[farthest_id]["center"]

	# 6. Build enclosing walls around all floor/corridor tiles
	_generate_walls(bp)
	if theme_id == "POOL":
		_ensure_water_plant_room(bp)

	FACILITY_LAYOUT.assign_signature_rooms(bp)

	# 7. Detect Doorways & Key-Before-Lock Gating
	_place_doors_and_key_progression(bp, rng, farthest_id)

	# 8. Local Cellular Automata for Pool Water / Surreal Anomaly Pockets
	_apply_cellular_features(bp, theme_id, rng)

	# 9. Constraint-based Furniture, Terminals, CCTV, Breakers, Items, Enemies
	_populate_furniture_and_props(bp, theme_id, rng)
	FACILITY_LAYOUT.install_facilities(bp)
	_populate_items_and_enemies(bp, theme, rng)
	if theme_id == "COMMERCIAL":
		preload("res://src/pcg/ServiceKitchenPlan.gd").place(bp)
	DREAM_LAYOUT.enrich(bp)

	if theme_id == "ARCHIVE":
		preload("res://src/pcg/ArchiveArmouryPlan.gd").place(bp)

	FACILITY_LAYOUT.install_columns(bp)
	# 10. Full Verification
	_verify_blueprint(bp)
	return bp


static func _ensure_water_plant_room(bp: FloorBlueprint) -> void:
	# The shallow pool ecology needs an explicitly assigned service room.
	# No grid/topology/pickup sequence changes; do not touch SUBMERGED.
	var suitable: Array[Dictionary] = []
	for room in bp.rooms:
		if room["is_spawn"] or room["is_exit"]:
			continue
		if room["room_type"] == "water_treatment":
			return
		var r: Rect2i = room["rect"]
		if r.size.x>=3 and r.size.y>=3:
			suitable.append(room)
	if suitable.is_empty():
		return
	suitable.sort_custom(func(a:Dictionary,b:Dictionary): return Rect2i(a["rect"]).get_area() > Rect2i(b["rect"]).get_area())
	suitable[0]["room_type"] = "water_treatment"
	suitable[0]["name"] = _pretty_room_name("water_treatment",int(suitable[0]["id"]))


static func _bsp_split(rect: Rect2i, out_leaves: Array[Rect2i], rng: SeedRNG, depth: int) -> void:
	var min_leaf := 7
	var max_leaf := 12
	if depth >= 4 or (rect.size.x <= max_leaf and rect.size.y <= max_leaf):
		out_leaves.append(rect)
		return

	var split_h := rng.randf() > 0.5
	if rect.size.x > rect.size.y * 1.25:
		split_h = false
	elif rect.size.y > rect.size.x * 1.25:
		split_h = true

	var max_dim := rect.size.y if split_h else rect.size.x
	if max_dim < min_leaf * 2:
		out_leaves.append(rect)
		return

	var split := rng.randi_range(min_leaf, max_dim - min_leaf)
	if split_h:
		_bsp_split(Rect2i(rect.position.x, rect.position.y, rect.size.x, split), out_leaves, rng, depth + 1)
		_bsp_split(Rect2i(rect.position.x, rect.position.y + split, rect.size.x, rect.size.y - split), out_leaves, rng, depth + 1)
	else:
		_bsp_split(Rect2i(rect.position.x, rect.position.y, split, rect.size.y), out_leaves, rng, depth + 1)
		_bsp_split(Rect2i(rect.position.x + split, rect.position.y, rect.size.x - split, rect.size.y), out_leaves, rng, depth + 1)


static func _build_room_graph(bp: FloorBlueprint, rng: SeedRNG) -> void:
	var n := bp.rooms.size()
	var visited: Array[bool] = []
	visited.resize(n)
	visited.fill(false)
	visited[0] = true

	var connected := 1
	var existing_pairs := {}
	while connected < n:
		var best_a := -1
		var best_b := -1
		var best_dist := 1e9
		for a in range(n):
			if not visited[a]:
				continue
			var ca: Vector2i = bp.rooms[a]["center"]
			for b in range(n):
				if visited[b]:
					continue
				var cb: Vector2i = bp.rooms[b]["center"]
				var d := Vector2(ca - cb).length()
				if d < best_dist:
					best_dist = d
					best_a = a
					best_b = b
		if best_b == -1:
			break
		visited[best_b] = true
		connected += 1
		var key := "%d_%d" % [mini(best_a, best_b), maxi(best_a, best_b)]
		existing_pairs[key] = true
		bp.graph_edges.append({"a": best_a, "b": best_b, "is_mst": true})

	# Add ~30% extra nearby connections to create navigable architectural loops
	var extras := maxi(1, int(round(n * 0.3)))
	var candidates: Array[Dictionary] = []
	for a in range(n):
		for b in range(a + 1, n):
			var key := "%d_%d" % [a, b]
			if existing_pairs.has(key):
				continue
			var d := Vector2(bp.rooms[a]["center"] - bp.rooms[b]["center"]).length()
			if d < 14.0:
				candidates.append({"a": a, "b": b, "dist": d})
	candidates.sort_custom(func(x, y): return x["dist"] < y["dist"])
	for i in range(mini(extras, candidates.size())):
		if rng.randf() < 0.85:
			bp.graph_edges.append({"a": candidates[i]["a"], "b": candidates[i]["b"], "is_mst": false})


static func _carve_corridor(bp: FloorBlueprint, a: Vector2i, b: Vector2i, rng: SeedRNG) -> void:
	var horiz_first := rng.randf() < 0.5
	var cur := a
	if horiz_first:
		while cur.x != b.x:
			_paint_corridor_tile(bp, cur)
			cur.x += 1 if b.x > cur.x else -1
		while cur.y != b.y:
			_paint_corridor_tile(bp, cur)
			cur.y += 1 if b.y > cur.y else -1
	else:
		while cur.y != b.y:
			_paint_corridor_tile(bp, cur)
			cur.y += 1 if b.y > cur.y else -1
		while cur.x != b.x:
			_paint_corridor_tile(bp, cur)
			cur.x += 1 if b.x > cur.x else -1
	_paint_corridor_tile(bp, b)


static func _paint_corridor_tile(bp: FloorBlueprint, c: Vector2i) -> void:
	for dy in range(2):
		for dx in range(2):
			var nx := clampi(c.x + dx, 1, bp.grid_w - 2)
			var ny := clampi(c.y + dy, 1, bp.grid_h - 2)
			if bp.get_cell(nx, ny) == FloorBlueprint.CellType.VOID:
				bp.set_cell(nx, ny, FloorBlueprint.CellType.CORRIDOR)


static func _generate_walls(bp: FloorBlueprint) -> void:
	for y in range(bp.grid_h):
		for x in range(bp.grid_w):
			if bp.get_cell(x, y) != FloorBlueprint.CellType.VOID:
				continue
			var touches_floor := false
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nc := bp.get_cell(x + dx, y + dy)
					if nc == FloorBlueprint.CellType.FLOOR or nc == FloorBlueprint.CellType.CORRIDOR:
						touches_floor = true
						break
				if touches_floor:
					break
			if touches_floor:
				bp.set_cell(x, y, FloorBlueprint.CellType.WALL)


static func _compute_room_depths(bp: FloorBlueprint, start_room: int) -> Array[int]:
	var n := bp.rooms.size()
	var adj: Array = []
	for i in range(n):
		adj.append([])
	for e in bp.graph_edges:
		adj[e["a"]].append(e["b"])
		adj[e["b"]].append(e["a"])
	var depths: Array[int] = []
	depths.resize(n)
	depths.fill(-1)
	var q: Array[int] = [start_room]
	depths[start_room] = 0
	while not q.is_empty():
		var u: int = q.pop_front()
		for v in adj[u]:
			if depths[v] == -1:
				depths[v] = depths[u] + 1
				q.append(v)
	return depths


static func _place_doors_and_key_progression(bp: FloorBlueprint, rng: SeedRNG, exit_room_id: int) -> void:
	# Place a keycard strictly in an earlier room (depth > 0 and depth < exit depth, never exit room)
	var key_id := "floor_%d_keycard" % bp.floor_number
	var exit_depth := int(bp.rooms[exit_room_id]["depth"])
	var key_candidates: Array[int] = []
	for r in bp.rooms:
		var rid := int(r["id"])
		if rid != 0 and rid != exit_room_id and int(r["depth"]) <= maxi(1, exit_depth - 1):
			key_candidates.append(rid)
	if key_candidates.is_empty():
		key_candidates.append(0)
	var key_room_id: int = rng.pick(key_candidates)
	var key_room: Dictionary = bp.rooms[key_room_id]
	var key_pos := bp.cell_to_world(key_room["center"], 0.85)

	bp.rooms[exit_room_id]["locked_key_id"] = key_id
	bp.items.append({
		"item_id": key_id,
		"name": "B%02d 楼层门禁卡" % bp.floor_number,
		"count": 1,
		"category": "key",
		"desc": "用于解锁本层上行楼梯间门禁。",
		"pos": key_pos,
		"room_id": key_room_id,
	})

	# Find corridor-to-room transition cells for doors
	var seen_doors := {}
	for r in bp.rooms:
		var rect: Rect2i = r["rect"]
		var rid := int(r["id"])
		var door_placed_for_room := false
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			for check_y in [rect.position.y - 1, rect.position.y + rect.size.y]:
				if bp.get_cell(x, check_y) == FloorBlueprint.CellType.CORRIDOR:
					var dkey := "%d_%d" % [x, check_y]
					if not seen_doors.has(dkey) and not door_placed_for_room:
						seen_doors[dkey] = true
						door_placed_for_room = true
						bp.set_cell(x, check_y, FloorBlueprint.CellType.DOOR)
						bp.doors.append({
							"cell": Vector2i(x, check_y),
							"horizontal": true,
							"room_a": rid,
							"room_b": -1,
							"locked_key_id": key_id if rid == exit_room_id else "",
							"power_shift": bp.active_anomalies.has("POWER_SHIFT_DOORS") and rid != 0 and rid != exit_room_id and rng.randf() < 0.35,
						})
		if not door_placed_for_room:
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for check_x in [rect.position.x - 1, rect.position.x + rect.size.x]:
					if bp.get_cell(check_x, y) == FloorBlueprint.CellType.CORRIDOR:
						var dkey := "%d_%d" % [check_x, y]
						if not seen_doors.has(dkey) and not door_placed_for_room:
							seen_doors[dkey] = true
							door_placed_for_room = true
							bp.set_cell(check_x, y, FloorBlueprint.CellType.DOOR)
							bp.doors.append({
								"cell": Vector2i(check_x, y),
								"horizontal": false,
								"room_a": rid,
								"room_b": -1,
								"locked_key_id": key_id if rid == exit_room_id else "",
								"power_shift": bp.active_anomalies.has("POWER_SHIFT_DOORS") and rid != 0 and rid != exit_room_id and rng.randf() < 0.35,
							})


static func _apply_cellular_features(bp: FloorBlueprint, theme_id: String, rng: SeedRNG) -> void:
	if theme_id != "POOL" and theme_id != "SURREAL":
		return
	var target_type := FloorBlueprint.CellType.WATER if theme_id == "POOL" else FloorBlueprint.CellType.ANOMALY
	# Seed cellular automata inside non-spawn/non-exit rooms
	var temp := PackedByteArray()
	temp.resize(bp.grid_w * bp.grid_h)
	temp.fill(0)
	for r in bp.rooms:
		if r["is_spawn"] or r["is_exit"]:
			continue
		var rect: Rect2i = r["rect"]
		if rect.size.x < 5 or rect.size.y < 5:
			continue
		for y in range(rect.position.y + 1, rect.position.y + rect.size.y - 1):
			for x in range(rect.position.x + 1, rect.position.x + rect.size.x - 1):
				if rng.randf() < (0.72 if theme_id == "POOL" else 0.45):
					temp[y * bp.grid_w + x] = 1
	# 2 cellular smoothing passes
	for _pass in range(2):
		var nxt := temp.duplicate()
		for y in range(1, bp.grid_h - 1):
			for x in range(1, bp.grid_w - 1):
				var cnt := 0
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						if temp[(y + dy) * bp.grid_w + (x + dx)] == 1:
							cnt += 1
				nxt[y * bp.grid_w + x] = 1 if cnt >= 5 else 0
		temp = nxt

	for y in range(bp.grid_h):
		for x in range(bp.grid_w):
			if temp[y * bp.grid_w + x] == 1 and bp.get_cell(x, y) == FloorBlueprint.CellType.FLOOR:
				bp.set_cell(x, y, target_type)


static func _populate_furniture_and_props(bp: FloorBlueprint, theme_id: String, rng: SeedRNG) -> void:
	# Collect doorway world positions so furniture NEVER blocks any doorway!
	var door_worlds: Array[Vector3] = []
	for d in bp.doors:
		door_worlds.append(bp.cell_to_world(d["cell"]))

	var placed_aabbs: Array[Rect2] = []
	var need_breaker := theme_id in ["DATACENTER", "MAINTENANCE"] or bp.active_anomalies.has("POWER_CONTAINMENT") or bp.active_anomalies.has("POWER_SHIFT_DOORS")
	var breaker_placed := false

	for r in bp.rooms:
		var rid := int(r["id"])
		var rect: Rect2i = r["rect"]
		var rtype := str(r["room_type"])
		var center_w := bp.cell_to_world(r["center"])

		# Security CCTV in ~45% of rooms (feeds Building Awareness system)
		if not r["is_exit"] and (rid == 0 or rng.randf() < 0.48):
			var cam_pos := Vector3((rect.position.x + 0.5) * bp.cell_size, bp.ceiling_height - 0.45, (rect.position.y + 0.5) * bp.cell_size)
			bp.cctv_nodes.append({"pos": cam_pos, "room_id": rid})

		if r["is_spawn"]:
			# Spawn arrival hall: keep center spawn clear, furnish perimeter walls authentically!
			bp.interactables.append({
				"kind": "floor_plaque",
				"pos": Vector3((rect.position.x + 0.3) * bp.cell_size, 1.5, center_w.z),
				"rot_y": PI * 0.5,
				"room_id": rid,
				"data": {"label": bp.displayed_floor_label, "true_floor": bp.floor_number},
			})
			var sp_x0 := (rect.position.x + 0.9) * bp.cell_size
			var sp_x1 := (rect.position.x + rect.size.x - 0.9) * bp.cell_size
			var sp_z0 := (rect.position.y + 0.9) * bp.cell_size
			var sp_z1 := (rect.position.y + rect.size.y - 0.9) * bp.cell_size
			var spawn_cands: Array[Dictionary] = []
			if theme_id == "POOL":
				spawn_cands.append({"kind": "pool_pillar", "pos": Vector3(sp_x0, 0.0, sp_z0), "rot_y": 0.0, "size": Vector2(0.75, 0.75)})
				spawn_cands.append({"kind": "lounge_chair", "pos": Vector3(sp_x1, 0.0, sp_z0), "rot_y": -0.6, "size": Vector2(0.85, 0.85)})
				spawn_cands.append({"kind": "potted_plant", "pos": Vector3(sp_x0, 0.0, sp_z1), "rot_y": 0.0, "size": Vector2(0.75, 0.75)})
			elif theme_id == "DATACENTER":
				spawn_cands.append({"kind": "server_rack", "pos": Vector3(sp_x0, 0.0, sp_z0), "rot_y": 0.0, "size": Vector2(0.95, 1.05)})
				spawn_cands.append({"kind": "office_desk", "pos": Vector3(sp_x1 - 0.3, 0.0, sp_z0 + 0.2), "rot_y": PI, "size": Vector2(1.5, 0.85)})
			else:
				spawn_cands.append({"kind": "office_desk", "pos": Vector3(sp_x1 - 0.3, 0.0, sp_z0 + 0.2), "rot_y": 0.0, "size": Vector2(1.6, 0.9)})
				spawn_cands.append({"kind": "laptop", "pos": Vector3(sp_x1 - 0.2, 0.78, sp_z0 + 0.2), "rot_y": 0.0, "size": Vector2(0.4, 0.35), "elevated": true})
				spawn_cands.append({"kind": "desk_lamp", "pos": Vector3(sp_x1 - 0.8, 0.78, sp_z0 + 0.1), "rot_y": 0.5, "size": Vector2(0.3, 0.3), "elevated": true})
				spawn_cands.append({"kind": "filing_cabinet", "pos": Vector3(sp_x0, 0.0, sp_z0), "rot_y": 0.0, "size": Vector2(0.75, 0.75)})
				spawn_cands.append({"kind": "potted_plant", "pos": Vector3(sp_x0, 0.0, sp_z1), "rot_y": 0.0, "size": Vector2(0.75, 0.75)})
				spawn_cands.append({"kind": "printer_unit", "pos": Vector3(sp_x1, 0.0, sp_z1), "rot_y": PI, "size": Vector2(0.8, 0.75)})
			for sc in spawn_cands:
				var sp_pos: Vector3 = sc["pos"]
				if Vector2(sp_pos.x - center_w.x, sp_pos.z - center_w.z).length() < 1.65:
					continue
				var bdoor := false
				for dw in door_worlds:
					if Vector2(sp_pos.x - dw.x, sp_pos.z - dw.z).length() < 2.05:
						bdoor = true
						break
				if not bdoor:
					bp.furniture.append({
						"kind": sc["kind"], "pos": sp_pos, "rot_y": sc["rot_y"],
						"room_id": rid, "size": sc["size"], "is_mimic_candidate": false,
					})
			continue

		if r["is_exit"]:
			# Upward Stairwell Portal
			bp.interactables.append({
				"kind": "exit_stairwell",
				"pos": center_w,
				"rot_y": 0.0,
				"room_id": rid,
				"data": {"locked_key_id": r["locked_key_id"], "target_floor": bp.floor_number + 1},
			})
			continue

		# Place Power Breaker in one non-spawn room when required
		if need_breaker and not breaker_placed:
			var bpos := Vector3((rect.position.x + 0.35) * bp.cell_size, 1.35, center_w.z)
			bp.interactables.append({
				"kind": "power_breaker",
				"pos": bpos,
				"rot_y": PI * 0.5,
				"room_id": rid,
				"data": {"restored": false},
			})
			bp.has_power_breaker = true
			breaker_placed = true

		# Place room-type-authentic furniture using strict clearance constraints
		var inner_x0 := (rect.position.x + 1.0) * bp.cell_size
		var inner_x1 := (rect.position.x + rect.size.x - 1.0) * bp.cell_size
		var inner_z0 := (rect.position.y + 1.0) * bp.cell_size
		var inner_z1 := (rect.position.y + rect.size.y - 1.0) * bp.cell_size

		var candidates: Array[Dictionary] = []
		if FACILITY_LAYOUT.ROOM_KINDS.has(rtype):
			continue
		match rtype:
			"cubicle_bullpen", "executive_office", "inverted_office":
				candidates.append({"kind": "office_desk", "pos": center_w, "rot_y": 0.0, "size": Vector2(1.7, 0.95), "mimic": true})
				candidates.append({"kind": "lounge_chair", "pos": center_w + Vector3(0.0, 0.0, 1.05), "rot_y": PI, "size": Vector2(0.8, 0.8), "mimic": true})
				candidates.append({"kind": "laptop", "pos": center_w + Vector3(0.1, 0.78, -0.05), "rot_y": 0.0, "size": Vector2(0.4, 0.35), "mimic": false, "elevated": true})
				candidates.append({"kind": "desk_lamp", "pos": center_w + Vector3(-0.55, 0.78, -0.15), "rot_y": 0.4, "size": Vector2(0.3, 0.3), "mimic": false, "elevated": true})
				candidates.append({"kind": "filing_cabinet", "pos": Vector3(inner_x0, 0.0, inner_z0), "rot_y": 0.0, "size": Vector2(0.75, 0.75), "mimic": true})
				if rng.randf() < 0.65:
					bp.interactables.append({"kind": "office_terminal", "pos": center_w + Vector3(0.0, 0.8, 0.0), "rot_y": 0.0, "room_id": rid, "data": {"floor": bp.floor_number, "room": r["name"]}})
			"conference_room", "cafeteria", "reading_room":
				candidates.append({"kind": "conference_table", "pos": center_w, "rot_y": 0.0, "size": Vector2(2.6, 1.25), "mimic": false})
				candidates.append({"kind": "lounge_chair", "pos": center_w + Vector3(-0.9, 0.0, -1.1), "rot_y": 0.0, "size": Vector2(0.75, 0.75), "mimic": true})
				candidates.append({"kind": "lounge_chair", "pos": center_w + Vector3(0.9, 0.0, 1.1), "rot_y": PI, "size": Vector2(0.75, 0.75), "mimic": false})
				candidates.append({"kind": "potted_plant", "pos": Vector3(inner_x1, 0.0, inner_z0), "rot_y": 0.0, "size": Vector2(0.7, 0.7), "mimic": false})
			"archive_stacks", "storage_room", "boiler_bay":
				candidates.append({"kind": "storage_rack", "pos": center_w + Vector3(-1.3, 0.0, 0.0), "rot_y": 0.0, "size": Vector2(1.4, 0.7), "mimic": false})
				candidates.append({"kind": "storage_rack", "pos": center_w + Vector3(1.3, 0.0, 0.0), "rot_y": PI, "size": Vector2(1.4, 0.7), "mimic": false})
				candidates.append({"kind": "filing_cabinet", "pos": Vector3(inner_x0, 0.0, inner_z1), "rot_y": 0.0, "size": Vector2(0.75, 0.75), "mimic": true})
			"server_hall", "electrical_room", "control_room":
				candidates.append({"kind": "server_rack", "pos": center_w + Vector3(-1.4, 0.0, 0.0), "rot_y": 0.0, "size": Vector2(0.9, 1.1), "mimic": false})
				candidates.append({"kind": "server_rack", "pos": center_w + Vector3(1.4, 0.0, 0.0), "rot_y": PI, "size": Vector2(0.9, 1.1), "mimic": false})
				candidates.append({"kind": "office_desk", "pos": Vector3(inner_x0 + 0.5, 0.0, inner_z0 + 0.4), "rot_y": 0.0, "size": Vector2(1.5, 0.85), "mimic": false})
				bp.interactables.append({"kind": "office_terminal", "pos": Vector3(inner_x0 + 0.5, 0.8, inner_z0 + 0.4), "rot_y": 0.0, "room_id": rid, "data": {"floor": bp.floor_number, "room": r["name"]}})
			"pool_basin", "water_treatment", "flooded_hall":
				candidates.append({"kind": "pool_pillar", "pos": Vector3(inner_x0, 0.0, inner_z0), "rot_y": 0.0, "size": Vector2(0.7, 0.7), "mimic": false})
				candidates.append({"kind": "pool_pillar", "pos": Vector3(inner_x1, 0.0, inner_z1), "rot_y": 0.0, "size": Vector2(0.7, 0.7), "mimic": false})
				candidates.append({"kind": "lounge_chair", "pos": Vector3(inner_x1, 0.0, inner_z0), "rot_y": -PI * 0.5, "size": Vector2(0.8, 0.8), "mimic": false})
			"conservatory_bed", "hydroponics", "botanical_lab":
				candidates.append({"kind": "potted_plant", "pos": center_w + Vector3(-1.1, 0.0, -0.8), "rot_y": 0.0, "size": Vector2(0.85, 0.85), "mimic": false})
				candidates.append({"kind": "potted_plant", "pos": center_w + Vector3(1.1, 0.0, 0.8), "rot_y": 1.2, "size": Vector2(0.85, 0.85), "mimic": false})
				candidates.append({"kind": "office_desk", "pos": Vector3(inner_x0 + 0.4, 0.0, inner_z0 + 0.4), "rot_y": 0.0, "size": Vector2(1.5, 0.85), "mimic": true})
			_:
				candidates.append({"kind": "lounge_chair", "pos": center_w + Vector3(-1.0, 0.0, 0.0), "rot_y": 0.5, "size": Vector2(0.8, 0.8), "mimic": true})
				candidates.append({"kind": "potted_plant", "pos": Vector3(inner_x0, 0.0, inner_z0), "rot_y": 0.0, "size": Vector2(0.75, 0.75), "mimic": false})
				candidates.append({"kind": "printer_unit", "pos": Vector3(inner_x1, 0.0, inner_z1), "rot_y": PI, "size": Vector2(0.8, 0.75), "mimic": false})

		# Validate each candidate against room interior, doorway clearance, and overlap
		var room_inner_bounds := Rect2(
			(rect.position.x + 0.45) * bp.cell_size,
			(rect.position.y + 0.45) * bp.cell_size,
			maxf(0.5, (rect.size.x - 0.9) * bp.cell_size),
			maxf(0.5, (rect.size.y - 0.9) * bp.cell_size)
		)
		for cand in candidates:
			var pos: Vector3 = cand["pos"]
			var sz: Vector2 = cand["size"]
			var box := Rect2(pos.x - sz.x * 0.5, pos.z - sz.y * 0.5, sz.x, sz.y)
			if not room_inner_bounds.encloses(box):
				continue
			var blocks_door := false
			for dw in door_worlds:
				if Vector2(pos.x - dw.x, pos.z - dw.z).length() < 2.05:
					blocks_door = true
					break
			if blocks_door:
				continue
			if not cand.get("elevated", false):
				var overlaps := false
				for prev in placed_aabbs:
					if prev.grow(0.18).intersects(box):
						overlaps = true
						break
				if overlaps:
					continue
				placed_aabbs.append(box)
			bp.furniture.append({
				"kind": cand["kind"],
				"pos": pos,
				"rot_y": cand["rot_y"],
				"room_id": rid,
				"size": sz,
				"is_mimic_candidate": cand.get("mimic", false),
			})


static func _populate_items_and_enemies(bp: FloorBlueprint, theme: Dictionary, rng: SeedRNG) -> void:
	var item_pool := [
		{"id": "bandage", "name": "急救绷带", "count": 1, "cat": "medical", "desc": "止血并恢复 35 点生命值。"},
		{"id": "adrenaline", "name": "肾上腺素", "count": 1, "cat": "stim", "desc": "恢复耐力与镇定。"},
		{"id": "ration", "name": "压缩口粮", "count": 1, "cat": "food", "desc": "恢复生命值与镇定。"},
		{"id": "battery", "name": "锂电池", "count": 1, "cat": "tool", "desc": "补充手电筒电量。"},
		{"id": "ammo_9mm", "name": "9mm 弹匣", "count": 6, "cat": "ammo", "desc": "调查局制式手枪弹药。"},
		{"id": "anomaly_sample", "name": "异常样本结晶", "count": 1, "cat": "research", "desc": "记录异常空间波动的研究样本。"},
	]



	for r in bp.rooms:
		var rid := int(r["id"])
		var center_w := bp.cell_to_world(r["center"])

		# Supply pickup in ~55% of non-spawn rooms
		if not r["is_spawn"] and rng.randf() < 0.58:
			var it: Dictionary = rng.pick(item_pool)
			var offset := Vector3(rng.randf_range(-1.2, 1.2), 0.35, rng.randf_range(-1.2, 1.2))
			bp.items.append({
				"item_id": it["id"],
				"name": it["name"],
				"count": it["count"],
				"category": it["cat"],
				"desc": it["desc"],
				"pos": center_w + offset,
				"room_id": rid,
			})


	# Ecology and supply now have separate random streams. A second threat does
	# not inadvertently change whether the next room supplies a medical item.
	var encounter_rng:=SeedRNG.new(bp.seed_hash,bp.floor_number,bp.generator_version,7281)
	_place_encounters(bp,theme,encounter_rng)


static func _place_encounters(bp:FloorBlueprint, theme:Dictionary, rng:SeedRNG) -> void:
	var spawn_world:=bp.cell_to_world(bp.spawn_cell)
	var pool:Array=theme.get("enemies",["auditor"]).duplicate()
	var eligible:Array[Dictionary]=[]
	var target_total:=clampi(3+(bp.floor_number-1)/2,3,9)
	for room in bp.rooms:
		if room["is_spawn"] or room["is_exit"]:continue
		var good:=_encounter_sites(bp,room,spawn_world)
		if not good.is_empty():
			eligible.append({"room":room,"points":good})
	if eligible.is_empty() or pool.is_empty():return
	rng.shuffle(eligible)
	var specialist:=""
	if bp.theme_id=="GREENHOUSE":
		specialist="hedge_guest"
	elif bp.theme_id=="POOL":
		specialist="echo_guest"
	if specialist!="":
		pool.append(specialist);pool.append(specialist)
		# Feature the local creature first in a room with the relevant cover.
		for i in eligible.size():
			var room_type:String=eligible[i]["room"]["room_type"]
			if (specialist=="hedge_guest" and room_type in ["conservatory_bed","hydroponics","botanical_lab"]) or (specialist=="echo_guest" and room_type in ["flooded_hall","pool_basin","water_treatment"]):
				var first:=eligible.pop_at(i) as Dictionary
				eligible.push_front(first)
				break
	# Spread two initial encounters across the route, then fill the busier
	# middle. No unit ever occupies the spawn room, exit or door swing.
	for i in target_total:
		var slot:int=i%eligible.size()
		var room:Dictionary=eligible[slot]["room"]
		var points:Array=eligible[slot]["points"]
		if points.is_empty():continue
		var room_id:int=room["id"]
		var enemy_kind:=str(rng.pick(pool))
		if i==0 and specialist!="":
			enemy_kind=specialist
		elif i==(1 if specialist!="" else 0):
			if bp.active_anomalies.has("WEEPING_OBSERVER"):
				enemy_kind="observer"
			elif bp.active_anomalies.has("SOUND_HUNTER"):
				enemy_kind="ceiling_stalker"
		if enemy_kind==specialist and i>0 and (room["room_type"]=="storage_room" or room["room_type"]=="locker_room"):
			enemy_kind="auditor"
		var selected:=_select_encounter_site(bp,room_id,points,enemy_kind,rng)
		if not selected.is_finite():continue
		var patrol:Array[Vector3]=[selected]
		for j in mini(3,points.size()):
			var next:Vector3=points[(j*5+i)%points.size()]
			if next.distance_to(selected)>2.5:patrol.append(next)
		bp.enemies.append({"kind":enemy_kind,"pos":selected,"room_id":room_id,"patrol_points":patrol})
		for j in range(points.size()-1,-1,-1):
			if points[j].distance_to(selected)<5.0:points.remove_at(j)


static func _encounter_sites(bp: FloorBlueprint, room:Dictionary, spawn_world:Vector3) -> Array[Vector3]:
	var out:Array[Vector3]=[]
	var rid:int=room["id"]
	var rect:Rect2i=room["rect"]
	var obstacles:Array[Rect2]=[]
	for piece in bp.furniture:
		if int(piece.get("room_id",-1))!=rid:continue
		var at:Vector3=piece["pos"];var size:Vector2=piece.get("size",Vector2.ONE)
		if at.y<.6:obstacles.append(Rect2(Vector2(at.x,at.z)-size*.5,size).grow(.52))
	var door_points:Array[Vector3]=[]
	for door in bp.doors:
		door_points.append(bp.cell_to_world(door["cell"]))
	var service_points:Array[Vector3]=[bp.cell_to_world(bp.exit_cell)]
	for thing in bp.interactables:
		if int(thing.get("room_id",-1))==rid and thing.get("kind","") in ["power_breaker","security_terminal","exit_stairwell","boss_breaker"]:
			service_points.append(thing["pos"])
	for pickup in bp.items:
		if int(pickup.get("room_id",-1))==rid and pickup.get("category","")=="key":
			service_points.append(pickup["pos"])
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			if bp.get_room_at(x,y)!=rid or bp.get_cell(x,y) not in [FloorBlueprint.CellType.FLOOR,FloorBlueprint.CellType.WATER,FloorBlueprint.CellType.ANOMALY]:continue
			var base:=bp.cell_to_world(Vector2i(x,y),.035)
			# Sub-tile offsets allow a believable hide beside plants or a shelf,
			# while keeping the capsule out of its collision footprint.
			for offset in [Vector2.ZERO,Vector2(.56,.34),Vector2(-.46,.43)]:
				var at:=base+Vector3(offset.x,0,offset.y)
				if at.distance_to(spawn_world)<12.75:continue
				var clogged:=false
				for rect2 in obstacles:
					if rect2.has_point(Vector2(at.x,at.z)):
						clogged=true;break
				if clogged:continue
				for door in door_points:
					if door.distance_to(at)<1.75:
						clogged=true;break
				if clogged:continue
				for point in service_points:
					if point.distance_to(at)<1.6:
						clogged=true;break
				if not clogged:out.append(at)
	return out


static func _select_encounter_site(bp:FloorBlueprint,rid:int,points:Array,kind:String,rng:SeedRNG)->Vector3:
	var best:=Vector3(INF,INF,INF)
	var quality:float=-INF
	for point:Vector3 in points:
		var score:=rng.randf()
		if kind=="hedge_guest" or kind=="mimic":
			var near:=5.4
			for piece in bp.furniture:
				if int(piece.get("room_id",-1))!=rid:continue
				var code:String=piece["kind"]
				if (kind=="hedge_guest" and ("plant" in code or "planter" in code or "grass" in code or "meadow" in code or "fern" in code)) or (kind=="mimic" and ("rack" in code or "file" in code or "cabinet" in code)):
					var p:Vector3=piece["pos"]
					near=minf(near,point.distance_to(p))
			score-=absf(near-1.00)*.64
		elif kind=="echo_guest":
			var ij:=bp.world_to_cell(point)
			if bp.get_cell(ij.x,ij.y)==FloorBlueprint.CellType.WATER:score+=.85
		if score>quality:
			quality=score;best=point
	return best


static func _build_safe_floor_layout(bp: FloorBlueprint, _rng: SeedRNG) -> void:
	bp.init_grid(18, 16, bp.cell_size)
	var rooms_spec := [
		{"rect": Rect2i(2, 5, 5, 6), "type": "safe_lounge", "name": "安全休息室 (Safe Lounge)", "spawn": true, "exit": false},
		{"rect": Rect2i(8, 3, 7, 10), "type": "supply_warehouse", "name": "补给仓库 (Supply Warehouse)", "spawn": false, "exit": false},
		{"rect": Rect2i(11, 13, 4, 2), "type": "stairwell_exit", "name": "上行楼梯间 (Exit Stairwell)", "spawn": false, "exit": true},
	]
	for i in range(rooms_spec.size()):
		var rs: Dictionary = rooms_spec[i]
		var r: Rect2i = rs["rect"]
		var c := Vector2i(r.position.x + r.size.x / 2, r.position.y + r.size.y / 2)
		bp.rooms.append({
			"id": i, "rect": r, "center": c, "room_type": rs["type"], "name": rs["name"],
			"depth": i, "is_spawn": rs["spawn"], "is_exit": rs["exit"], "locked_key_id": "",
		})
		for y in range(r.position.y, r.position.y + r.size.y):
			for x in range(r.position.x, r.position.x + r.size.x):
				bp.set_cell(x, y, FloorBlueprint.CellType.FLOOR)
				bp.set_room_at(x, y, i)

	# Connect Safe Lounge <-> Supply Warehouse <-> Exit
	for x in range(6, 9):
		bp.set_cell(x, 7, FloorBlueprint.CellType.CORRIDOR)
		bp.set_cell(x, 8, FloorBlueprint.CellType.CORRIDOR)
	bp.set_cell(12, 12, FloorBlueprint.CellType.CORRIDOR)
	bp.set_cell(13, 12, FloorBlueprint.CellType.CORRIDOR)
	bp.graph_edges.append({"a": 0, "b": 1, "is_mst": true})
	bp.graph_edges.append({"a": 1, "b": 2, "is_mst": true})
	bp.spawn_cell = bp.rooms[0]["center"]
	bp.exit_cell = bp.rooms[2]["center"]
	_generate_walls(bp)

	# Rich Safe Floor Supplies: Bandages, Adrenaline, Ration, Batteries, Ammo, Save Terminal
	var wh_center := bp.cell_to_world(bp.rooms[1]["center"])
	bp.furniture.append({"kind": "storage_rack", "pos": wh_center + Vector3(-4.0, 0.0, -3.5), "rot_y": 0.0, "room_id": 1, "size": Vector2(1.4, 0.7), "is_mimic_candidate": false})
	bp.furniture.append({"kind": "storage_rack", "pos": wh_center + Vector3(4.0, 0.0, -3.5), "rot_y": PI, "room_id": 1, "size": Vector2(1.4, 0.7), "is_mimic_candidate": false})
	bp.furniture.append({"kind": "office_desk", "pos": wh_center + Vector3(0.0, 0.0, -4.2), "rot_y": 0.0, "room_id": 1, "size": Vector2(1.7, 0.9), "is_mimic_candidate": false})
	bp.furniture.append({"kind": "lounge_chair", "pos": bp.cell_to_world(bp.spawn_cell) + Vector3(-2.5, 0.0, -2.5), "rot_y": 0.6, "room_id": 0, "size": Vector2(0.8, 0.8), "is_mimic_candidate": false})

	bp.interactables.append({"kind": "save_terminal", "pos": wh_center + Vector3(0.0, 0.85, -4.2), "rot_y": 0.0, "room_id": 1, "data": {"floor": bp.floor_number}})
	bp.interactables.append({"kind": "exit_stairwell", "pos": bp.cell_to_world(bp.exit_cell), "rot_y": 0.0, "room_id": 2, "data": {"locked_key_id": "", "target_floor": bp.floor_number + 1}})

	bp.items.append({"item_id": "c4", "name": "C4", "count": 2, "category": "utility",
		"desc": "[7] 装备、左键投掷，落地后 [B] 引爆。",
		"pos": wh_center + Vector3(0.0, 0.0, 0.88), "room_id": 1})
	var supply_specs := [
		["bandage", "急救绷带", 2, "medical", Vector3(-2.2, 0.35, -1.5)],
		["adrenaline", "肾上腺素", 2, "stim", Vector3(0.0, 0.35, -1.5)],
		["ration", "压缩口粮", 2, "food", Vector3(2.2, 0.35, -1.5)],
		["battery", "锂电池", 2, "tool", Vector3(-2.2, 0.35, 1.5)],
		["ammo_9mm", "9mm 弹药箱", 12, "ammo", Vector3(2.2, 0.35, 1.5)],
		["scoped_rifle", "巡检狙击枪", 1, "ranged", Vector3(0.0, 0.50, 2.27)],
		["ammo_rifle", "狙击备弹", 6, "ammo", Vector3(0.95, 0.36, 2.27)],
	]
	for sp in supply_specs:
		bp.items.append({
			"item_id": sp[0], "name": sp[1], "count": sp[2], "category": sp[3],
			"desc": "按 [6] 装备，长按左键开镜，松开发射。" if sp[0] == "scoped_rifle" else "补给层仓库物资。", "pos": wh_center + sp[4], "room_id": 1,
		})


static func _build_boss_floor_layout(bp: FloorBlueprint, _rng: SeedRNG) -> void:
	bp.init_grid(22, 22, bp.cell_size)
	var arena := Rect2i(3, 3, 16, 16)
	bp.rooms.append({
		"id": 0, "rect": arena, "center": Vector2i(11, 11),
		"room_type": "boss_arena", "name": "顶层审计厅 (Executive Audit Sanctum)",
		"depth": 0, "is_spawn": true, "is_exit": true, "locked_key_id": "",
	})
	for y in range(arena.position.y, arena.position.y + arena.size.y):
		for x in range(arena.position.x, arena.position.x + arena.size.x):
			bp.set_cell(x, y, FloorBlueprint.CellType.FLOOR)
			bp.set_room_at(x, y, 0)
	bp.spawn_cell = Vector2i(11, 17)
	bp.exit_cell = Vector2i(11, 4)
	_generate_walls(bp)

	# 4 monumental modernist pillars for cover + 3 Circuit Breakers for Boss Phase 2 mechanic!
	var pillar_cells := [Vector2i(7, 7), Vector2i(15, 7), Vector2i(7, 15), Vector2i(15, 15)]
	for pc in pillar_cells:
		bp.furniture.append({"kind": "pool_pillar", "pos": bp.cell_to_world(pc), "rot_y": 0.0, "room_id": 0, "size": Vector2(1.1, 1.1), "is_mimic_candidate": false})

	var breaker_cells := [Vector2i(4, 11), Vector2i(18, 11), Vector2i(11, 4)]
	for idx in range(breaker_cells.size()):
		bp.interactables.append({
			"kind": "boss_breaker",
			"pos": bp.cell_to_world(breaker_cells[idx], 1.3),
			"rot_y": 0.0,
			"room_id": 0,
			"data": {"breaker_index": idx, "activated": false},
		})
	bp.has_power_breaker = true

	# Boss spawns at north-center (>= 15m from player spawn!)
	var boss_pos := bp.cell_to_world(Vector2i(11, 8))
	bp.enemies.append({
		"kind": "boss_chief_auditor",
		"pos": boss_pos,
		"room_id": 0,
		"patrol_points": [boss_pos],
	})

	# Exit / Extraction portal activates upon Boss defeat
	bp.interactables.append({
		"kind": "boss_exit_portal",
		"pos": bp.cell_to_world(bp.exit_cell),
		"rot_y": 0.0,
		"room_id": 0,
		"data": {"target_floor": bp.floor_number + 1, "boss_floor": bp.floor_number},
	})

	# Emergency tactical supplies at south corners
	bp.items.append({"item_id": "ammo_9mm", "name": "9mm 战术弹药", "count": 12, "category": "ammo", "desc": "应对审计官的紧急弹药。", "pos": bp.cell_to_world(Vector2i(5, 17), 0.35), "room_id": 0})
	bp.items.append({"item_id": "bandage", "name": "急救绷带", "count": 2, "category": "medical", "desc": "紧急医疗包。", "pos": bp.cell_to_world(Vector2i(17, 17), 0.35), "room_id": 0})


static func _emergency_connect(bp: FloorBlueprint) -> void:
	# Carve direct guaranteed corridor between spawn and exit
	var cur := bp.spawn_cell
	while cur.x != bp.exit_cell.x:
		bp.set_cell(cur.x, cur.y, FloorBlueprint.CellType.CORRIDOR)
		cur.x += 1 if bp.exit_cell.x > cur.x else -1
	while cur.y != bp.exit_cell.y:
		bp.set_cell(cur.x, cur.y, FloorBlueprint.CellType.CORRIDOR)
		cur.y += 1 if bp.exit_cell.y > cur.y else -1
	bp.set_cell(bp.exit_cell.x, bp.exit_cell.y, FloorBlueprint.CellType.FLOOR)
	_generate_walls(bp)


static func _verify_blueprint(bp: FloorBlueprint) -> void:
	var visited := {}
	var q: Array[Vector2i] = []
	if bp.is_walkable(bp.spawn_cell.x, bp.spawn_cell.y):
		q.append(bp.spawn_cell)
		visited[bp.spawn_cell] = true

	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in dirs:
			var nc: Vector2i = c + d
			if bp.in_bounds(nc.x, nc.y) and not visited.has(nc) and bp.is_walkable(nc.x, nc.y):
				visited[nc] = true
				q.append(nc)

	var all_rooms_ok := true
	for r in bp.rooms:
		if not visited.has(r["center"]):
			all_rooms_ok = false
			break

	var exit_ok := visited.has(bp.exit_cell)

	# Verify key-before-lock: key item must be reachable WITHOUT crossing any locked door
	var key_order_ok := true
	var locked_cells := {}
	for dr in bp.doors:
		if str(dr["locked_key_id"]) != "":
			locked_cells[dr["cell"]] = true
	if not locked_cells.is_empty():
		var vis_unlocked := {}
		var q2: Array[Vector2i] = [bp.spawn_cell]
		vis_unlocked[bp.spawn_cell] = true
		while not q2.is_empty():
			var c: Vector2i = q2.pop_front()
			for d in dirs:
				var nc: Vector2i = c + d
				if bp.in_bounds(nc.x, nc.y) and not vis_unlocked.has(nc) and not locked_cells.has(nc) and bp.is_walkable(nc.x, nc.y):
					vis_unlocked[nc] = true
					q2.append(nc)
		for it in bp.items:
			if it["category"] == "key":
				var ic := bp.world_to_cell(it["pos"])
				if not vis_unlocked.has(ic):
					key_order_ok = false

	# Verify spawn safety (no enemy within 9.5m of spawn)
	var spawn_world := bp.cell_to_world(bp.spawn_cell)
	var spawn_safe := true
	for en in bp.enemies:
		if Vector3(en["pos"]).distance_to(spawn_world) < 9.5:
			spawn_safe = false
			break

	# Verify no furniture overlaps doors
	var furn_clear := true
	for f in bp.furniture:
		var fp: Vector3 = f["pos"]
		for dr in bp.doors:
			var dw := bp.cell_to_world(dr["cell"])
			if Vector2(fp.x - dw.x, fp.z - dw.z).length() < 1.5:
				furn_clear = false
				break

	bp.verification["reachable_cells"] = visited.size()
	bp.verification["all_rooms_reachable"] = all_rooms_ok
	bp.verification["exit_reachable"] = exit_ok
	bp.verification["key_order_valid"] = key_order_ok
	bp.verification["spawn_safe"] = spawn_safe
	bp.verification["furniture_clear"] = furn_clear
	bp.verification["bfs_ok"] = all_rooms_ok and exit_ok and key_order_ok and furn_clear


static func _pretty_room_name(rtype: String, rid: int) -> String:
	var names := {
		"cubicle_bullpen": "开放办公区",
		"executive_office": "主管办公室",
		"conference_room": "会议室",
		"pantry": "茶水间",
		"restroom": "洗手间",
		"archive_stacks": "档案室",
		"storage_room": "储藏室",
		"reading_room": "阅览室",
		"server_hall": "服务器机房",
		"electrical_room": "配电室",
		"control_room": "监控控制室",
		"cafeteria": "员工餐厅",
		"retail_gallery": "商业连廊",
		"atrium_lounge": "中庭休息区",
		"pool_basin": "室内泳池",
		"water_treatment": "水处理设施",
		"locker_room": "更衣室",
		"flooded_hall": "浸水大厅",
		"conservatory_bed": "温室花房",
		"hydroponics": "水培栽培室",
		"botanical_lab": "植物实验室",
		"boiler_bay": "锅炉维护间",
		"pipe_corridor": "管线检修道",
		"anomaly_chamber": "异常空间腔室",
		"inverted_office": "错位办公厅",
		"endless_colonnade": "无尽柱廊",
		"mirror_hall": "镜面回廊",
		"research_lab": "科研实验室",
		"isolation_suite": "样本隔离室",
		"instrument_room": "精密仪器室",
		"interrogation_room": "审讯室",
		"morgue": "停尸房",
		"observation_room": "观察记录室",
		"evidence_room": "证物库",
	}
	return "%s #%02d" % [names.get(rtype, "未知区域"), rid + 1]
