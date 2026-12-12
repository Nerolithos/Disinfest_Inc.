extends RefCounted
## CC0, self-contained props with XZ-centered floor pivots.
## Sizing changes are visual only: flooring and collision are owned by the caller.

const STALL := preload("res://src/rendering/RestroomStall.gd")
const BASE_PATH := "res://assets/models/third_party/"
const SIZES := {
	"chair": Vector3(0.565853, 1.006036, 0.675255),
	"coffee_table": Vector3(0.600000, 0.390000, 1.201830),
	"conference_table": Vector3(2.047032, 0.790693, 1.152360),
	"filing_cabinet": Vector3(1.141078, 1.881254, 0.488085),
	"lounge_chair": Vector3(1.008614, 1.169085, 1.190311),
	"monitor": Vector3(0.399748, 0.411415, 0.350194),
	"archive_cabinet": Vector3(2.440000, 0.680143, 0.520000),
	"archive_crate": Vector3(0.505501, 0.254089, 0.405501),
	"archive_shelf": Vector3(1.373952, 2.063442, 0.581302),
	"circuit_board": Vector3(0.403506, 0.078296, 0.397384),
	"equipment_cart": Vector3(1.273425, 0.964645, 0.753631),
	"fire_extinguisher": Vector3(0.279958, 0.659251, 0.367443),
	"hotel_bed": Vector3(1.972555, 1.127347, 0.854776),
	"industrial_sconce": Vector3(0.150348, 0.341782, 0.251576),
	"office_book": Vector3(0.170646, 0.025289, 0.199958),
	"office_notepads": Vector3(1.040885, 0.022000, 0.449555),
	"plant_broadleaf": Vector3(0.347424, 0.303203, 0.440282),
	"plant_fern": Vector3(0.989747, 0.427695, 0.893690),
	"plant_leafy": Vector3(0.167886, 0.267458, 0.184751),
	"plant_pachira": Vector3(0.503145, 0.735047, 0.607357),
	"plant_tall": Vector3(0.701157, 0.841179, 0.657387),
	"planter_box": Vector3(0.912611, 0.424968, 0.413668),
	"pool_bench": Vector3(1.164944, 0.889291, 0.496543),
	"pool_chair": Vector3(0.641861, 0.879841, 0.627592),
	"security_camera": Vector3(0.140666, 0.208589, 0.393785),
	"side_table": Vector3(0.550000, 0.550662, 0.450000),
	"trash_can": Vector3(0.846935, 0.906160, 0.556290),
	"wall_clock": Vector3(0.320491, 0.320491, 0.047223),
	"wall_intercom": Vector3(0.400570, 0.739733, 0.301216),
	"wet_floor_sign": Vector3(0.300055, 0.629544, 0.358509),
	"elevator_controls": Vector3(0.800000, 2.300000, 0.141101),
	"elevator": Vector3(1.560000, 2.446002, 0.194998),
	"server_rack": Vector3(0.600008, 2.011901, 1.244000),
	"computer_monitor": Vector3(0.620000, 0.495000, 0.190000),
	"restroom_sink": Vector3(0.800000, 1.820000, 0.500000),
	"restroom_toilet": Vector3(0.424996, 0.466000, 0.668512),
	"hand_dryer": Vector3(0.316000, 0.268000, 0.181656),
	"restroom_paper": Vector3(0.178000, 0.140000, 0.172000),
	"task_chair": Vector3(0.644480, 0.964000, 0.697000),
	"locker_bank": Vector3(0.300000, 1.800000, 0.527200),
	"office_desk_alt": Vector3(1.600000, 0.700000, 0.700000),
	"printer": Vector3(0.450000, 0.349000, 0.563300),
	"reception_counter": Vector3(1.800000, 1.050000, 0.550000),
	"control_switches": Vector3(0.300000, 0.120000, 0.067000),
}

static var _scenes: Dictionary = {}


static func size_for(id: String) -> Vector3:
	if id.begins_with("restroom_partition"):
		return Vector3(1.76, 1.91, .055)
	if id.begins_with("restroom_stall_door"):
		return Vector3(.70, 1.81, .045)
	return SIZES.get(id, Vector3.ZERO)


static func instantiate(id: String, footprint: Vector2 = Vector2.ZERO, target_height: float = 0.0) -> Node3D:
	var native_size := size_for(id)
	if native_size == Vector3.ZERO:
		return null
	if id.begins_with("restroom_partition") or id.begins_with("restroom_stall_door"):
		var live_size := footprint if footprint != Vector2.ZERO else Vector2(native_size.x, native_size.z)
		return STALL.make_piece(id, live_size, target_height if target_height > 0.0 else native_size.y)
	var scene := _scenes.get(id) as PackedScene
	if scene == null:
		var path := BASE_PATH.path_join(id + ".glb")
		if not ResourceLoader.exists(path, "PackedScene"):
			return null
		scene = ResourceLoader.load(path, "PackedScene") as PackedScene
		if scene == null:
			return null
		_scenes[id] = scene
	var model := scene.instantiate() as Node3D
	model.name = "Model"
	model.scale = Vector3(
		footprint.x / native_size.x if footprint.x > 0.0 else 1.0,
		target_height / native_size.y if target_height > 0.0 else 1.0,
		footprint.y / native_size.z if footprint.y > 0.0 else 1.0,
	)
	# The caller can safely set the wrapper's transform without changing fitted size.
	var prop := Node3D.new()
	prop.name = id.to_pascal_case()
	prop.add_child(model)
	return prop
