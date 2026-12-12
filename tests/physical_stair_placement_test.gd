extends SceneTree
## Reproducibility audit for generated physical entrance and arrival placement.
## Run: Godot --headless --path game -s res://tests/physical_stair_placement_test.gd
func _initialize() -> void:
	call_deferred("_audit")

func _audit() -> void:
	var stairs = load("res://src/world/PhysicalStairwell.gd")
	var audited := 0
	var omission := 0
	var invalid := 0
	var interior := 0
	var arrivals := 0
	for seed in range(100):
		for floor_number in [1,2,3,4,5,6,8,9,10,11,19,35]:
			var bp := FloorGenerator.generate_floor(770100 + seed, floor_number, "1.0.0")
			var room := bp.get_room_at(bp.exit_cell.x,bp.exit_cell.y)
			var plan: Dictionary = stairs.find_opening(bp,room,bp.exit_cell)
			audited += 1
			if plan.is_empty():
				omission += 1
				push_error("No stair placement for seed %d, floor %d" % [bp.global_seed,floor_number])
				continue
			var inside: Vector2i = plan["inside"]
			if not bp.is_walkable(inside.x,inside.y) or bp.get_room_at(inside.x,inside.y) != room:
				invalid += 1
			if plan["exterior"]:
				var wall: Vector2i = plan["wall"]
				if bp.get_cell(wall.x,wall.y) != FloorBlueprint.CellType.WALL:
					invalid += 1
				var direction: Vector2i = plan["dir"]
				for n in range(1,ceili(stairs.ANNEX_LENGTH / bp.cell_size)+1):
					var c := wall + direction * n
					if bp.get_cell(c.x,c.y) != FloorBlueprint.CellType.VOID:
						invalid += 1
			else:
				interior += 1
			var spawn := bp.get_room_at(bp.spawn_cell.x,bp.spawn_cell.y)
			var exit_footprint: Rect2 = stairs.footprint(bp,plan)
			var old_wall: Vector2i = plan.get("wall",stairs.NO_CELL)
			var arrive: Dictionary = stairs.find_opening(bp,spawn,bp.spawn_cell,old_wall,false,exit_footprint)
			if not arrive.is_empty():
				arrivals += 1
				var landing_footprint: Rect2 = stairs.footprint(bp,arrive)
				if landing_footprint.intersects(exit_footprint):
					invalid += 1
	print("PHYSICAL STAIR PLACEMENT: %d audited; %d interior fallback; %d clear arrival annexes; %d missing; %d invalid" %
		[audited,interior,arrivals,omission,invalid])
	quit(0 if omission == 0 and invalid == 0 else 1)

