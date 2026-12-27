extends Node3D
## A geometry-only annex placed in a planned opening. Floor numbers change only
## after the player has walked across the top landing, above the real rise.

signal upper_landing_reached(target_floor: int)
signal fire_door_opening()

const CLEAR_WIDTH := 1.64
const DOOR_HEIGHT := 2.24
const DOOR_TRACK_Z := 0.24
const WALL_THICKNESS := 0.14
const FLIGHT_RUN := 4.08
const FLIGHT_RISE := 2.80
const TREAD_COUNT := 16
const ENTRY_PAD := 0.72
const EXIT_PAD := 1.36
const ANNEX_LENGTH := ENTRY_PAD + FLIGHT_RUN + EXIT_PAD
const CARDINALS := [Vector2i(0,-1), Vector2i(1,0), Vector2i(0,1), Vector2i(-1,0)]
const NO_CELL := Vector2i(-999, -999)

var target_floor := 1
var source_floor := 0
var throat_depth := 0.0
var arrival_only := false
var arrival_initially_open := false
var portal_height := 0.0
var locked_reason := "楼梯门禁尚未解除。"
var gate_check := Callable()
var door_open := false
var _latched := false
var _door_body: StaticBody3D
var _upper_leaf: StaticBody3D
var _upper_interactor: Interactable
var upper_door_open := false
var _upper_opening := false
var _arrival_hinge: Node3D
var _arrival_actor: Node3D
var _arrival_tween: Tween
var _arrival_motion := 0
var _interactor: Interactable
var _door_indicator: StandardMaterial3D
var _player: Node3D
var _shell: Material
var _concrete: Material
var _paint: Material
var _steel: Material
var _nosing: Material
var _lighting: Material

static func find_opening(bp: FloorBlueprint, room_id: int, reference: Vector2i, excluded: Vector2i = NO_CELL, allow_fallback: bool = true, reserved := Rect2()) -> Dictionary:
	if room_id < 0 or room_id >= bp.rooms.size():
		return {}
	var rect: Rect2i = bp.rooms[room_id]["rect"]
	var best: Dictionary = {}
	var best_cost := INF
	var outside_cells := ceili(ANNEX_LENGTH / bp.cell_size)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var inside := Vector2i(x, y)
			if bp.get_room_at(x,y) != room_id or not bp.is_walkable(x,y):
				continue
			for dir: Vector2i in CARDINALS:
				var wall := inside + dir
				if wall == excluded or bp.get_cell(wall.x, wall.y) != FloorBlueprint.CellType.WALL:
					continue
				var clear := true
				for n in range(1, outside_cells + 1):
					var outdoor := wall + dir * n
					if bp.get_cell(outdoor.x, outdoor.y) != FloorBlueprint.CellType.VOID:
						clear = false
						break
				if not clear:
					continue
				var candidate := {"inside": inside, "wall": wall, "dir": dir, "exterior": true}
				if reserved.has_area() and footprint(bp,candidate).intersects(reserved):
					continue
				var cost := float(inside.distance_squared_to(reference))
				if bp.get_cell(x,y) == FloorBlueprint.CellType.WATER:
					cost += 4.0
				if cost < best_cost:
					best_cost = cost
					best = candidate
	if not best.is_empty() or not allow_fallback:
		return best
	# Exit rooms that have no open exterior receive a true standalone walled
	# enclosure entirely in their reserved room footprint, not a fake portal.
	var next_cells := ceili(ANNEX_LENGTH / bp.cell_size)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var entry := Vector2i(x,y)
			for dir: Vector2i in CARDINALS:
				var lane: Array[Vector2i] = []
				var clear := true
				# The portal starts at the first tile's near edge; the trigger stays
				# before the last tile's far edge and never touches original walls.
				for n in range(next_cells):
					var c := entry + dir * n
					if bp.get_room_at(c.x,c.y) != room_id or not bp.is_walkable(c.x,c.y):
						clear = false
						break
					lane.append(c)
				var approach := entry - dir
				if not clear or not bp.is_walkable(approach.x,approach.y):
					continue
				var cost := float(entry.distance_squared_to(reference))
				# Do not overwrite an existing PCG door or its adjacent approach.
				for d in bp.doors:
					if (d["cell"] as Vector2i) in lane:
						cost += 100.0
				if cost < best_cost:
					best_cost = cost
					best = {"inside": entry, "wall": NO_CELL, "dir": dir, "exterior": false, "lane": lane}
	return best

