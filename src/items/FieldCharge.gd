extends Node3D
## Arcade inventory item. This is an abstract fictional area-effect; no real equipment behavior.
signal burst(at: Vector3)

const VISUAL_BLOOM := preload("res://src/rendering/effects/ArcadeBloom.gd")
const WORLD := 1 | (1 << 5)
const CENTER_HEIGHT := 0.065
const RADIUS := 3.25
const GRENADE_FUSE := 2.65
const BOSS_DAMAGE_FRACTION := 0.26
var timed := false
var _fuse_left := 0.0
var _flash_phase := 0.0
var _indicator: MeshInstance3D

func item_id() -> String:
	return "grenade" if timed else "c4"
var _model: Node3D
var _afterimage: Node3D
var _velocity := Vector3.ZERO
var _flight_age := 0.0
var _armed := false
var _throw_queued := false
var _burst_queued := false


static func model(is_timed := false) -> Node3D:
	if is_timed:
		return _timed_model()
	var visual := Node3D.new()
	visual.name = "SurveyPulse"
	var rubber := _paint(Color(0.16, 0.20, 0.19))
	var shell := _paint(Color(0.39, 0.42, 0.32))
	var bezel := _paint(Color(0.65, 0.58, 0.38))
	var glow := _paint(Color(0.37, 0.76, 0.63), true)
	_box(visual, Vector3(0.27, 0.128, 0.19), Vector3.ZERO, rubber)
	_box(visual, Vector3(0.24, 0.039, 0.16), Vector3(0.0, 0.050, 0.0), shell)
	for x in [-0.094, 0.094]:
		_box(visual, Vector3(0.021, 0.114, 0.191), Vector3(x, -0.005, 0), bezel)
	_box(visual, Vector3(0.084, 0.007, 0.025), Vector3(0.0, 0.073, -0.037), glow)
	var label := Label3D.new()
	label.text = "C4 / B"
	label.font_size = 27
	label.pixel_size = 0.003
	label.position = Vector3(0, 0.074, 0.026)
	label.rotation.x = -PI * 0.5
	label.modulate = Color(0.83, 0.84, 0.69)
	label.outline_size = 0
	visual.add_child(label)
	return visual


static func _timed_model() -> Node3D:
	# Fictional equipment art: compact ceramic pulse capsule and indicator collar.
	var visual := Node3D.new()
	visual.name = "PulseCapsule"
	var body := CapsuleMesh.new()
	body.radius = 0.059
	body.height = 0.178
	_part(visual, body, Vector3.ZERO, _paint(Color("#3b4843"))).rotation.z = PI * 0.5
	var cuff := CylinderMesh.new()
	cuff.height = 0.028
	cuff.top_radius = 0.060
	cuff.bottom_radius = 0.060
	for end in [-0.031, 0.031]:
		_part(visual, cuff, Vector3(end, 0, 0), _paint(Color("#242c2e"))).rotation.z = PI * 0.5
	var lens := BoxMesh.new()
	lens.size = Vector3(0.037, 0.010, 0.038)
	var indicator := _part(visual, lens, Vector3(0, 0.059, 0), _paint(Color("#8d2827"), true))
	indicator.name = "FuseIndicator"
	return visual


static func _part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position = pos
	parent.add_child(part)
	return part


