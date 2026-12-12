extends RefCounted
## Candidate plans, in metres, authored as functional groups instead of scatter.
## Floors/door access/physical collision are checked by DreamRoomLayout.
const OFFICE_ROLES := ["cubicle_bullpen", "executive_office", "inverted_office"]
const DESK_SIZE := Vector2(1.58, .80)
const CHAIR_SIZE := Vector2(.59, .59)
const STALL_PITCH := 1.76
const STALL_DEPTH := 1.76
const PARTITION_DEPTH := .055
const DOOR_WIDTH := .70
const DOOR_SWING := deg_to_rad(64.0)
const RESTROOM_STYLES := [
	["restroom_partition", "restroom_stall_door", 6.0],
	["restroom_partition_cream", "restroom_stall_door_cream", 3.0],
	["restroom_partition_gray", "restroom_stall_door_gray", 2.0],
]
const OFFICE_WEIGHTS := {
	"cubicle_bullpen":{"bank":8.0,"team":5.0,"visitor":1.0},
	"executive_office":{"bank":2.0,"team":1.0,"visitor":8.0},
	"inverted_office":{"bank":3.0,"team":8.0,"visitor":2.0},
}
const FURNISHING_WEIGHTS := {
	"conference_room":{"conference_table":9.0,"chair":7.0,"side_table":3.0},
	"reading_room":{"conference_table":3.0,"chair":7.0,"side_table":9.0},
	"archive_stacks":{"archive_shelf":9.0,"archive_crate":3.0},
	"storage_room":{"archive_shelf":7.0,"archive_crate":6.0},
	"supply_warehouse":{"archive_shelf":8.0,"archive_crate":6.0},
	"server_hall":{"server_rack":9.0,"":3.0},
	"electrical_room":{"server_rack":8.0,"":2.0},
	"control_room":{"server_rack":5.0,"":9.0},
	"pantry":{"archive_cabinet":9.0,"trash_can":7.0,"coffee_table":3.0},
	"retail_gallery":{"coffee_table":6.0,"lounge_chair":8.0,"plant_pachira":3.0},
	"atrium_lounge":{"coffee_table":6.0,"lounge_chair":8.0,"plant_pachira":4.0},
}

static func order_existing_candidates(candidates: Array[Dictionary], role: String, rng: SeedRNG) -> void:
	# Keep ecology-specific sequences (e.g. conservatory irrigation rows) intact
	# unless this role explicitly has a weighted recipe.
	if not FURNISHING_WEIGHTS.has(role):
		return
	var weights: Dictionary = FURNISHING_WEIGHTS[role]
	for item in candidates:
		item["sample"] = _rank(rng, float(weights.get(item["asset"], 4.0)))
	candidates.sort_custom(func(a: Dictionary, b: Dictionary): return a["sample"] < b["sample"])

static func office(bounds: Rect2, role: String, rng: SeedRNG) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var center := bounds.get_center()
	var theme_weights: Dictionary = OFFICE_WEIGHTS[role]
	for edge_dir: Vector2 in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]:
		var face := _face(bounds, edge_dir)
		var axis: Vector2 = face.axis
		var wall: Vector2 = face.wall
		var size: float = face.span
		var yaw: float = face.yaw
		for i in range(1, maxi(1, floori((size - 1.3) / 2.03)) + 1):
			var x := 2.03 * (float(i) - (floorf((size - 1.3) / 2.03) + 1.0) * .5)
			var anchor := wall + axis * x + edge_dir * .49
			var bias := float(theme_weights.bank) * (1.0 if absf(x) > 1.0 else .9)
			var amount := "screen" if rng.randf() < .78 else "paper"
			_add_options(options, "bank", bias, _workstation(anchor, edge_dir, axis, yaw, amount), rng)
		# Freestanding doubles back-to-back, set back from the middle of the room,
		# share one desk spine without filling in the navigable chair side.
		for sign_s: float in [-1.0, 1.0]:
			var a := center + axis * (size * .27 * sign_s) + edge_dir * .68
			var double := _workstation(a, edge_dir, axis, yaw, "screen")
			double.append_array(_workstation(a - edge_dir * 1.07, -edge_dir, -axis, yaw + PI, "screen"))
			_add_options(options, "team", float(theme_weights.team), double, rng)
		var meet_at := wall + axis * (size * (.30 if rng.randf() < .50 else -.30)) + edge_dir * 1.77
		var meeting: Array[Dictionary] = [
			part("conference_table", "coffee_table", meet_at, Vector2(.76, .68), .48, yaw),
			part("lounge_chair", "chair", meet_at - axis * .97, Vector2(.60, .65), .91, yaw + PI*.50),
			part("lounge_chair", "chair", meet_at + axis * .97, Vector2(.60, .65), .91, yaw - PI*.50),
		]
		_add_options(options, "visitor", float(theme_weights.visitor), meeting, rng)
	options.sort_custom(func(a: Dictionary, b: Dictionary): return a.rank < b.rank)
	return options