static func footprint(bp: FloorBlueprint, plan: Dictionary) -> Rect2:
	if plan.is_empty():
		return Rect2()
	var exterior: bool = plan["exterior"]
	var cell: Vector2i = plan["wall"] if exterior else plan["inside"]
	var dir := Vector2(plan["dir"])
	var near_point := (Vector2(cell) + Vector2.ONE * 0.5 - dir * 0.5) * bp.cell_size
	var far_point := near_point + dir * (ANNEX_LENGTH + (bp.cell_size if exterior else 0.0))
	return Rect2(near_point,Vector2.ZERO).expand(far_point).grow(CLEAR_WIDTH*0.5 + WALL_THICKNESS + 0.06)

func _ready() -> void:
	_make_materials()
	_build_stair_geometry()
	_build_portal_face()
	_build_door()
	if arrival_only:
		_finish_arrival_swing(arrival_initially_open)

func configure(from_floor: int, to_floor: int, throat: float, is_arrival: bool = false,
		initially_open: bool = false, wall_face_height: float = 0.0) -> void:
	source_floor = from_floor
	target_floor = to_floor
	throat_depth = maxf(throat, 0.0)
	arrival_only = is_arrival
	arrival_initially_open = initially_open
	portal_height = wall_face_height

func set_lock(check: Callable, failure: String) -> void:
	gate_check = check
	locked_reason = failure

func arrival_position() -> Vector3:
	# Face the closed leaf from just outside its sweep/threshold.
	return to_global(Vector3(0, 0.065, DOOR_TRACK_Z + 0.72))

func upper_landing_position() -> Vector3:
	return to_global(Vector3(0.0, FLIGHT_RISE + 0.03, _landing_z()))

func _landing_z() -> float:
	return throat_depth + ENTRY_PAD + FLIGHT_RUN + 0.70

func _make_materials() -> void:
	_shell = CelMaterialFactory.make_arch_material("concrete_wall", Color(0.53, 0.56, 0.52),
		Color(0.29, 0.32, 0.31), Vector2(0.35, 0.45), true, false, true)
	_concrete = CelMaterialFactory.make_arch_material("concrete_wall", Color(0.47,0.49,0.45),
		Color(0.24,0.27,0.26), Vector2(0.65,0.42), true)
	_paint = CelMaterialFactory.make_arch_material("metal_plate", Color(0.28,0.40,0.36),
		Color(0.15,0.22,0.20), Vector2(0.65,0.65), true)
	_steel = CelMaterialFactory.make_arch_material("metal_plate", Color(0.42,0.43,0.41),
		Color(0.20,0.23,0.23), Vector2(0.65,0.65), true)
	_nosing = CelMaterialFactory.make_arch_material("", Color(0.82,0.72,0.49),
		Color(0.48,0.43,0.34), Vector2.ONE, false, false, false, Color(0.52,0.44,0.28), 0.15)
	_lighting = CelMaterialFactory.make_arch_material("", Color(0.76,0.89,0.81),
		Color(0.26,0.37,0.34), Vector2.ONE, false, false, false, Color(0.58,0.80,0.70), 0.70)

