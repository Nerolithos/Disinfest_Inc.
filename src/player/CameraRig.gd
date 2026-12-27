class_name CameraRig
extends Node3D
## Unified 3-Mode Camera System sharing the exact same real 3D world:
##   0 = First-Person (smooth head-bob, hides head mesh, clear weapon/flashlight framing)
##   1 = Third-Person Behind-the-Shoulder (DEFAULT, swept-sphere wall collision)
##   2 = Tactical Isometric / Top-Down (dynamic shader roof & foreground wall cutaway + Fog-of-War)
## Press V to cycle views; + / - changes only the third-person follow distance.

signal mode_changed(mode_index: int, mode_name: String)
signal scope_changed(active: bool)

enum Mode {
	FIRST_PERSON = 0,
	THIRD_PERSON = 1,
	ISOMETRIC = 2,
}

const MODE_NAMES := ["第一人称 (1ST PERSON)", "第三人称 (3RD PERSON)", "战术俯视 (ISOMETRIC)"]

var current_mode: int = Mode.THIRD_PERSON
var yaw: float = 0.0
var pitch: float = -0.18
var iso_yaw: float = 0.78 # 45-degree architectural isometric angle
var mouse_sensitivity: float = 0.0026
var bob_phase: float = 0.0
var _bob_weight := 0.0
var shake_trauma: float = 0.0
var shake_strength := 1.0

var _target_node: Node3D
var _camera: Camera3D
var _illustration: MeshInstance3D
var _camera_cast := PhysicsShapeQueryParameters3D.new()
var _pivot: Node3D
var _fp_anchor: Node3D
var _iso_anchor: Node3D
var _current_fov: float = 62.0
var _stable_view: Transform3D
var _scope_overlay: Control
var _scope_active := false
var _scope_yaw := 0.0
var _scope_pitch := 0.0
var _visual_kick := 0.0
var _crouch_cached := false
var _third_person_zoom_step := DEFAULT_THIRD_PERSON_ZOOM_STEP
const ScopeOverlay = preload("res://src/ui/RifleScopeOverlay.gd")
const SCOPE_FOV := 37.0
const SCOPE_LOOK := 0.43
const CAMERA_DISTANCE := 2.38
# Far, original default, near, close. All four use the same lens and wall sweep.
const THIRD_PERSON_CAMERA_DISTANCES := [3.25, CAMERA_DISTANCE, 1.79, 1.30]
const DEFAULT_THIRD_PERSON_ZOOM_STEP := 1
const CAMERA_MARGIN := 0.09


func setup(target: Node3D) -> void:
	_target_node = target
	_pivot = Node3D.new()
	_pivot.name = "CameraPivot"
	add_child(_pivot)

	# Sweep a sphere on the exact path used by the rendered camera.
	var sphere := SphereShape3D.new()
	sphere.radius = 0.16
	_camera_cast.shape = sphere
	_camera_cast.collision_mask = 1
	_camera_cast.collide_with_areas = false

	_fp_anchor = Node3D.new()
	_fp_anchor.name = "FPAnchor"
	add_child(_fp_anchor)

	_iso_anchor = Node3D.new()
	_iso_anchor.name = "IsoAnchor"
	add_child(_iso_anchor)

	_camera = Camera3D.new()
	_camera.name = "MainCamera"
	_camera.fov = 62.0
	_camera.near = 0.08
	_camera.far = 360.0
	_camera.current = true
	add_child(_camera)
	if DisplayServer.get_name() != "headless":
		_illustration = preload("res://src/rendering/IllustrationPass.gd").new()
		_camera.add_child(_illustration)

	var scope_layer := CanvasLayer.new()
	scope_layer.name = "ScopePresentation"
	scope_layer.layer = 9 # Stable above the scene and below GameUI (10).
	add_child(scope_layer)
	_scope_overlay = ScopeOverlay.new()
	_scope_overlay.name = "ScopeOverlay"
	_scope_overlay.hide()
	scope_layer.add_child(_scope_overlay)

	var gs := get_node_or_null("/root/GameState") if is_inside_tree() else null
	set_mode(gs.active_camera_mode if gs else Mode.THIRD_PERSON, true)