static func _paint(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.72
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 0.6
	return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = pos
	parent.add_child(part)


func request_throw() -> void:
	if not _throw_queued and not is_instance_valid(_model) and GameState.get_item_count(item_id()) > 0:
		_throw_queued = true


func request_burst() -> void:
	if timed:
		return
	if _armed:
		_burst_queued = true
	elif is_instance_valid(_model):
		GameState.message_logged.emit("等待 C4 落地后再按 [B]")


func reset() -> void:
	if is_instance_valid(_afterimage):
		_afterimage.queue_free()
	_afterimage = null
	_throw_queued = false
	_burst_queued = false
	_armed = false
	_indicator = null
	_fuse_left = 0.0
	_flash_phase = 0.0
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null


func recover() -> void:
	if not timed and is_instance_valid(_model):
		GameState.add_item("c4", "C4", 1, "utility", "[7] 装备、左键投掷，落地后 [B] 引爆。")
	reset()


func _physics_process(dt: float) -> void:
	var player: Node = get_parent()
	if player.is_dead:
		_throw_queued = false
		_burst_queued = false
		return
	if _throw_queued:
		_throw_queued = false
		_launch(player)
	if not is_instance_valid(_model):
		return
	if not _armed:
		_fly(dt)
	if timed and is_instance_valid(_model):
		_fuse_left -= dt
		if _fuse_left <= 0.0:
			_activate(player)
			return
		# Sine pulse with a steady baseline; the light brightens on the prop,
		# not across the full screen. Keep the frequency below three Hz.
		_flash_phase = fposmod(_flash_phase + TAU * _warning_hz(_fuse_left) * dt, TAU)
		if is_instance_valid(_indicator):
			var mat := _indicator.material_override as StandardMaterial3D
			mat.emission_energy_multiplier = lerpf(0.45, 2.6, 0.5 + 0.5 * cos(_flash_phase))
	if _burst_queued and _armed:
		_burst_queued = false
		_activate(player)


static func _warning_hz(left: float) -> float:
	return lerpf(0.95, 2.9, 1.0 - clampf(left / GRENADE_FUSE, 0.0, 1.0))


func _launch(player: Node) -> void:
	if player.get_equipped_item_id() != item_id() or player._furniture.active() or player.is_dodging or player.action_lock_timer > 0.0 or player.attack_cooldown > 0.0:
		return
	if player.swim_controller != null and player.swim_controller.swimming:
		return
	if not GameState.consume_item(item_id()):
		return
	var facing: Vector3 = -player._visual_root.global_basis.z
	if player.camera_rig != null and player.camera_rig.current_mode != CameraRig.Mode.ISOMETRIC:
		facing = player.camera_rig.get_aim_forward()
	var horizontal := Vector3(facing.x, 0.0, facing.z).normalized()
	if horizontal.is_zero_approx():
		horizontal = -player.global_basis.z
	_model = model(timed)
	if timed:
		_fuse_left = GRENADE_FUSE
		_flash_phase = 0.0
		_indicator = _model.get_node("FuseIndicator") as MeshInstance3D
	_model.top_level = true
	add_child(_model)
	var release: Vector3 = player.global_position + Vector3.UP * (0.89 if player.is_crouching else 1.23)
	var held: Node3D = player._held_grenade if timed else player._held_charge
	if is_instance_valid(held):
		var palm: Vector3 = held.global_position
		if palm.distance_to(release) < 1.0 and palm.y > player.global_position.y + 0.36 and _ray(release, palm).is_empty():
			release = palm
	_model.global_position = release
	_model.rotation.y = atan2(-horizontal.x, -horizontal.z)
	_velocity = horizontal * 7.2 + Vector3.UP * (2.4 + clampf(facing.y * 5.0, -2.8, 1.8))
	_flight_age = 0.0
	AudioManager.play_sfx_3d("melee_swing", _model.global_position, -13.0, 1.26)
	GameState.message_logged.emit("手榴弹已投出" if timed else "C4 已投出")


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, WORLD))


func _fly(dt: float) -> void:
	_flight_age += dt
	var start := _model.global_position
	_velocity.y -= 17.0 * dt
	var next := start + _velocity * dt
	var distance := start.distance_to(next)
	var direction := start.direction_to(next)
	var impact := _ray(start, next + direction * CENTER_HEIGHT) if distance > 0.00001 else {}
	if not impact.is_empty():
		var n: Vector3 = impact["normal"]
		var point: Vector3 = impact["position"]
		_model.global_position = point + n * (CENTER_HEIGHT + 0.012)
		if n.y > 0.64 and _velocity.y <= 0.0:
			_model.rotation = Vector3(0.0, _model.rotation.y, 0.0)
			_model.global_position.y = point.y + CENTER_HEIGHT + 0.001
			_armed = true
			if not timed:
				AudioManager.play_sfx_3d("ui_click", point, -12.0, 1.15)
				GameState.message_logged.emit("C4 已就绪，按 [B] 引爆")
		else:
			_velocity = _velocity.slide(n) * 0.37
	else:
		_model.global_position = next
		_model.rotation.x += dt * 5.2
	if not timed and _flight_age > 3.0 and not _armed:
		recover()


func _activate(player: Node) -> void:
	var at := _model.global_position
	reset()
	var origin := at + Vector3.UP * 0.11
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy is Node3D or not enemy.has_method("defeat"):
			continue
		var target: Vector3 = enemy.global_position + Vector3.UP * 0.74
		if _in_field(origin,target):
			if enemy is EnemyBase and enemy.is_boss:
				# Respect the Auditor's phase floors, breaker shield and normal
				# damage/death signals rather than invoking scripted defeat.
				enemy.take_damage(enemy.max_hp * BOSS_DAMAGE_FRACTION, Vector3.ZERO, true)
			else:
				enemy.defeat()
	var player_center: Vector3 = player.global_position + Vector3.UP * 0.7
	if _in_field(origin,player_center):
		player.defeat()
	burst.emit(at)
	_effect(at)


func _in_field(origin: Vector3, actor: Vector3) -> bool:
	return origin.distance_squared_to(actor) < RADIUS * RADIUS and _ray(origin, actor).is_empty()


func _effect(at: Vector3) -> void:
	var field := VISUAL_BLOOM.new()
	field.name = "ArcadeOrangeBloom"
	_afterimage = field
	field.top_level = true
	field.position = at + Vector3.UP * 0.045
	add_child(field)
	AudioManager.play_sfx_3d("gunshot", at, -3.0, 0.55)
