extends RefCounted
## The floor renderer and player footsteps call the same semantic map.
## Green walls are projected; only the small physical conservatory bed
## and its exposed soil border may be heard as natural ground.
const SERVICE := ["restroom", "pantry", "service_kitchen", "locker_room", "medical_bay"]

static func at_cell(bp: FloorBlueprint, cell: Vector2i, material_default: String) -> String:
	var kind := bp.get_cell(cell.x, cell.y)
	match kind:
		FloorBlueprint.CellType.WATER:
			return "water"
		FloorBlueprint.CellType.CORRIDOR, FloorBlueprint.CellType.DOOR:
			return "concrete"
		FloorBlueprint.CellType.ANOMALY:
			return "concrete" if bp.theme_id == "SURREAL" else "tile"
	var ri := bp.get_room_at(cell.x, cell.y)
	if ri >= 0 and ri < bp.rooms.size() and kind == FloorBlueprint.CellType.FLOOR:
		var room := bp.rooms[ri]
		var typed := String(room["room_type"])
		if typed in SERVICE:
			return "tile"
		if bp.theme_id == "OFFICE" and typed == "executive_office":
			return "wood"
		if bp.theme_id == "GREENHOUSE" and typed == "conservatory_bed":
			var bounds: Rect2i = room["rect"]
			var center: Vector2i = room["center"]
			var inset := bounds.grow(-1)
			var pocket := cell - center
			if inset.has_point(cell) and absi(pocket.x) <= 1 and absi(pocket.y) <= 1:
				return "grass" if pocket.y == 0 else "dirt"
	if bp.theme_id == "SURREAL":
		return "concrete"
	if bp.theme_id == "POOL" or bp.theme_id == "SUBMERGED":
		return "tile"
	return material_default