func get_camera() -> Camera3D:
	return _camera


func get_third_person_distance() -> float:
	return THIRD_PERSON_CAMERA_DISTANCES[_third_person_zoom_step]


func set_illustrated(value: bool) -> void:
	if is_instance_valid(_illustration):
		_illustration.change_style(value)


func is_illustrated() -> bool:
	return is_instance_valid(_illustration) and _illustration.visible


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6 and is_instance_valid(_illustration):
		if not get_tree().paused and not event.ctrl_pressed and not event.meta_pressed and not event.alt_pressed:
			set_illustrated(not is_illustrated())
			get_viewport().set_input_as_handled()
			return
	if not is_instance_valid(_camera) or get_tree().paused or get_effective_mode() != Mode.THIRD_PERSON:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.alt_pressed or key.ctrl_pressed or key.meta_pressed:
		return
	var step := 0
	match key.keycode:
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			step = 1
		KEY_MINUS, KEY_KP_SUBTRACT:
			step = -1
		_:
			if key.unicode == 43: # '+' on a non-US layout.
				step = 1
			elif key.unicode == 45:
				step = -1
	if step == 0:
		return
	_third_person_zoom_step = clampi(
		_third_person_zoom_step + step, 0, THIRD_PERSON_CAMERA_DISTANCES.size() - 1)
	get_viewport().set_input_as_handled()


func get_mode_name() -> String:
	return MODE_NAMES[current_mode]


func cycle_mode() -> void:
	if _scope_active:
		return # Holding focus never changes the saved unscoped mode.
	set_mode((current_mode + 1) % 3, false)


func set_mode(new_mode: int, instant: bool = false) -> void:
	set_rifle_scope(false)
	var previous_mode := current_mode
	current_mode = clampi(new_mode, 0, 2)
	if previous_mode == Mode.ISOMETRIC and current_mode != Mode.ISOMETRIC:
		yaw = iso_yaw
	elif previous_mode != Mode.ISOMETRIC and current_mode == Mode.ISOMETRIC:
		iso_yaw = yaw
	var gs := get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs:
		gs.active_camera_mode = current_mode

	_apply_view_presentation()
	emit_signal("mode_changed", current_mode, get_mode_name())
	if (instant or previous_mode != current_mode) and is_inside_tree() and _camera != null:
		# Do not sweep the viewpoint through ceilings/walls when changing modes.
		_snap_view(instant)


func get_effective_mode() -> int:
	return Mode.FIRST_PERSON if _scope_active else current_mode


func is_rifle_scoped() -> bool:
	return _scope_active


func set_rifle_scope(active: bool) -> void:
	if not is_instance_valid(_camera) or not is_instance_valid(_target_node) or active == _scope_active:
		return
	if active:
		_scope_yaw = iso_yaw if current_mode == Mode.ISOMETRIC else yaw
		_scope_pitch = -0.06 if current_mode == Mode.ISOMETRIC else pitch
	# Keep temporary pitch/yaw separate, especially the tactical orbit. Release
	# restores the exact normal view, and never persists the scope in GameState.
	_scope_active = active
	_visual_kick = 0.0
	_camera.h_offset = 0.0
	_camera.v_offset = 0.0
	_scope_overlay.visible = active
	_apply_view_presentation()
	_snap_view(true)
	scope_changed.emit(active)


func _apply_view_presentation() -> void:
	var mode := get_effective_mode()
	RenderingServer.global_shader_parameter_set("iso_cutaway_enabled", 1.0 if mode == Mode.ISOMETRIC else 0.0)
	if is_instance_valid(_target_node) and _target_node.has_method("set_first_person_visibility"):
		_target_node.set_first_person_visibility(mode == Mode.FIRST_PERSON)