func _build_stair_geometry() -> void:
	var z_start := throat_depth + ENTRY_PAD
	var z_end := z_start + FLIGHT_RUN
	var length := z_end + EXIT_PAD
	var signed_rise := -FLIGHT_RISE if arrival_only else FLIGHT_RISE
	var rise_per_tread := signed_rise / float(TREAD_COUNT)
	var run_per_tread := FLIGHT_RUN / float(TREAD_COUNT)
	# Interior fallback already has a room floor under the first landing.
	# The lobby's marble reaches halfway into its short wall throat.
	if throat_depth > 0.0:
		var from := throat_depth*.5 if portal_height<=0.0 else 0.0
		_box(self, "LowerLanding", Vector3(0,-0.10,(from+z_start)*.5),
			Vector3(CLEAR_WIDTH,0.20,z_start-from), _concrete)
	_box(self, "UpperLanding", Vector3(0,signed_rise - 0.10,z_end + EXIT_PAD*0.5), Vector3(CLEAR_WIDTH,0.20,EXIT_PAD + 0.025), _concrete)
	_make_walkable_hull(z_start, z_end, length, signed_rise)
	for n in range(TREAD_COUNT):
		var za := z_start + float(n) * run_per_tread
		var yy := (float(n) + 0.5) * rise_per_tread
		_box(self, "Tread_%02d" % n, Vector3(0,yy - 0.105,za + run_per_tread*0.5),
			Vector3(CLEAR_WIDTH,0.21,run_per_tread + 0.022), _concrete)
		_box(self, "AntiSlip_%02d" % n, Vector3(0,yy+0.002,za + 0.026),
			Vector3(CLEAR_WIDTH - 0.10,0.016,0.051), _nosing)
	var wall_bottom := minf(signed_rise, 0.0) - 0.18
	var wall_top := maxf(signed_rise, 0.0) + 2.66
	for sign in [-1.0, 1.0]:
		var x: float = sign * (CLEAR_WIDTH * 0.5 + WALL_THICKNESS * 0.5)
		_box(self, "StairEnclosureSideLeft" if sign<0.0 else "StairEnclosureSideRight",
			Vector3(x,(wall_bottom+wall_top)*0.5,length*0.5),
			Vector3(WALL_THICKNESS,wall_top-wall_bottom,length), _shell, true)
		var hand_x: float = sign * (CLEAR_WIDTH * 0.5 - 0.10)
		_beam(self, "Rail", Vector3(hand_x,0.89,z_start), Vector3(hand_x,signed_rise+0.89,z_end), _steel, 0.054)
		for j in range(4):
			var along := float(j) / 3.0
			var zz := lerpf(z_start,z_end,along)
			var top := lerpf(0.0,signed_rise,along)
			_box(self, "RailPost", Vector3(hand_x,top+0.46,zz), Vector3(0.043,0.85,0.043), _steel)
	_box(self, "StairEnclosureEnd", Vector3(0,(wall_bottom+wall_top)*0.5,length),
		Vector3(CLEAR_WIDTH,wall_top-wall_bottom,WALL_THICKNESS), _shell, true)
	_box(self, "StairEnclosureCeiling", Vector3(0,wall_top+0.075,length*0.5),
		Vector3(CLEAR_WIDTH+WALL_THICKNESS*2.0,0.15,length), _shell)
	# Two bulkhead lights physically illuminate the signed landings. No wall or
	# door collision layer is disabled for cinematic reasons.
	for i in range(2):
		var y := 2.00 + (signed_rise if i == 1 else 0.0)
		var z := z_end + 0.55 if i == 1 else z_start - 0.28
		_box(self, "BulkheadCage", Vector3(-0.737,y,z), Vector3(0.18,0.18,0.34), _steel)
		_box(self, "BulkheadLens", Vector3(-0.625,y,z), Vector3(0.04,0.14,0.23), _lighting)
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(-0.52,y-0.12,z)
		lamp.omni_range = 3.8
		lamp.light_color = Color(0.75,0.89,0.80)
		lamp.light_energy = 1.04
		lamp.omni_attenuation = 0.85
		add_child(lamp)
	if not arrival_only:
		var threshold := _landing_z() + 0.02
		for side: float in [-1.0,1.0]:
			_box(self, "UpperLandingJamb", Vector3(side*0.79,FLIGHT_RISE+1.14,threshold), Vector3(0.12,2.28,0.16), _steel)
		_box(self, "UpperLandingLintel", Vector3(0.0,FLIGHT_RISE+2.34,threshold), Vector3(1.70,0.12,0.16), _steel)
		_box(self, "ExitWayfindingStrip", Vector3(0,FLIGHT_RISE+2.43,threshold), Vector3(0.90,0.13,0.14), _lighting)
		_label("%02dF  /  EXIT" % target_floor, Vector3(0,FLIGHT_RISE+2.425,threshold-0.09), PI, 0.0040, Color(0.18,0.26,0.22))
		_box(self, "LandingEdgeBand", Vector3(0,FLIGHT_RISE+0.015,z_end+0.69), Vector3(1.5,0.02,0.14), _nosing)
		_build_upper_leaf(threshold+.10)
	else:
		_label("%02dF  /  OFFICE" % target_floor, Vector3(0,2.55,0.151), 0.0, 0.0065, Color(0.75,0.86,0.76))

