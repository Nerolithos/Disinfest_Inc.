extends Node
## Fantasy-only thrown prop, at most one. Inventory ownership is unchanged.
const Art = preload("res://src/items/ArmouryProps.gd")
const DISPLAY_SCALE := 0.79
const TIP_TRAVEL := 0.69 * DISPLAY_SCALE
const LODGE_DEPTH := 0.42 * DISPLAY_SCALE
enum {IN_HAND, WINDUP, FLIGHT, LODGED, RETRIEVING}

var state := IN_HAND
var _player: CharacterBody3D
var _prop: Node3D
var _host: Node3D
var _host_offset := Transform3D.IDENTITY
var _remaining := 0.0
var _vel := Vector3.ZERO
var _timer := 0.0
var _was_attached := false
var _pull_from := Transform3D.IDENTITY
var _hand: Node3D

func bind(player: CharacterBody3D, hand: Node3D) -> void:
	_player = player
	_hand = hand

func pending_or_away() -> bool:
	return state != IN_HAND

func away() -> bool:
	return state in [FLIGHT, LODGED, RETRIEVING]

func windup() -> void:
	if state == IN_HAND:
		state = WINDUP
		_timer = 0.13

func interrupt() -> void:
	if state == WINDUP:
		reset()
	elif state == RETRIEVING:
		state = LODGED

func reset() -> void:
	if is_instance_valid(_prop):
		_prop.hide()
		_prop.queue_free()
	_prop = null
	_host = null
	_was_attached = false
	state = IN_HAND

func try_retrieve() -> bool:
	if state != LODGED or not is_instance_valid(_prop):
		return false
	var chest := _player.global_position + Vector3.UP * 1.1
	var to_hilt := _prop.global_position - chest
	if to_hilt.length() > 2.45:
		return false
	var aim: Vector3 = _player.call("katana_action_direction")
	if to_hilt.length() > 0.70 and aim.dot(to_hilt.normalized()) < 0.54:
		return false
	var ray := PhysicsRayQueryParameters3D.create(chest, _prop.global_position, 1, [_player.get_rid()])
	if not _player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return false
	_timer = 0.24
	_pull_from = _prop.global_transform
	state = RETRIEVING
	_player.call("_play_anim", "Attack_Katana_Retrieve", 0.05, false, 1.35)
	_player.set("action_lock_timer", 0.34)
	_player.set("attack_cooldown", 0.37)
	return true

func tick(delta: float) -> void:
	if state == IN_HAND:
		return
	if state == WINDUP:
		_timer -= delta
		if _timer <= 0.0 and is_instance_valid(_hand):
			_launch()
		return
	if not is_instance_valid(_prop):
		reset()
		return
	if state == RETRIEVING:
		_timer -= delta
		if is_instance_valid(_hand):
			var t := smoothstep(0.25, 1.0, clampf(1.0 - _timer / 0.24, 0.0, 1.0))
			var hand_pose := _hand.global_transform
			hand_pose.basis = hand_pose.basis.orthonormalized().scaled(Vector3.ONE * DISPLAY_SCALE)
			_prop.global_transform = _pull_from.interpolate_with(hand_pose, t)
		if _timer <= 0.0:
			AudioManager.play_sfx_3d("item_use", _player.global_position, -8.0, 0.95)
			reset()
		return
	if state == LODGED:
		if is_instance_valid(_host):
			_prop.global_transform = _host.global_transform * _host_offset
		elif _was_attached:
			_settle(_prop.global_position)
		return

	var direction := _vel.normalized()
	var start := _prop.global_position
	var tip := start + direction * TIP_TRAVEL
	var travel := _vel * delta
	var q := PhysicsRayQueryParameters3D.create(tip, tip + travel, 1 | 4, [_player.get_rid()])
	q.hit_from_inside = true
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_impact(hit, direction)
		return
	_prop.global_position = start + travel
	_remaining -= travel.length()
	if _remaining <= 0.0:
		_settle(_prop.global_position + direction * 0.21)

func _launch() -> void:
	_prop = Art.model("katana")
	_prop.name = "DeployedKatana"
	add_child(_prop)
	_prop.top_level = true
	var dir: Vector3 = _player.call("katana_action_direction")
	_prop.global_position = _hand.global_position
	var chest := _player.global_position + Vector3.UP * 1.16
	var space := _player.get_world_3d().direct_space_state
	var focus_probe := PhysicsRayQueryParameters3D.create(chest, chest + dir * 8.0, 1 | 4, [_player.get_rid()])
	focus_probe.hit_from_inside = true
	var aim_hit := space.intersect_ray(focus_probe)
	# Start at the shown hand, but converge onto the player's aim rather
	# than carrying the arm's sideways offset down the entire room.
	var focus: Vector3 = aim_hit.get("position", chest + dir * 8.0)
	if (focus - _prop.global_position).dot(dir) > 0.18:
		dir = (focus + dir * 0.075 - _prop.global_position).normalized()
	var up := Vector3.FORWARD if absf(dir.y) > 0.96 else Vector3.UP
	_prop.global_basis = Basis.looking_at(dir, up, true).scaled(Vector3.ONE * DISPLAY_SCALE)
	_vel = dir * 15.0
	_remaining = 8.0
	state = FLIGHT
	# Check from the avatar to the hand and along the initial blade. The
	# authored reach pose cannot deploy the blade from the far side of cover.
	var hand_clear := PhysicsRayQueryParameters3D.create(chest, _prop.global_position, 1, [_player.get_rid()])
	hand_clear.hit_from_inside = true
	var caught := space.intersect_ray(hand_clear)
	if not caught.is_empty():
		_settle(caught.position - dir * 0.21)
		return
	var q := PhysicsRayQueryParameters3D.create(_prop.global_position, _prop.global_position + dir * TIP_TRAVEL, 1 | 4, [_player.get_rid()])
	q.hit_from_inside = true
	var initial := _player.get_world_3d().direct_space_state.intersect_ray(q)
	if not initial.is_empty():
		_impact(initial, dir)


func _impact(hit: Dictionary, direction: Vector3) -> void:
	var contact: Vector3 = hit.position
	var foe := hit.collider as Node3D
	if is_instance_valid(foe) and foe.is_in_group("enemies") and foe.has_method("take_damage"):
		_prop.global_position = contact - direction * LODGE_DEPTH
		_host = foe
		_host_offset = foe.global_transform.affine_inverse() * _prop.global_transform
		_was_attached = true
		state = LODGED
		foe.call("take_damage", 52.0, direction * 2.5, false)
		AudioManager.play_sfx_3d("melee_hit", contact, -6.0, 1.06)
	else:
		_settle(contact - direction * 0.28)

func _settle(near: Vector3) -> void:
	_host = null
	_was_attached = false
	var q := PhysicsRayQueryParameters3D.create(near + Vector3.UP * 0.15, near + Vector3.DOWN * 2.6, 1, [_player.get_rid()])
	var ground := _player.get_world_3d().direct_space_state.intersect_ray(q)
	# Space with no reachable floor (e.g. an outdoor void) cannot eat a
	# unique equipment slot or leave a loose item hanging in the air.
	if ground.is_empty():
		reset()
		return
	var dir := Vector3(_vel.x, 0.0, _vel.z).normalized()
	if dir.is_zero_approx():
		dir = Vector3.FORWARD
	_prop.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP, true).rotated(dir, PI * 0.5).scaled(Vector3.ONE * DISPLAY_SCALE), ground.position + Vector3.UP * 0.055)
	state = LODGED