func _snap_view(snap_fov: bool) -> void:
	_update_anchors(0.0, 0.0, _crouch_cached)
	_stable_view = _desired_transform()
	_camera.global_transform = _stable_view
	if snap_fov:
		_current_fov = _desired_fov()
		_camera.fov = _current_fov


func push_weapon_recoil(heavy: bool) -> void:
	# Presentation-only screen lift; does not accumulate in input yaw or pitch.
	_visual_kick = minf(_visual_kick + (0.036 if heavy else 0.014), 0.065)


func set_shake_strength(strength: float) -> void:
	shake_strength = clampf(strength, 0.0, 1.0)
	if shake_strength <= 0.0 and is_instance_valid(_camera):
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0


func add_shake(amount: float) -> void:
	shake_trauma = min(1.0, shake_trauma + amount)


func handle_mouse_motion(relative: Vector2) -> void:
	if _scope_active:
		_scope_yaw -= relative.x * mouse_sensitivity * SCOPE_LOOK
		_scope_pitch = clampf(_scope_pitch - relative.y * mouse_sensitivity * SCOPE_LOOK, -1.22, 1.24)
		# The next input event might be a shot before the next physics frame.
		# Updating here keeps the displayed center and the shot ray in agreement.
		_snap_view(false)
	elif current_mode == Mode.ISOMETRIC:
		# Smooth horizontal tactical orbit in Isometric mode
		iso_yaw -= relative.x * mouse_sensitivity * 0.75
	else:
		yaw -= relative.x * mouse_sensitivity
		var min_p := -1.25 if current_mode == Mode.FIRST_PERSON else -0.95
		var max_p := 1.32 if current_mode == Mode.FIRST_PERSON else 0.85
		pitch = clamp(pitch - relative.y * mouse_sensitivity, min_p, max_p)


func get_aim_forward() -> Vector3:
	if _camera == null:
		return Vector3.FORWARD
	return _camera.project_ray_normal(_camera.get_viewport().get_visible_rect().get_center())


func get_move_basis() -> Basis:
	var y_rot := _scope_yaw if _scope_active else (iso_yaw if current_mode == Mode.ISOMETRIC else yaw)
	return Basis(Vector3.UP, y_rot)


func update_camera(delta: float, move_speed: float, is_crouching: bool, step_phase := -1.0) -> void:
	if _target_node == null or _camera == null:
		return

	_crouch_cached = is_crouching
	if _scope_active and get_tree().paused:
		set_rifle_scope(false)
	# Absorb each footfall, then settle in place without rewinding the phase.
	if step_phase >= 0.0:
		bob_phase = step_phase * TAU
	var goal := smoothstep(.4, 3.8, move_speed) if step_phase >= 0.0 else 0.0
	if is_crouching:
		goal *= .62
	_bob_weight = lerpf(_bob_weight, goal, 1.0 - exp(-delta * 13.0))

	_update_anchors(delta, move_speed, is_crouching)

	var target_xform := _desired_transform()
	var blend := 1.0 if _scope_active else 1.0 - exp(-13.5 * delta)
	if _stable_view.origin.distance_to(target_xform.origin) > 18.0:
		blend = 1.0 # Teleport snap on floor transition
	var smoothed := _stable_view.interpolate_with(target_xform, blend)
	if get_effective_mode() == Mode.THIRD_PERSON:
		# Retraction is immediate. Smooth only the safe extension so the previous
		# position cannot temporarily place the view behind a corner.
		smoothed.origin = _clip_camera_path(_pivot.global_position, smoothed.origin)
	_stable_view = smoothed
	_camera.global_transform = Transform3D(smoothed.basis * Basis(Vector3.RIGHT, _visual_kick), smoothed.origin)
	_visual_kick = move_toward(_visual_kick, 0.0, delta * (0.19 if _scope_active else 0.15))

	_current_fov = lerp(_current_fov, _desired_fov(), 1.0 - exp(-10.0 * delta))
	_camera.fov = _current_fov

	# Subtle trauma shake
	if shake_trauma > 0.001 and not _scope_active:
		var s := shake_trauma * shake_trauma * 0.14 * shake_strength
		_camera.h_offset = randf_range(-s, s)
		_camera.v_offset = randf_range(-s, s)
		shake_trauma = max(0.0, shake_trauma - delta * 2.2)
	else:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		shake_trauma = maxf(0.0, shake_trauma - delta * 2.2)

	# Update shader globals so Isometric cutaway tracks player & camera smoothly
	RenderingServer.global_shader_parameter_set("iso_player_pos", _target_node.global_position)
	RenderingServer.global_shader_parameter_set("iso_camera_pos", _camera.global_position)


