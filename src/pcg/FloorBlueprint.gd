class_name FloorBlueprint
extends RefCounted
## Complete deterministic data blueprint for a generated tower floor.
## Holds spatial grid, BSP rooms, room graph (MST + loops), doors, keys,
## constraint-checked furniture, anomalies, spawns, and BFS verification report.

enum CellType {
	VOID = 0,
	FLOOR = 1,
	CORRIDOR = 2,
	WALL = 3,
	DOOR = 4,
	WATER = 5,
	ANOMALY = 6,
}

var floor_number: int = 1
var global_seed: int = 0
var seed_hash: int = 0
var generator_version: String = "1.0.0"
var theme_id: String = "OFFICE"
var displayed_floor_label: String = "01F"

var grid_w: int = 32
var grid_h: int = 32
var cell_size: float = 2.5
var ceiling_height: float = 3.4

# Flat PackedByteArray of length grid_w * grid_h storing CellType
var cells: PackedByteArray = PackedByteArray()
# Room ID per cell (-1 if corridor/wall/void)
var cell_room_id: PackedInt32Array = PackedInt32Array()

# Array of room dicts: {id, rect: Rect2i, center: Vector2i, room_type, name, depth, is_spawn, is_exit, locked_key_id}
var rooms: Array[Dictionary] = []
# Graph edges: {a: int, b: int, is_mst: bool}
var graph_edges: Array[Dictionary] = []
# Doors: {cell: Vector2i, horizontal: bool, room_a: int, room_b: int, locked_key_id: String, power_shift: bool}
var doors: Array[Dictionary] = []
# Furniture: {kind: String, pos: Vector3, rot_y: float, room_id: int, size: Vector2, is_mimic_candidate: bool}
var furniture: Array[Dictionary] = []
# Interactive props: {kind: String, pos: Vector3, rot_y: float, room_id: int, data: Dictionary}
var interactables: Array[Dictionary] = []
# Item pickups: {item_id: String, name: String, count: int, category: String, desc: String, pos: Vector3, room_id: int}
var items: Array[Dictionary] = []
# Enemies: {kind: String, pos: Vector3, room_id: int, patrol_points: Array[Vector3]}
var enemies: Array[Dictionary] = []
# Security cameras & architectural awareness hooks
var cctv_nodes: Array[Dictionary] = []

var spawn_cell: Vector2i = Vector2i.ZERO
var exit_cell: Vector2i = Vector2i.ZERO
var active_anomalies: Array[String] = []
var has_power_breaker: bool = false
var power_restored: bool = false

# Verification diagnostics (for F3 Debug Mode & Automated Tests)
var verification: Dictionary = {
	"bfs_ok": false,
	"all_rooms_reachable": false,
	"exit_reachable": false,
	"key_order_valid": true,
	"furniture_clear": true,
	"spawn_safe": true,
	"reachable_cells": 0,
	"generation_ms": 0.0,
	"retries": 0,
}


func init_grid(w: int, h: int, c_size: float = 2.5) -> void:
	grid_w = w
	grid_h = h
	cell_size = c_size
	cells.resize(w * h)
	cells.fill(CellType.VOID)
	cell_room_id.resize(w * h)
	cell_room_id.fill(-1)


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < grid_w and y < grid_h


func get_cell(x: int, y: int) -> int:
	if not in_bounds(x, y):
		return CellType.VOID
	return cells[y * grid_w + x]


func set_cell(x: int, y: int, val: int) -> void:
	if in_bounds(x, y):
		cells[y * grid_w + x] = val


func get_room_at(x: int, y: int) -> int:
	if not in_bounds(x, y):
		return -1
	return cell_room_id[y * grid_w + x]


func set_room_at(x: int, y: int, rid: int) -> void:
	if in_bounds(x, y):
		cell_room_id[y * grid_w + x] = rid


func is_walkable(x: int, y: int) -> bool:
	var c := get_cell(x, y)
	return c == CellType.FLOOR or c == CellType.CORRIDOR or c == CellType.DOOR or c == CellType.WATER or c == CellType.ANOMALY


func cell_to_world(cell: Vector2i, y_offset: float = 0.0) -> Vector3:
	return Vector3((cell.x + 0.5) * cell_size, y_offset, (cell.y + 0.5) * cell_size)


func world_to_cell(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / cell_size)), int(floor(pos.z / cell_size)))
