class_name AnomalyManager
extends Node
## Composable Floor Anomaly System:
##   - WEEPING_OBSERVER: entities freeze when observed & lit
##   - WATER_RIPPLES: invisible aquatic/pool entities reveal location via shader ripples
##   - SHIFTING_CORRIDOR: periodic corridor partition shift with audio telegraph & safe path
##   - POWER_CONTAINMENT / POWER_SHIFT_DOORS: restoring breaker power stabilizes doors & patrols
##   - WRONG_FLOOR_NUMBER / MIRROR_DIVERGENCE: environmental storytelling anomalies

var active_anomalies: Array[String] = []
var water_materials: Array[ShaderMaterial] = []
var shift_partitions: Array[Node3D] = []
var power_restored: bool = false
var player_ref: Node3D

var _ripples := PackedVector4Array()
var _shallow_blueprint: FloorBlueprint
var _ripple_idx: int = 0
var _shift_timer: float = 14.0
var _shift_phase: bool = false
var _water_step_timer: float = 0.0


func _ready() -> void:
	_ripples.resize(8)
	_reset_water_tracks()


func _reset_water_tracks() -> void:
	_ripples.fill(Vector4(0, 0, 0, -1.0))
	_ripple_idx = 0
	_water_step_timer = 0.0


func _standing_in_pool(at: Vector3) -> bool:
	if _shallow_blueprint == null:
		return false
	var tile := _shallow_blueprint.world_to_cell(at)
	return at.y < 0.25 and _shallow_blueprint.get_cell(tile.x, tile.y) == FloorBlueprint.CellType.WATER


func setup(anomalies: Array[String], w_mats: Array[ShaderMaterial], partitions: Array[Node3D], player: Node3D) -> void:
	active_anomalies = anomalies.duplicate()
	water_materials = w_mats
	_shallow_blueprint = w_mats[0].get_meta("shallow_blueprint", null) as FloorBlueprint if not w_mats.is_empty() else null
	_reset_water_tracks()
	for material in water_materials:
		material.set_shader_parameter("ripples", _ripples)
	shift_partitions = partitions
	player_ref = player
	power_restored = false
	_shift_timer = 14.0
	_shift_phase = false


func spawn_water_ripple(world_pos: Vector3, strength: float = 0.85) -> void:
	_ripples[_ripple_idx] = Vector4(world_pos.x, strength, world_pos.z, 0.01)
	_ripple_idx = (_ripple_idx + 1) % 8


func restore_power() -> void:
	if power_restored:
		return
	power_restored = true
	AudioManager.play_sfx("door_open", -4.0, 0.78)
	GameState.emit_signal("dialogue_requested", "配电系统", "备用电力已恢复。本层异常门禁连接已稳定，部分敌对巡逻区域受限。", 5.0)
	# Constrain enemy vision/speed slightly when room lighting stabilizes
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e.has_method("on_power_restored"):
			e.on_power_restored()


func _process(delta: float) -> void:
	# Update water ripples shader array
	if not water_materials.is_empty():
		var dirty := false
		for i in range(8):
			if _ripples[i].w > 0.0:
				var r := _ripples[i]
				r.w += delta
				if r.w > 2.4:
					r.w = -1.0
				_ripples[i] = r
				dirty = true
		if dirty:
			for wm in water_materials:
				if is_instance_valid(wm):
					wm.set_shader_parameter("ripples", _ripples)

		# Emit ripples under moving player and enemies in Pool floors!
		_water_step_timer -= delta
		if _water_step_timer <= 0.0:
			_water_step_timer = 0.42
			if player_ref and is_instance_valid(player_ref) and player_ref is CharacterBody3D:
				if _standing_in_pool(player_ref.global_position) and (player_ref as CharacterBody3D).velocity.length() > 0.4:
					spawn_water_ripple(player_ref.global_position, 0.43)
			if active_anomalies.has("WATER_RIPPLES"):
				for e in get_tree().get_nodes_in_group("enemies"):
					if is_instance_valid(e) and e is Node3D:
						spawn_water_ripple((e as Node3D).global_position)

	# Shifting corridor periodic anomaly (with unmistakable sound telegraph & safe open passage)
	if active_anomalies.has("SHIFTING_CORRIDOR") and not shift_partitions.is_empty():
		_shift_timer -= delta
		if _shift_timer <= 0.0:
			_shift_timer = 16.0
			_shift_phase = not _shift_phase
			AudioManager.play_sfx("horror_sting", -12.0, 1.15)
			GameState.emit_signal("message_logged", "建筑结构发出低沉轰鸣 — 走廊隔断正在重新排列。")
			for i in range(shift_partitions.size()):
				var p := shift_partitions[i]
				if not is_instance_valid(p):
					continue
				var target_y := 0.0 if ((i % 2 == 0) == _shift_phase) else -3.6
				var tw := create_tween()
				tw.tween_property(p, "position:y", target_y, 1.4).set_trans(Tween.TRANS_SINE)
