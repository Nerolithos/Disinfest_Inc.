extends Node
## Display-only first sighting. Never advances AI, effects, movement or weapons.
const SEARCH_INTERVAL := 0.083
const LINGER := 0.32
const PLAY_TIME := 1.40
const RANGE := 12.0
const INPUT_QUIET := 0.24
const WALK_LIMIT := 0.24

var _player: CharacterBody3D
var _motion: Node
var _wave_target: EnemyBase
var _candidate: EnemyBase
var _quiet := 0.0
var _next_scan := 0.0
var _dwell := 0.0
var _age := 0.0
var _visited: Dictionary = {}
var _floor := Vector2i(-1, -1)
var _plays := 0
var _has_wave := false
var _manual := false
var _manual_wait := 0.0


func bind(player: CharacterBody3D, motion: Node) -> void:
	_player = player
	_motion = motion


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not _manual and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (event as InputEventMouseMotion).screen_relative.length_squared() >= 4.0:
			interrupt()
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		interrupt()
	elif event is InputEventMouseButton and event.is_pressed():
		interrupt()
	elif event is InputEventJoypadButton and event.is_pressed():
		interrupt()
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.24:
		interrupt()


func interrupt() -> void:
	_quiet = INPUT_QUIET
	_candidate = null
	_dwell = 0.0
	_cancel()


func manual_active() -> bool:
	return _manual


func request_manual() -> void:
	interrupt()
	_manual = true
	_manual_wait = 0.0
	_has_wave = true


func _cancel() -> void:
	_manual = false
	if _has_wave:
		_has_wave = false
		_wave_target = null
		_age = 0.0
		_motion.set_greeting(0.0, 0.0, Vector3.INF)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(_motion):
		return
	var context := Vector2i(int(GameState.global_seed), int(GameState.current_floor))
	if context != _floor:
		_floor = context
		_visited.clear()
		_plays = 0
		interrupt()
	_quiet = maxf(0.0, _quiet - delta)
	var rig := _player.get("camera_rig") as CameraRig
	if _manual:
		_tick_manual(delta)
		return
	if not _eligible(rig):
		interrupt()
		return
	if _has_wave:
		if not is_instance_valid(_wave_target):
			_cancel()
			return
		# Raised hand is dropped as soon as a real threat starts, an enemy
		# crosses behind cover, or an action invalidates the standing pose.
		if _threat_now() or not _seen_in_camera(_wave_target, rig):
			interrupt()
			return
		_age += delta
		if _age >= PLAY_TIME:
			_cancel()
			_quiet = 0.68
			return
		_motion.set_greeting(_age / PLAY_TIME, 1.0, _wave_target.global_position)
		return
	_next_scan -= delta
	if _quiet > 0.0 or _next_scan > 0.0:
		return
	_next_scan = SEARCH_INTERVAL
	var next := _visible_candidate(rig)
	if next != _candidate:
		_candidate = next
		_dwell = 0.0
	elif is_instance_valid(_candidate):
		_dwell += SEARCH_INTERVAL
		if _dwell >= LINGER:
			_wave_target = _candidate
			_has_wave = true
			_visited[_wave_target.get_instance_id()] = true
			_candidate = null
			_dwell = 0.0
			_age = 0.0
			_plays += 1
			_motion.set_greeting(0.0, 1.0, _wave_target.global_position)


func _tick_manual(delta: float) -> void:
	var swim: RefCounted = _player.get("swim_controller")
	var v := _player.get_real_velocity()
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if (not _player.is_on_floor() or input.length_squared() > 0.01
			or Vector2(v.x, v.z).length_squared() > WALK_LIMIT * WALK_LIMIT
			or _player.get("is_dead") or _player.get("is_crouching") or _player.get("is_dodging")
			or float(_player.get("action_lock_timer")) > 0.0
			or (swim != null and bool(swim.get("swimming")))):
		interrupt()
		return
	if _motion.long_prop_occupies_hands() or _motion.get("_state") != "Idle":
		_manual_wait += delta
		if _manual_wait >= 1.0:
			interrupt()
		return
	if _age <= 0.0:
		var acoustics := _player.get_node_or_null("PlayerAcoustics")
		if acoustics != null and acoustics.has_method("greet"):
			acoustics.call("greet")
	_age += delta
	if _age >= PLAY_TIME:
		_cancel()
		_quiet = 0.68
		return
	var visual := _player.get("_visual_root") as Node3D
	var focus := visual.global_position - visual.global_basis.z * 3.0 + Vector3.UP * 1.5
	_motion.set_greeting(_age / PLAY_TIME, 1.0, focus)