func _build_upper_leaf(z: float) -> void:
	# This door belongs to the outgoing flight, so it exists before requesting
	# a new floor. The next floor's arrival door is a separate, closed leaf.
	_upper_leaf = _box(self, "UpperLandingFireDoor", Vector3(0,FLIGHT_RISE+DOOR_HEIGHT*.5,z),
		Vector3(1.56,DOOR_HEIGHT,.13), _paint, true) as StaticBody3D
	_box(_upper_leaf,"UpperPushBar",Vector3(0,-.15,-.117),Vector3(1.00,.095,.07),_steel)
	_box(_upper_leaf,"UpperFrostedFrame",Vector3(.25,.52,-.079),Vector3(.39,.46,.034),_steel)
	_box(_upper_leaf,"UpperFrostedPane",Vector3(.25,.52,-.10),Vector3(.32,.38,.016),_lighting)
	_upper_interactor = Interactable.new()
	_upper_interactor.name = "UpperLandingDoorUse"
	_upper_interactor.position = Vector3(0,FLIGHT_RISE+1.0,z-.17)
	_upper_interactor.kind = "stair_top_fire_door"
	_upper_interactor.prompt_text = "[E] 推开出楼梯间防火门"
	_upper_interactor.enabled = false
	_upper_interactor.triggered.connect(_open_upper_door)
	add_child(_upper_interactor)