static func restroom_rows(bounds: Rect2, doors: Array[Vector2], rng: SeedRNG) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var chosen: Array = _weighted_style(rng)
	for normal: Vector2 in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]:
		var face := _face(bounds, normal)
		var width: float = face.span; var axis: Vector2 = face.axis; var wall: Vector2 = face.wall; var yaw: float = face.yaw
		var depth := bounds.size.y if normal.x == 0 else bounds.size.x
		if depth < 3.85:
			continue
		for count: int in [3, 2, 1]:
			if float(count) * STALL_PITCH + .35 > width:
				continue
			for offs: float in [0.0, -.5, .5, -1.0, 1.0]:
				var slack := (width - (count * STALL_PITCH + .22)) * .5
				var local := wall + axis * slack * offs
				var items: Array[Dictionary] = []
				var aisle := Rect2()
				var lane_start := local - axis * count * STALL_PITCH * .5 + normal * (STALL_DEPTH + .12)
				var lane_end := local + axis * count * STALL_PITCH * .5 + normal * (STALL_DEPTH + 1.28)
				aisle = Rect2(lane_start.min(lane_end), (lane_start - lane_end).abs())
				# Divider rails share a row; an open door is parked in each private bay.
				for i in range(count + 1):
					var x := (float(i) - count * .5) * STALL_PITCH
					items.append(part("restroom_partition", chosen[0], local + axis * x + normal * (STALL_DEPTH*.5 + .025),
						Vector2(STALL_DEPTH, PARTITION_DEPTH), 1.91, yaw + PI*.5, "divider"))
				for i in range(count):
					var x := (float(i) - (count - 1) * .5) * STALL_PITCH
					var bay := local + axis * x
					items.append(part("restroom_toilet", "restroom_toilet", bay + normal * .47, Vector2(.43, .67), .49, yaw, "pan"))
					var hinge := bay - axis * (STALL_PITCH * .5 - .075) + normal * (STALL_DEPTH - .035)
					var swung := axis.rotated(-DOOR_SWING)
					items.append(part("restroom_stall_door", chosen[1], hinge + swung * (DOOR_WIDTH*.5),
						Vector2(DOOR_WIDTH, .045), 1.81, yaw + DOOR_SWING, "door"))
					items.append(part("restroom_paper", "restroom_paper", bay + axis * (STALL_PITCH*.5 - (PARTITION_DEPTH+.14)*.47 - .002) + normal * .85, Vector2(.13,.14), .14,
						yaw - PI*.5, "paper", .61, false))
				var front := local + normal * (STALL_DEPTH + .61)
				var privacy := 0.0
				if not doors.is_empty():
					privacy = INF
					for e in doors:
						var to_door := e - front
						# Large lateral offset is preferred: a hallway entrance shouldn't
						# look straight down an open stall into the bowl.
						privacy = minf(privacy, absf(axis.dot(to_door)) * .64 + to_door.length() * .19)
				var score := count * 5.0 + privacy + rng.randf_range(0.0, .44)
				options.append({"parts": items, "rank":score, "clear":aisle, "front":front, "normal":normal, "count":count})
	options.sort_custom(func(a: Dictionary, b: Dictionary): return a.rank > b.rank)
	return options

