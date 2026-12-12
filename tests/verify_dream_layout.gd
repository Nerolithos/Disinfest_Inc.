extends SceneTree
## Deterministic furnishing constraints by ecology (no save I/O).

const LAYOUT := preload("res://src/pcg/DreamRoomLayout.gd")
const PROPS := preload("res://src/rendering/OfficePropLibrary.gd")
var n := 0
var failures := 0
var placed := 0
var assets := {}
var layout_types := {}

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, msg: String) -> void:
	n += 1
	if not ok:
		failures += 1
		push_error(msg)

func _run() -> void:
	for theme in FloorThemes.THEMES:
		var count_for_theme := 0
		for k in range(6):
			var num := 5 if theme == "SAFE_FLOOR" else (10 if theme == "BOSS_FLOOR" else 3)
			var seed_value := 20261210 + k * 917
			var bp := FloorGenerator.generate_floor(seed_value, num, "1.0.0", theme)
			_expect(bp.verification["bfs_ok"] and bp.verification["key_order_valid"] and bp.verification["spawn_safe"], "Basic topology " + theme)
			if k == 0:
				var again := FloorGenerator.generate_floor(seed_value, num, "1.0.0", theme)
				_expect(bp.furniture == again.furniture, "Deterministic dressing " + theme)
			var checked: Array[Dictionary] = []
			for item in bp.furniture:
				var p: Vector3 = item["pos"]
				if p.y > 0.20 or not item.get("solid", true):
					continue
				var area := LAYOUT.footprint(p, item["size"], float(item["rot_y"]))
				if item.get("dress_plan", false):
					var rid := int(item["room_id"])
					var room := bp.rooms[rid]
					var r: Rect2i = room["rect"]
					var inside := Rect2(Vector2(r.position) * bp.cell_size, Vector2(r.size) * bp.cell_size)
					var clear := inside.grow(-0.47).encloses(area)
					var sanitary := str(room["room_type"]) == "restroom"
					for f in checked:
						if f["room_id"] == rid:
							var b: Rect2 = f["rect"]
							# Joined cubicle doors/dividers and aligned sinks deliberately
							# have less furniture-to-furniture trim gap within one unit.
							var linked: bool = str(item.get("function_group", "")) in ["stall_row", "wash_zone"] and item.get("function_index", -1) == f.get("function_index", -2)
							clear = clear and not b.grow(-0.004 if linked else 0.22).intersects(area)
					for door in bp.doors:
						var dp := bp.cell_to_world(door["cell"])
						clear = clear and not area.grow(.97 if sanitary else 1.25).has_point(Vector2(dp.x, dp.z))
					for opening in LAYOUT._openings(bp, r, rid):
						clear = clear and not area.grow(.97 if sanitary else 1.25).has_point(opening)
					for prop in bp.interactables + bp.items:
						if int(prop.get("room_id", -1)) == rid:
							var ip: Vector3 = prop["pos"]
							clear = clear and not area.grow(.84 if sanitary else .97).has_point(Vector2(ip.x, ip.z))
					_expect(clear, "%s/%s/%s respects rotated footprint, access and bounds" % [theme, seed_value, item["kind"]])
					var id := str(item.get("asset_id", ""))
					if not id.is_empty():
						_expect(PROPS.size_for(id) != Vector3.ZERO, "Dressing asset exists: " + id)
						assets[id] = true
					count_for_theme += 1
					placed += 1
					layout_types[str(room["room_type"])] = true
				checked.append({"room_id": item["room_id"], "rect": area, "function_index": item.get("function_index", -2)})
		if theme != "BOSS_FLOOR":
			_expect(count_for_theme >= 12, "Six seeds have significant dressing in " + theme)
		print("Theme ", theme, " -> ", count_for_theme, " added objects across 6 seeds")
	_expect(assets.size() >= 16, "Broad actual asset usage")
	_expect(layout_types.size() >= 18, "Distinct functional rooms enriched")
	print("DREAM LAYOUT: %d/%d | %d placed objects, %d model IDs, %d room types, %d layouts" %
		[n - failures, n, placed, assets.size(), layout_types.size(), FloorThemes.THEMES.size() * 6])
	quit(0 if failures == 0 else 1)