func _update_anchors(_delta: float, move_speed: float, is_crouching: bool) -> void:
	var base_pos := _target_node.global_position
	var eye_h := 1.02 if is_crouching else 1.40
	var bob_y := -cos(bob_phase - .42) * .018 * _bob_weight
	var bob_x := -sin(bob_phase * .5 + .6) * .012 * _bob_weight

	# 1. First-person anchor
	_fp_anchor.global_position = base_pos + Vector3(0.0, eye_h + bob_y, 0.0)
	_fp_anchor.global_rotation = Vector3(pitch, yaw, 0.0)
	_fp_anchor.translate_object_local(Vector3(bob_x, 0.0, -0.06))

	# 2. Third-person pivot (slight right-shoulder offset for crisp framing)
	var shoulder_right := Basis(Vector3.UP, yaw) * Vector3(0.35, 0.0, 0.0)
	var shoulder_center := base_pos + Vector3(0.0, 0.96 if is_crouching else 1.18, 0.0)
	_pivot.global_position = _clip_camera_path(shoulder_center, shoulder_center + shoulder_right)
	_pivot.global_rotation = Vector3(pitch, yaw, 0.0)

	# 3. Tactical Isometric anchor (high elevated 52-degree tactical sightline)
	var iso_dist := 11.2
	var iso_h := 12.2
	var offset := Vector3(sin(iso_yaw) * iso_dist, iso_h, cos(iso_yaw) * iso_dist)
	_iso_anchor.global_position = base_pos + offset
	_iso_anchor.look_at(base_pos + Vector3(0.0, 0.85, 0.0), Vector3.UP)


func _desired_transform() -> Transform3D:
	if _scope_active:
		var eye := _target_node.global_position + Vector3.UP * (1.02 if _crouch_cached else 1.40)
		var aim_basis := Basis.from_euler(Vector3(_scope_pitch, _scope_yaw, 0.0))
		var aim_origin := _clip_camera_path(eye, eye - aim_basis.z * .045)
		return Transform3D(aim_basis, aim_origin)
	match current_mode:
		Mode.FIRST_PERSON:
			return _fp_anchor.global_transform
		Mode.THIRD_PERSON:
			var view_basis := _pivot.global_basis
			var origin := _pivot.global_position
			var chase := _clip_camera_path(origin, origin + view_basis.z * get_third_person_distance())
			return Transform3D(view_basis, chase)
		Mode.ISOMETRIC:
			return _iso_anchor.global_transform
	return _pivot.global_transform


func _clip_camera_path(from: Vector3, to: Vector3) -> Vector3:
	if not is_inside_tree() or from.distance_squared_to(to) < 0.0001:
		return to
	var space := get_world_3d().direct_space_state
	if space == null:
		return to
	var travel := to - from
	_camera_cast.transform = Transform3D(Basis.IDENTITY, from)
	_camera_cast.motion = travel
	var fractions := space.cast_motion(_camera_cast)
	if fractions.size() < 2 or fractions[0] >= 1.0:
		return to
	return from + travel.normalized() * maxf(0.0, travel.length() * fractions[0] - CAMERA_MARGIN)


func _desired_fov() -> float:
	if _scope_active:
		return SCOPE_FOV
	match current_mode:
		Mode.FIRST_PERSON:
			return 74.0
		Mode.THIRD_PERSON:
			return 57.0
		Mode.ISOMETRIC:
			return 42.0
	return 60.0