static func restroom_vanities(bounds: Rect2, stall: Dictionary, doors: Array[Vector2], rng: SeedRNG) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for normal: Vector2 in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]:
		if normal == stall.normal:
			continue
		var face := _face(bounds, normal)
		var axis: Vector2 = face.axis
		var wall: Vector2 = face.wall
		var yaw: float = face.yaw
		var width: float = face.span
		for count: int in [2, 1]:
			for x: float in [0.0, -.48, .48, -.85, .85]:
				var root := wall + axis * (width*.5 - count*.58 - .28) * x
				var parts: Array[Dictionary] = []
				for i in range(count):
					var f := root + axis * ((i - (count-1)*.5)*.95) + normal * .27
					parts.append(part("restroom_sink", "restroom_sink", f, Vector2(.82, .49), 1.81, yaw, "sink"))
				var f := root - axis * (count*.51 + .28) + normal * .21
				parts.append(part("hand_dryer", "hand_dryer", f, Vector2(.30, .17), .27, yaw, "dryer", 1.04, false))
				var side_space := root + axis * (count*.53 + .34) + normal * .31
				var bin_item := part("filing_cabinet", "trash_can", side_space, Vector2(.34,.32), .60, yaw, "bin")
				var look_a := root - axis * count * .49 + normal * .65
				var look_b := root + axis * count * .49 + normal * 1.74
				var clear := Rect2(look_a.min(look_b), (look_a - look_b).abs())
				var to_entry := 0.0 if doors.is_empty() else 16.0
				for e in doors:
					to_entry = minf(to_entry, e.distance_to(root))
				var rank := count * 4.5 - to_entry * .14 + (1.3 if normal.dot(stall.normal) < 0.0 else 0.0) + rng.randf_range(0.0,.38)
				options.append({"parts":parts, "bin":bin_item, "clear":clear, "rank":rank})
	options.sort_custom(func(a: Dictionary, b: Dictionary): return a.rank > b.rank)
	return options

static func _face(rect: Rect2, inward: Vector2) -> Dictionary:
	var span := rect.size.x if inward.x == 0.0 else rect.size.y
	var width := rect.size.y if inward.x == 0.0 else rect.size.x
	return {"axis":Vector2(inward.y, -inward.x), "wall":rect.get_center() - inward * (width*.5),
		"span":span, "yaw":atan2(inward.x, inward.y)}

static func _workstation(at: Vector2, forward: Vector2, axis: Vector2, yaw: float, accessory: String) -> Array[Dictionary]:
	var station: Array[Dictionary] = [
		part("office_desk", "office_desk_alt", at, DESK_SIZE, .75, yaw, "desk"),
		part("lounge_chair", "task_chair", at + forward * .99, CHAIR_SIZE, .96, yaw + PI, "seat")
	]
	if accessory == "screen":
		station.append(part("laptop", "computer_monitor", at - forward * .18 - axis * .16,
			Vector2(.52,.17), .42, yaw, "screen", .758, false))
	else:
		station.append(part("desktop_prop", "office_notepads", at + axis * .20,
			Vector2(.36,.21), .025, yaw + .14, "paper", .756, false))
	return station

static func _rank(rng: SeedRNG, weight: float) -> float:
	return -log(maxf(rng.randf(), .00001)) / maxf(weight,.05)

static func _weighted_style(rng: SeedRNG) -> Array:
	var picked: Array = RESTROOM_STYLES[0]
	var best := INF
	for r in RESTROOM_STYLES:
		var chance := _rank(rng, r[2])
		if chance < best:
			best = chance
			picked = r
	return picked

static func _add_options(options: Array[Dictionary], typ: String, weight: float, items: Array[Dictionary], rng: SeedRNG) -> void:
	options.append({"role":typ,"parts":items,"rank":_rank(rng, weight)})

static func part(kind: String, asset: String, at: Vector2, size: Vector2, ht: float, yaw: float,
		role: String = "", y: float = 0.0, solid: bool = true) -> Dictionary:
	return {"kind":kind, "asset":asset, "at":at, "size":size, "height":ht, "yaw":yaw, "role":role, "y":y, "solid":solid}