func _open_upper_door(_node: Interactable, actor: Node) -> void:
	if not door_open or _upper_opening or upper_door_open or actor != _player or not is_instance_valid(_player):
		return
	var p := to_local(_player.global_position)
	if not _on_upper_landing(p):
		return
	_upper_opening = true
	_upper_interactor.enabled = false
	var swing := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	swing.tween_property(_upper_leaf,"position:x",-1.67,.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	swing.tween_callback(func() -> void:
		_upper_leaf.hide()
		_upper_leaf.set_deferred("collision_layer",0)
		upper_door_open = true
		_upper_opening = false
	)
	AudioManager.play_door(_upper_leaf.global_position,true,"metal",-8.0)

func _on_upper_landing(p: Vector3) -> bool:
	return absf(p.x) <= CLEAR_WIDTH*.5 and p.y >= FLIGHT_RISE-.18 and p.y <= FLIGHT_RISE+.78 \
		and p.z >= throat_depth+ENTRY_PAD+FLIGHT_RUN-.04 and p.z <= throat_depth+ANNEX_LENGTH-.12

func _make_walkable_hull(from_z: float, to_z: float, end_z: float, rise: float) -> void:
	# Three stitched collision planes share both seams. Separate box landings
	# would expose a vertical top edge that can snag a capsule on a steep flight.
	var ground := StaticBody3D.new()
	ground.name = "ContinuousStairTreadHull"
	# The capsule follows the hull while shoes follow the actual tread tops.
	ground.set_meta("flight", Vector4(from_z, to_z, rise, TREAD_COUNT))
	ground.set_meta("audio_surface", "concrete")
	ground.collision_layer = 1
	var facets := PackedVector3Array()
	var zs := [0.0, from_z, to_z, end_z + 0.02]
	var ys := [0.0, 0.0, rise, rise]
	var x0 := -CLEAR_WIDTH * 0.5
	var x1 := CLEAR_WIDTH * 0.5
	for i in range(3):
		var bl := Vector3(x0,ys[i],zs[i])
		var br := Vector3(x1,ys[i],zs[i])
		var fl := Vector3(x0,ys[i+1],zs[i+1])
		var fr := Vector3(x1,ys[i+1],zs[i+1])
		facets.append_array(PackedVector3Array([bl,fl,fr,bl,fr,br]))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(facets)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	ground.add_child(collision)
	add_child(ground)

func _build_portal_face() -> void:
	if portal_height <= 0.0 or throat_depth <= CLEAR_WIDTH:
		return
	# Front facing lies on the room side of z=0; the stair side shells start
	# at z=0 and continue into the throat. They meet at an edge, never over
	# an area. This is the sole visible replacement for the omitted wall tile.
	var edge := CLEAR_WIDTH * 0.5
	var flank := throat_depth * 0.5 - edge
	for side: float in [-1.0, 1.0]:
		_box(self, "StairPortalFaceLeft" if side<0.0 else "StairPortalFaceRight",
			Vector3(side*(edge+flank*.5),portal_height*.5,-.09),
			Vector3(flank,portal_height,.18), _shell, true)
	var underside := DOOR_HEIGHT+.16
	if portal_height > underside:
		_box(self, "StairPortalLintel", Vector3(0,(portal_height+underside)*.5,-.09),
			Vector3(CLEAR_WIDTH,portal_height-underside,.18), _shell, true)


func _build_door() -> void:
	# Lift-free horizontal sliding fire door. The closed body occupies the
	# original aperture, so entering at speed or from the side cannot bypass it.
	_box(self, "EntryJambLeft", Vector3(-0.82,1.18,0.02), Vector3(0.12,2.36,0.24), _steel, true)
	_box(self, "EntryJambRight", Vector3(0.82,1.18,0.02), Vector3(0.12,2.36,0.24), _steel, true)
	_box(self, "EntryHeader", Vector3(0,2.37,0.02), Vector3(1.79,0.20,0.24), _steel, true)
	var leaf_parent: Node3D = self
	var leaf_offset := Vector3(0,DOOR_HEIGHT * 0.5,DOOR_TRACK_Z)
	if arrival_only:
		_arrival_hinge = Node3D.new()
		_arrival_hinge.name = "ArrivalDoorHinge"
		_arrival_hinge.position = Vector3(-0.75,0,DOOR_TRACK_Z)
		add_child(_arrival_hinge)
		leaf_parent = _arrival_hinge
		leaf_offset = Vector3(0.75,DOOR_HEIGHT * 0.5,0)
	_door_body = _box(leaf_parent, "FireDoorCollision", leaf_offset,
		Vector3(1.61,DOOR_HEIGHT,0.13), _paint, true) as StaticBody3D
	_box(_door_body, "Kickplate", Vector3(0,-0.87,-0.074), Vector3(1.55,0.34,0.028), _steel)
	_box(_door_body, "PushBar", Vector3(0,-0.15,-0.122), Vector3(1.09,0.10,0.072), _steel)
	_box(_door_body, "FrostedWindowFrame", Vector3(0.25,0.52,-0.079), Vector3(0.39,0.46,0.034), _steel)
	_box(_door_body, "FrostedPane", Vector3(0.25,0.52,-0.099), Vector3(0.32,0.38,0.018), _lighting)
	_box(_door_body, "VestibulePushBar", Vector3(0,-0.15,0.122), Vector3(1.09,0.10,0.072), _steel)
	_box(_door_body, "VestibuleWindowFrame", Vector3(0.25,0.52,0.079), Vector3(0.39,0.46,0.034), _steel)
	_box(_door_body, "VestibuleFrostedPane", Vector3(0.25,0.52,0.099), Vector3(0.32,0.38,0.018), _lighting)
	var sign_z := -0.201 if portal_height>0.0 else -0.117
	_label("STAIRWELL     %02dF" % target_floor, Vector3(0,2.55,sign_z), PI, 0.0065, Color(0.78,0.91,0.80))
	_door_indicator = StandardMaterial3D.new()
	_door_indicator.albedo_color = Color(0.85,0.48,0.30)
	_door_indicator.emission_enabled = true
	_door_indicator.emission = _door_indicator.albedo_color
	_door_indicator.emission_energy_multiplier = 0.65
	_box(self, "CardReaderBase", Vector3(-0.725,1.32,-0.117), Vector3(0.16,0.24,0.08), _steel)
	_box(self, "CardReaderSignal", Vector3(-0.725,1.365,-0.165), Vector3(0.10,0.024,0.018), _door_indicator)
	_interactor = Interactable.new()
	_interactor.name = "FireDoorUse"
	_interactor.position = Vector3(0.0,1.04,DOOR_TRACK_Z)
	_interactor.kind = "stair_fire_door"
	_interactor.prompt_text = "[E] 推开楼梯防火门 — %02dF" % target_floor
	_interactor.triggered.connect(_on_door_interaction)
	add_child(_interactor)

func _on_door_interaction(_node: Interactable, actor: Node) -> void:
	if actor == null or not actor is Node3D:
		return
	var local_actor := to_local((actor as Node3D).global_position)
	if arrival_only:
		if _arrival_motion != 0 or absf(local_actor.x) > 1.38 or absf(local_actor.y) > 0.95 or absf(local_actor.z) > 2.05:
			return
		if door_open and _arrival_threshold_occupied(actor):
			GameState.emit_signal("dialogue_requested", "楼梯防火门", "退离门槛后再关门。", 1.4)
			return
		_arrival_actor = actor as Node3D
		_swing_arrival_door(not door_open)
		return
	if door_open:
		return
	if absf(local_actor.x) > 1.38 or local_actor.z > 0.43 or absf(local_actor.y) > 0.95:
		return
	if gate_check.is_valid() and not gate_check.call():
		GameState.emit_signal("dialogue_requested", "防火门门禁", locked_reason, 3.2)
		AudioManager.play_sfx("ui_click", -8.0, 0.65)
		return
	door_open = true
	fire_door_opening.emit()
	_player = actor as Node3D
	_interactor.enabled = false
	_door_indicator.emission = Color(0.51,0.81,0.61)
	_door_indicator.albedo_color = Color(0.45,0.68,0.52)
	var open_tween := create_tween()
	open_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	open_tween.tween_property(_door_body, "position:x", -1.85, 0.48).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	open_tween.tween_callback(_stow_open_exit_leaf)
	AudioManager.play_door(global_position, true, "metal", -8.0)


func _stow_open_exit_leaf() -> void:
	# The panel slides into the stair pocket, not through an adjacent room.
	_door_body.hide()
	_door_body.set_deferred("collision_layer", 0)

func _arrival_threshold_occupied(actor: Node3D) -> bool:
	if not is_instance_valid(actor):
		return false
	var p := to_local(actor.global_position)
	return absf(p.x) < 1.14 and absf(p.y) < 1.0 and absf(p.z - DOOR_TRACK_Z) < 0.59


func _swing_arrival_door(opening: bool) -> void:
	if _arrival_tween != null and _arrival_tween.is_valid():
		_arrival_tween.kill()
	_arrival_motion = 1 if opening else -1
	if opening and not door_open:
		fire_door_opening.emit()
	_interactor.enabled = false
	_door_body.collision_layer = 0
	_arrival_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var sweep := _arrival_tween.tween_property(_arrival_hinge, "rotation:y", -PI*0.5 if opening else 0.0, 0.42)
	sweep.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_arrival_tween.tween_callback(_finish_arrival_swing.bind(opening))
	AudioManager.play_door(global_position, opening, "metal", -8.0)


func _finish_arrival_swing(opened: bool) -> void:
	if not opened and _arrival_threshold_occupied(_arrival_actor):
		_swing_arrival_door(true)
		return
	_arrival_hinge.rotation.y = -PI*0.5 if opened else 0.0
	_arrival_motion = 0
	door_open = opened
	_door_body.collision_layer = 1
	_interactor.prompt_text = "[E] 关上防火门" if opened else "[E] 打开防火门"
	_interactor.enabled = true
	_door_indicator.albedo_color = Color(0.45,0.68,0.52) if opened else Color(0.62,0.65,0.58)
	_door_indicator.emission = _door_indicator.albedo_color


func _physics_process(_dt: float) -> void:
	if arrival_only:
		if _arrival_motion == -1 and _arrival_threshold_occupied(_arrival_actor):
			_swing_arrival_door(true)
		return
	if _latched or not door_open or not is_instance_valid(_player):
		return
	var p := to_local(_player.global_position)
	if not upper_door_open:
		_upper_interactor.enabled = not _upper_opening and _on_upper_landing(p)
		return
	if not _on_upper_landing(p) or p.z < _landing_z():
		return
	_latched = true
	call_deferred("_emit_transition")

func _emit_transition() -> void:
	if is_inside_tree():
		emit_signal("upper_landing_reached", target_floor)

func _box(parent: Node3D, n: String, pos: Vector3, dims: Vector3, mat: Material, collides: bool = false) -> Node3D:
	var holder: Node3D
	if collides:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		var shape := BoxShape3D.new()
		shape.size = dims
		var c := CollisionShape3D.new()
		c.shape = shape
		body.add_child(c)
		holder = body
	else:
		holder = Node3D.new()
	holder.name = n
	holder.position = pos
	var mesh := BoxMesh.new()
	mesh.size = dims
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	holder.add_child(m)
	parent.add_child(holder)
	return holder

func _beam(parent: Node3D, n: String, a: Vector3, b: Vector3, mat: Material, width: float) -> void:
	var beam := _box(parent,n,(a+b)*0.5,Vector3(width,width,a.distance_to(b)),mat)
	beam.look_at(to_global(b), Vector3.UP)

func _label(text: String, at: Vector3, yaw: float, pixel: float, col: Color) -> void:
	var lab := Label3D.new()
	lab.text = text
	lab.position = at
	lab.rotation.y = yaw
	lab.font_size = 29
	lab.pixel_size = pixel
	lab.modulate = col
	lab.outline_size = 0
	lab.shaded = false
	add_child(lab)