func _eligible(rig: CameraRig) -> bool:
	if rig == null or rig.get_camera() == null or rig.is_rifle_scoped():
		return false
	var v := _player.get_real_velocity()
	if Vector2(v.x, v.z).length_squared() > WALK_LIMIT * WALK_LIMIT or not _player.is_on_floor():
		return false
	if Input.get_vector("move_left", "move_right", "move_forward", "move_back").length_squared() > 0.01:
		return false
	for action in ["move_left", "move_right", "move_forward", "move_back", "sprint", "dodge", "interact", "attack_primary", "attack_secondary"]:
		if Input.is_action_pressed(action):
			return false
	var swim: RefCounted = _player.get("swim_controller")
	if swim != null and bool(swim.get("swimming")):
		return false
	return (not bool(_player.get("is_dead")) and not bool(_player.get("is_dodging"))
		and not bool(_player.get("is_crouching")) and float(_player.get("action_lock_timer")) <= 0.0
		and float(_player.get("attack_cooldown")) <= 0.0 and _motion.get("_state") == "Idle"
		and not _motion.long_prop_occupies_hands()
		and String(_player.call("get_equipped_item_id")) not in ["scoped_rifle", "shotgun"])


func _eligible_enemy(enemy: EnemyBase) -> bool:
	if not is_instance_valid(enemy) or not enemy.is_visible_in_tree() or enemy.hp <= 0.0 or enemy.state == EnemyBase.AIState.DEAD:
		return false
	if enemy.enemy_kind in ["mimic", "hedge_guest"] and not enemy._mimic_revealed:
		return false
	if enemy.is_water_invisible and is_instance_valid(enemy._visual) and not enemy._visual.is_visible_in_tree():
		return false
	return true


func _target_point(enemy: EnemyBase) -> Vector3:
	var height := 1.2
	if enemy.enemy_kind == "ceiling_stalker": height = 1.60
	if enemy.enemy_kind == "hedge_guest": height = 0.75
	if enemy.is_boss: height = 1.65
	return enemy.global_position + Vector3.UP * height


func _unblocked(origin: Vector3, target: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(origin, target, 1, [_player.get_rid()])
	q.hit_from_inside = true
	return _player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _seen_in_camera(enemy: EnemyBase, rig: CameraRig) -> bool:
	if not _eligible_enemy(enemy) or _player.global_position.distance_squared_to(enemy.global_position) > RANGE * RANGE:
		return false
	var cam := rig.get_camera()
	var eye := _player.global_position + Vector3.UP * 1.37
	var center := _target_point(enemy)
	# Check body points, not an icon or a shader-dissolved wall. Isometric
	# must still pass the player's uncut physical wall rays.
	for pt in [center, center - Vector3.UP * 0.32]:
		if not cam.is_position_in_frustum(pt) or not _unblocked(eye, pt):
			continue
		if rig.get_effective_mode() == CameraRig.Mode.ISOMETRIC or _unblocked(cam.global_position, pt):
			return true
	return false


func _threat_now() -> bool:
	var observer := _player.global_position
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe := node as EnemyBase
		if not _eligible_enemy(foe):
			continue
		var dist := observer.distance_to(foe.global_position)
		var dangerous := foe.state in [EnemyBase.AIState.TELEGRAPH, EnemyBase.AIState.ATTACK]
		dangerous = (dangerous and dist < RANGE) or (foe.state == EnemyBase.AIState.CHASE and dist < maxf(foe.attack_range + 0.96, 3.25))
		if dangerous and _unblocked(observer + Vector3.UP * 1.37, _target_point(foe)):
			return true
	return false


func _visible_candidate(rig: CameraRig) -> EnemyBase:
	if _threat_now():
		return null
	var winner: EnemyBase = null
	var best := INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var foe := node as EnemyBase
		if not is_instance_valid(foe) or _visited.has(foe.get_instance_id()):
			continue
		var d := _player.global_position.distance_squared_to(foe.global_position)
		if d < best and _seen_in_camera(foe, rig):
			best = d
			winner = foe
	return winner
