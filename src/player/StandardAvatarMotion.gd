extends Node
## Retarget sampled CC0 locomotion to this VRoid rig; layer original equipment poses on top.

signal sprint_support_changed(enabled: bool)

const RIG_PREFIX := "J_Bip_"
const Face = preload("res://src/player/StandardAvatarFace.gd")
const Furniture = preload("res://src/player/AvatarFurnitureAction.gd")
const SipProp = preload("res://src/player/AvatarSipProp.gd")
const DashRhythm = preload("res://src/player/DashRhythm.gd")
const ShotgunAccent = preload("res://src/player/ShotgunAccent.gd")
const SideKickPose = preload("res://assets/animations/accad_side_kick.gd")
const SlideSource = preload("res://assets/animations/quaternius_ual2_slide.gd")
const IdleFlourish = preload("res://src/player/AvatarIdleFlourish.gd")
const Grip = preload("res://src/player/StandardAvatarGrip.gd")
const LongCarriage = preload("res://src/player/LongPropCarry.gd")
const Carriage = preload("res://assets/animations/godot_tps_carriage.gd")
const UAL = preload("res://assets/animations/quaternius_ual_locomotion.gd")
const Ground = preload("res://assets/animations/quaternius_ground_actions.gd")
const Greeting = preload("res://assets/animations/cmu_greeting.gd")
const DURATIONS := {
	"Attack_Melee": 0.49, "Attack_Punch": 0.49, "Attack_SideKick": 0.49,
	"Attack_Katana_Diagonal": 0.49, "Attack_Katana_Reverse": 0.49, "Attack_Katana_Overhead": 0.49,
	"Attack_Katana_Toss": 0.49, "Attack_Katana_Retrieve": 0.46,
	"Attack_Ranged": 0.25, "Attack_Shotgun": ShotgunAccent.POSE_SEC, "Interact": 0.4,
	"Dodge": 0.45, "Hurt": 0.34, "Death": 0.68,
	"Catch_Breath": 2.62, "Dash_Slide": DashRhythm.DURATION,
	"Turn_L": 0.28, "Turn_R": 0.28,
}

var _avatar: Node3D
var _avatar_base_yaw := 0.0
var _avatar_base_pitch := 0.0
var _avatar_base_position := Vector3.ZERO
var _swim_lean := 0.0
var _swim_mix := 0.0
var _swim_up := 0.0
var _swim_pose_weight := 0.0
var _swim_tread := 0.0
var _swim_stroke := 0.0
var _swim_tracks := PackedVector3Array()
var _spring_bones: Dictionary = {}
const RunTake = preload("res://assets/animations/cmu_run.gd")
var flight: Node3D
var _stairs := 0.0
var _grade := 0.0
var _settle := 0.0
var _settle_speed := 0.0
var _hem := Vector2.ZERO
var _hem_speed := Vector2.ZERO
var _follow := Vector2.ZERO
var _follow_velocity := Vector2.ZERO
var _dash_phase := -1.0
var _dash_clearance := 1.0
var _dash_resume := 0
var _furniture_pose: Dictionary = {}
var _furniture_curve := PackedFloat32Array()
var _furniture_weight := 0.0
var _furniture_seated := false
var _seated_skirt := preload("res://src/player/SeatedSkirt.gd").new()
var _lap_contact := preload("res://src/player/SeatedLapContact.gd").new()
var _slide := PackedFloat32Array()
var _slide_entry_hips := Vector3.ZERO
var _slide_entry_feet := [Vector3.ZERO, Vector3.ZERO]
var _slide_entry_toes := [0.0, 0.0]
var _slide_entry_arms := [Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN]
var _last_swivel := 0.0
var _shotgun_world_direction := Vector3.FORWARD
var _shotgun_entry_feet := [Vector3.ZERO, Vector3.ZERO]
var _skeleton: Skeleton3D
var _meshes: Array[MeshInstance3D] = []
var _view_arms: Array[MeshInstance3D] = []
var _aim_dir := Vector3.BACK
var _aim_point := Vector3.INF
var _face := Face.new()
var _reach := preload("res://src/player/AvatarReach.gd").new()
var _idle_flourish := IdleFlourish.new()
var _idle_flourish_block := 0.0
var _greeting_goal := 0.0
var _greeting_phase := 0.0
var _greeting_blend := 0.0
var _greeting_yaw := 0.0
var _idle_curve := PackedFloat32Array()
var _idle_weight := 0.0
var _idle_time := 0.0
var _eye_rests: Dictionary = {}
var _indices: Dictionary = {}
var _rests: Dictionary = {}
var _foot_rest: Dictionary = {}
var _sole_contact: Dictionary = {}
var _contact_weight: Dictionary = {}
var _locomotion := PackedFloat32Array()
var _state := "Idle"
var _speed := 1.0
var _elapsed := 0.0
var _gait := 0.0
var travel_phase := -1.0
var _walk_mix := 0.0
var _crouch_mix := 0.0
var _stance_crouch := false
var _age := 0.0
var _blend := 1.0
var _fp := false
var _item := ""
var _flashlight := false
var _tool_distal := {"L": Vector3.UP, "R": Vector3.BACK}
var _move_weight := 0.0
# Visual offsets live on the retargeted actor only, never the player or camera.
var _travel_heading := 0.0
var _travel_speed := 0.0
var _turn_lead := 0.0
var _turn_bank := 0.0
var _travel_pitch := 0.0
var _stride_scale := 1.0
var _weight_load := 0.0
var _grounded_pose := false
var _pistol_support := 0.0
var _support_mounted := false
var _weapon_kick := 0.0
var _weapon_kick_time := 0.0
var _long_cycle := LongCarriage.new()
var _long_mount: Node3D
var _long_rear := Grip.RIFLE_REAR_PAD
var _long_support := Vector3(-0.004, 0.017, 0.172)
var _carry_view_weight := 0.0
var _carry_angles := Vector3.ZERO
var _carry_poles := [Vector3.ZERO, Vector3.ZERO]

func configure(avatar: Node3D, skeleton: Skeleton3D) -> void:
	_avatar = avatar
	_avatar_base_yaw = avatar.rotation.y
	_avatar_base_pitch = avatar.rotation.x
	_avatar_base_position = avatar.position
	_swim_tracks.resize(8)
	_skeleton = skeleton
	_seated_skirt.bind(skeleton)
	_lap_contact.bind(skeleton)
	for i in skeleton.get_bone_count():
		var n := String(skeleton.get_bone_name(i))
		if n in ["J_Adj_L_FaceEye", "J_Adj_R_FaceEye"]:
			_eye_rests[i] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		if n.begins_with("J_Sec_Hair") or (n.contains("Skirt") and not n.contains("end")):
			var gain := (0.42 if n.begins_with("J_Sec_Hair1") else 0.72) if n.begins_with("J_Sec_Hair") else 0.25
			_spring_bones[i] = [skeleton.get_bone_rest(i).basis.get_rotation_quaternion(), gain, n.contains("Skirt"), -1.0 if n.contains("_L_") else 1.0, n.contains("Front")]
		if n.begins_with(RIG_PREFIX):
			_indices[n.trim_prefix(RIG_PREFIX)] = i
			_rests[i] = skeleton.get_bone_rest(i)
			if n.ends_with("_Foot"):
				_foot_rest[i] = skeleton.get_bone_global_rest(i)
	_locomotion.resize(26)
	_slide.resize(27)
	_idle_curve.resize(6)
	_collect(_avatar)
	set_first_person(false)
	_apply(0.0, true)

func set_animation(state: String, speed: float) -> void:
	if _state != state:
		_reach.clear()
		if state == "Dash_Slide":
			_capture_slide_entry()
		_state = state
		_elapsed = 0.0
		_dash_phase = -1.0
		_dash_resume = 0
	_speed = speed


func begin_reach(target: Interactable) -> void:
	# Repeated E during the same press should not recapture a half-raised hand.
	if _elapsed < DURATIONS["Interact"] and _reach.same_target(target):
		return
	_reach.begin(target, _skeleton)
	if _reach.mode != _reach.Mode.NONE:
		_elapsed = 0.0


func set_furniture_pose(pose: Dictionary) -> void:
	_furniture_pose = pose
	if pose.is_empty():
		if _state.begins_with("Seat_") or _state.begins_with("Vault_"):
			set_animation("Idle", 1.0)
	else:
		set_animation(str(pose.action), 1.0)


func set_dash_phase(phase: float, clearance: float = 1.0, resume: int = 0) -> void:
	_dash_phase = clampf(phase, 0.0, 1.0)
	_dash_clearance = clampf(clearance, 0.0, 1.0)
	_dash_resume = resume


func clear_dash_phase() -> void:
	_dash_phase = -1.0


func note_idle_input() -> void:
	_idle_flourish_block = 0.18


func set_greeting(phase: float, goal: float, focus_world: Vector3) -> void:
	_greeting_goal = goal
	if goal <= 0.0:
		return # Keep last achieved pose briefly while the blend releases.
	_greeting_phase = phase
	var frame := _avatar.get_parent() as Node3D
	if frame != null and focus_world.is_finite():
		var ray := frame.to_local(focus_world)
		_greeting_yaw = clampf(atan2(-ray.x, -ray.z), -1.50, 1.50)

func set_equipment(item: String, flashlight: bool) -> void:
	_item = item
	_flashlight = flashlight

func bind_long_prop_visual(socket: Node3D) -> void:
	_long_mount = socket

func set_long_prop_target(owned: String, in_hands: bool, stow_now: bool, points: Dictionary) -> void:
	if _long_cycle.id != owned:
		_long_rear = points.get("rear", Grip.RIFLE_REAR_PAD)
		_long_support = points.get("left", Grip.rifle_support_palm().origin) as Vector3
		# For the shorter second prop the palm fits on the near lip rather
		# than at the modeler's generic center.
		if owned == "shotgun":
			_long_support.z -= 0.036
	var changed := _long_cycle.id != owned or (_long_cycle.phase > 0.0 and stow_now)
	_long_cycle.select(owned, in_hands, stow_now)
	if changed and _long_mount != null and owned != "":
		var chest := _skeleton.get_bone_global_pose(int(_indices["C_UpperChest"]))
		_long_mount.transform = _long_cycle.transform_in(chest, Transform3D.IDENTITY)

func long_prop_visual_ready() -> bool:
	return _long_cycle.ready()

func long_prop_occupies_hands() -> bool:
	return _long_cycle.busy()

func trigger_weapon_kick(heavy: bool) -> void:
	_weapon_kick_time = 0.34 if heavy else 0.21
	_weapon_kick = 1.0 if heavy else 0.47


func start_shotgun(world_direction: Vector3) -> void:
	if _skeleton == null or world_direction.length_squared() < 0.10:
		return
	_shotgun_world_direction = world_direction.normalized()
	for i in 2:
		var foot := int(_indices.get("L_Foot" if i == 0 else "R_Foot", -1))
		if foot >= 0:
			var rest: Transform3D = _foot_rest[foot]
			_shotgun_entry_feet[i] = _skeleton.get_bone_global_pose(foot).origin - rest.origin
	set_animation("Attack_Shotgun", 1.0)
	_elapsed = 0.0
	# Point the shared pose socket immediately, so the cosmetic flash is
	# emitted from the actual front before the first rebound frame.
	_apply(0.0, false)


func recovery_audio_phase() -> float:
	if _state != "Catch_Breath":
		return -1.0
	return clampf(_elapsed / float(DURATIONS["Catch_Breath"]), 0.0, 1.0)


func set_crouching(enabled: bool) -> void:
	_stance_crouch = enabled


var _body_torch := false


func set_body_torch(enabled: bool) -> void:
	_body_torch = enabled


func set_world_aim(world_dir: Vector3, view_origin: Vector3 = Vector3.INF) -> void:
	if _skeleton and world_dir.length_squared() > 0.1:
		_aim_dir = (_skeleton.global_basis.inverse() * world_dir).normalized()
		_aim_point = view_origin + world_dir.normalized() * 18.0 if view_origin.is_finite() else Vector3.INF


func set_first_person(enabled: bool) -> void:
	_fp = enabled
	for mesh in _meshes:
		mesh.visible = not enabled
	for arms in _view_arms:
		arms.visible = enabled


func _collect(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		if mesh.mesh != null:
			if "firstpersonhands" in String(mesh.name).to_lower():
				_view_arms.append(mesh)
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				_meshes.append(mesh)
				_face.bind(mesh)
	for c in node.get_children():
		_collect(c)

func _process(delta: float) -> void:
	# Game over pauses the physics world but the fall pose should finish.
	if get_tree().paused and _state != "Death":
		return
	_apply(delta, false)

func _travel_dynamics(delta: float, immediate: bool) -> void:
	var body := get_parent() as CharacterBody3D
	var visual := _avatar.get_parent() as Node3D
	if body == null or visual == null:
		return
	var v := body.get_real_velocity()
	var speed := Vector2(v.x,v.z).length()
	var yaw := visual.rotation.y
	var heading_change := angle_difference(_travel_heading, yaw)
	var speed_change := speed - _travel_speed
	_travel_heading = yaw
	_travel_speed = speed
	# Derive intent from the visible body's yaw, not from orbiting the camera.
	# A cut, teleport or transition must not create a phantom braking gesture.
	_grounded_pose = not _fp and body.is_on_floor() and _state in ["Walk", "Run", "Idle"]
	if not _grounded_pose or immediate or delta <= 0.0 or delta > .12 or absf(heading_change) > 1.25:
		_turn_lead = 0.0
		_turn_bank = 0.0
		_travel_pitch = 0.0
		_weight_load = 0.0
		_stride_scale = 1.0
		return
	var running := smoothstep(2.8,6.1,speed)
	var turning := clampf(heading_change / (7.0 * delta), -1.0, 1.0) * smoothstep(.25,2.2,speed)
	_turn_lead = lerpf(_turn_lead, turning, 1.0 - exp(-delta*24.0))
	_turn_bank = lerpf(_turn_bank, turning * lerpf(.112,.163,running), 1.0 - exp(-delta*10.0))
	var acceleration := clampf(speed_change / (23.0 * delta), -1.0, 1.0)
	_travel_pitch = lerpf(_travel_pitch, acceleration * .122, 1.0 - exp(-delta*12.0))
	_weight_load = lerpf(_weight_load, maxf(-acceleration,0.0), 1.0 - exp(-delta*14.0))
	# Release into a shorter last step instead of a full stride at walking
	# animation's minimum playback speed while the capsule is already still.
	_stride_scale = lerpf(.19,1.0,smoothstep(.0,3.4,speed))


func _ground_walking_shoes() -> void:
	var gathering := _reach.lower_body > .001 and not _fp and not _stance_crouch
	if gathering:
		var body := get_parent() as CharacterBody3D
		gathering = body != null and body.is_on_floor()
	if _stairs > .1 or (not _grounded_pose and not gathering) or _walk_mix > .45:
		return
	# Heel and toe tangent points measured on the original standard-avatar
	# leather shoes, expressed relative to the ankle in bind axes. Resolve
	# after blending: FK interpolation otherwise drives the toes into the floor.
	var low := INF
	for side in ["L_Foot", "R_Foot"]:
		var i := int(_indices.get(side, -1))
		if i < 0:
			return
		var ankle := _skeleton.get_bone_global_pose(i)
		var bind: Transform3D = _foot_rest[i]
		var frame := ankle.basis * bind.basis.inverse()
		var toe := frame * Vector3(0, -.0931, .1505)
		var heel := frame * Vector3(0, -.0910, -.0451)
		low = minf(low, ankle.origin.y + minf(toe.y,heel.y))
	var w := (1.0 - smoothstep(.1,.45,_walk_mix))
	_avatar.position.y += clampf(.001 - low, -.045, .048) * w


func _apply(delta: float, immediate: bool) -> void:
	if _skeleton == null:
		return
	_age += delta
	_long_cycle.tick(delta)
	_travel_dynamics(delta, immediate)
	var on_steps := is_instance_valid(flight) and not _fp and _state in ["Idle","Walk","Run","Crouch_Walk","Crouch_Idle"]
	_stairs = lerpf(_stairs, float(on_steps), 1.0-exp(-delta*22.0))
	var slope := 0.0
	if on_steps:
		var span: Vector4 = flight.get_meta("flight")
		slope = signf(span.z) * flight.global_basis.z.dot(_skeleton.global_basis.z)
	_grade = lerpf(_grade, slope, 1.0-exp(-delta*14.0))
	var dt := minf(delta, .033)
	_settle_speed += (110.0 * (_weight_load - _settle) - 14.0 * _settle_speed) * dt
	_settle += _settle_speed * dt
	var long_hands := Grip.is_long_prop(_item) or _long_cycle.busy()
	_elapsed += delta * _speed
	var moving := _state in ["Walk", "Run", "Crouch_Walk"]
	var sprint := _state == "Run"
	var swimming := _state == "Swim"
	_sample_swim(delta, swimming)
	var crouching := _stance_crouch or _state in ["Crouch_Walk", "Crouch_Idle"]
	_blend = 1.0 if immediate else 1.0 - exp(-delta * (26.0 if DURATIONS.has(_state) else 15.0))
	var recover_gait := DashRhythm.ease_window(0.70, 0.98, _dash_phase) if _state == "Dash_Slide" and _dash_resume > 0 else 0.0
	_move_weight = lerpf(_move_weight, 1.0 if moving else recover_gait, _blend)
	_walk_mix = lerpf(_walk_mix, 1.0 if sprint else (recover_gait if _dash_resume == 2 else 0.0), _blend)
	_crouch_mix = lerpf(_crouch_mix, 1.0 if crouching else 0.0, _blend)
	# All samples start at the same leading-foot landmark. Keep phase through
	# walk/running changes, but their original clip periods and poses differ.
	var cadence := lerpf(1.32 / float(UAL.CLIPS["Walk"]["duration"]), 1.20 / float(UAL.CLIPS["Run"]["duration"]), _walk_mix)
	cadence = lerpf(cadence, 1.50 / float(UAL.CLIPS["Crouch_Walk"]["duration"]), _crouch_mix)
	if moving and travel_phase >= 0.0:
		_gait = travel_phase
	else:
		_gait = fposmod(_gait + delta * TAU * cadence * _speed * _move_weight, TAU)
	_sample_locomotion(_gait / TAU)
	var wave := sin(_gait) * _move_weight
	var crouch := _crouch_mix
	var resting := _state in ["Idle", "Crouch_Idle", "Catch_Breath"]
	var greeting_live := _greeting_goal > 0.0 and _state == "Idle" and not long_hands
	_greeting_blend = lerpf(_greeting_blend, float(greeting_live), 1.0 - exp(-delta * (16.0 if greeting_live else 27.0)))
	if _state != "Idle":
		_greeting_blend = 0.0
	var wave_in := smoothstep(0.015, 0.20, _greeting_phase)
	var wave_out := 1.0 - smoothstep(0.78, 1.0, _greeting_phase)
	var hello := wave_in * wave_out * _greeting_blend
	var hello_smile := smoothstep(0.17, 0.33, _greeting_phase) * (1.0 - smoothstep(0.60, 0.9, _greeting_phase)) * _greeting_blend
	_idle_weight = lerpf(_idle_weight, float(resting and not _fp), 1.0 - exp(-delta * 6.0))
	_idle_time = _idle_time + delta if resting else 0.0
	var idle_kind := "Rest" if _state == "Catch_Breath" else ("Crouch" if crouching else ("Pistol" if (_item == "pistol" or long_hands) else ("Torch" if _flashlight else "Rest")))
	_sample_idle(idle_kind, delta)
	# Quiet heading check after standing still; never changes the view or aim.
	var scan_t := fposmod(_idle_time, 10.8)
	var scan := smoothstep(4.1, 4.55, scan_t) * (1.0 - smoothstep(4.96, 5.72, scan_t))
	var scan_sign := 1.0 if int(_idle_time / 10.8) % 2 == 0 else -1.0
	scan *= scan_sign * _idle_weight * (0.54 if _item == "pistol" or _flashlight else 1.0)
	var breath := sin(_age * TAU * 0.37)
	var p := clampf(_elapsed / float(DURATIONS.get(_state, 1.0)), 0.0, 1.0)
	var sliding := _state == "Dash_Slide"
	var shotgun_cast := _state == "Attack_Shotgun" and _item == "shotgun"
	if _dash_phase >= 0.0 and sliding:
		p = _dash_phase
	var slide_weight := 0.0
	var match_entry := 0.0
	if sliding:
		_sample_slide(p)
		match_entry = 1.0 - DashRhythm.ease_window(0.0, 0.23, p)
		slide_weight = DashRhythm.ease_window(0.0, 0.20, p) * (1.0 - DashRhythm.ease_window(0.79, 1.0, p))
	var gesture := sin(p * PI)
	var recovering := _state == "Catch_Breath"
	var breath_weight := smoothstep(0.0, 0.115, p) * (1.0 - smoothstep(0.76, 1.0, p)) if recovering else 0.0
	var breath_pulse := sin(p * TAU * 3.15 - 0.8) * (1.0 - 0.54 * p)
	var swivel := 0.0
	var hips_offset := (_locomotion[1] - 0.026 * (1.0 - crouch)) * _move_weight + breath * 0.0015 + clampf(_idle_curve[1], -0.012, 0.012) * _idle_weight
	var body_pitch := clampf(_locomotion[2], -0.2, 0.56) * _move_weight * 0.78 + 0.21 * crouch * (1.0 - _move_weight)
	var body_yaw := _locomotion[3] * _move_weight * 0.88
	var body_roll := _locomotion[4] * _move_weight * 0.86
	body_pitch += clampf(_idle_curve[2], -0.08, 0.08) * _idle_weight
	body_roll += clampf(_idle_curve[4], -0.07, 0.07) * _idle_weight
	var shoulder_yaw := _locomotion[5] * _move_weight + clampf(_idle_curve[3], -0.08, 0.08) * _idle_weight
	# Move the eyes first, then the shoulder line, returning to neutral at
	# different rates. The lower-body solver keeps its shared foot contacts.
	var glance := _turn_lead * .092
	var landing_load := _weight_load
	var bank := _turn_bank
	if long_hands or _item == "pistol":
		bank *= .40
		landing_load *= .35
	body_pitch += _travel_pitch * (.35 if long_hands else 1.0)
	hips_offset -= landing_load * .026
	if _grounded_pose:
		body_pitch += _settle * .092
		hips_offset -= .034 * _settle
		shoulder_yaw += .15 * _turn_lead * (1.0 - _walk_mix * .3)
		body_roll += .04 * _turn_bank
	body_pitch += .14 * _grade * _move_weight
	hips_offset -= _stairs * (.085 + .024 * cos(_gait*2.0))
	# Short weight transfers and a glance down between longer one-shot idles.
	var quiet := fposmod(_idle_time, 15.0)
	var ease := _idle_weight * (1.0 - hello) * (1.0 - _idle_flourish.amount)
	var shift := 0.0
	if not _fp and _state == "Idle" and not long_hands:
		shift = ease * (sin(quiet*1.14) * smoothstep(.8,2.1,quiet) * (1.0-smoothstep(6.2,7.7,quiet)))
		var glance_down := smoothstep(2.0,2.55,quiet)*(1.0-smoothstep(3.0,3.7,quiet))
		body_roll += .039 * shift
		body_pitch += .055 * glance_down * ease
		shoulder_yaw -= .075 * shift
	var left_arm := Vector3(0.20, -1.0, wave * 0.41)
	var right_arm := Vector3(-0.20, -1.0, -wave * 0.41)
	var left_fore := Vector3(0.07, -0.65, 0.38 + wave * 0.25)
	var right_fore := Vector3(-0.07, -0.65, 0.38 - wave * 0.25)
	var light_z := Vector3(0.10, -0.33, 0.94)
	var gun_sight := _aim_dir
	if _item == "pistol" and _aim_point.is_finite():
		var index := int(_indices.get("R_Hand", -1))
		if index >= 0:
			var grip := _skeleton.get_bone_global_pose(index) * Grip.mount(_item)
			var muzzle := grip * Vector3(0.0, 0.066, 0.179)
			gun_sight = (_skeleton.to_local(_aim_point) - muzzle).normalized()
	var gun_z := Vector3(-0.10, -0.24, 0.96)
	# In carry poses the curved claw, not the plain tail, leads above
	# the hand and away from the thigh. Attacks override the angle below.
	var crowbar_z := Vector3(-0.34, 0.86, 0.39)
	_update_furniture_curve()
	var furnishing := not _furniture_pose.is_empty()
	var two_handed := (sprint and _item == "pistol") or long_hands
	_pistol_support = lerpf(_pistol_support, float(two_handed), 1.0 - exp(-delta * 15.0)) if not immediate else float(two_handed)
	var left_punch := _state == "Attack_Punch"
	var side_kick := _state == "Attack_SideKick"
	var punch_clench := smoothstep(0.0, 0.19, p) * (1.0 - smoothstep(0.65, 0.98, p)) if left_punch else 0.0
	var dock_torch := two_handed or swimming or (recovering and breath_weight > 0.07 and not _fp) or hello > 0.055 or (left_punch and _flashlight) or furnishing
	if _support_mounted != dock_torch:
		_support_mounted = dock_torch
		sprint_support_changed.emit(_support_mounted)
	var targeted := _state == "Interact" and _reach.mode != _reach.Mode.NONE
	var left_reach := _state == "Interact" and not _flashlight and not targeted
	if _item == "crowbar":
		right_arm = Vector3(-0.32, -0.96, 0.25 - wave * 0.12)
		right_fore = Vector3(0.09, -0.47, 0.82)
		crowbar_z.z += wave * 0.09
	elif _item == "pistol":
		right_arm = Vector3(-0.23, -0.88, 0.40)
		right_fore = Vector3(0.11, -0.24, 0.98)
	if _flashlight:
		# The light is rigidly attached to the hand. Orbit only changes
		# weapon aim; the third-person wrist solves from the body frame.
		light_z = Vector3(0.0, -0.085, 1.0).normalized() if _body_torch else _aim_dir
		left_arm = Vector3(0.38, -0.78, 0.38)
		left_fore = _torch_forearm(light_z, false)
	# Leave wrist/prop constraints authoritative. Free hands get the much
	# greater arm pump from the source sprint instead of a speeded-up walk.
	if not _fp:
		var left_influence := _move_weight * (0.12 if _flashlight else 0.89)
		var right_influence := _move_weight * (0.19 if _item in ["crowbar", "pistol"] else 0.89)
		left_arm = left_arm.lerp(_track_vec(14), left_influence)
		left_fore = left_fore.lerp(_track_vec(17), left_influence)
		right_arm = right_arm.lerp(_track_vec(20), right_influence)
		right_fore = right_fore.lerp(_track_vec(23), right_influence)
		var pump := _walk_mix * _move_weight * .48
		if not _flashlight:
			left_arm = left_arm.lerp(_run_arm(0),pump)
			left_fore = left_fore.lerp(_run_arm(3),pump)
		if _item.is_empty():
			right_arm = right_arm.lerp(_run_arm(6),pump)
			right_fore = right_fore.lerp(_run_arm(9),pump)
		if _state in ["Walk","Run","Idle"]:
			var sway := .065 * sin(_gait-.5) * _move_weight + .025 * breath + .05 * shift
			if _item in ["crowbar","katana","pistol"]:
				right_arm.z += sway - .06 * _settle
				right_fore.y += sway * .62
			if _flashlight:
				left_arm.z -= sway * .65
	if _fp:
		var aim := _aim_dir
		# Shoulder-width, forward/reaching silhouette. Use aim pitch but keep
		# elbows lower than the lens so hands remain at the sides of the view.
		left_arm = (aim * 0.73 + Vector3(0.32, -0.16, 0.0)).normalized()
		right_arm = (aim * 0.75 + Vector3(-0.28, -0.25, 0.0)).normalized()
		left_fore = (aim * 0.94 + Vector3(-0.17, 0.27, 0.0)).normalized()
		right_fore = (aim * 0.95 + Vector3(0.18, 0.18, 0.0)).normalized()
		# Sightline converges from the offset muzzle onto the camera ray.
		gun_z = gun_sight
		light_z = Vector3(0.0, -0.085, 1.0).normalized() if _body_torch else aim
		crowbar_z = (aim * 0.43 + Vector3(-0.30, 0.76, 0.04)).normalized()
		if _flashlight:
			# Low elbow and a lifted wrist, with room for the real straight
			# lens axis and no lateral wrenching of the skinned wrist.
			left_arm = (aim * 0.91 + Vector3(0.24, -0.57, 0.05)).normalized()
			left_fore = _torch_forearm(light_z, true)
		elif not left_reach:
			left_arm = Vector3(0.29, -0.88, 0.33)
			left_fore = Vector3(-0.10, -0.74, 0.58)
		if _item not in ["crowbar", "pistol"] and not long_hands:
			right_arm = Vector3(-0.29, -0.89, 0.33)
			right_fore = Vector3(0.10, -0.74, 0.58)
	if _item == "pistol" and _pistol_support > 0.01:
		# Keep the prop tucked toward the vest so the off hand can meet it
		# without straightening either elbow or sacrificing the running gait.
		right_arm = right_arm.lerp(Vector3(-0.24, -0.88, 0.47), _pistol_support)
		right_fore = right_fore.lerp(Vector3(0.52, 0.26, 0.82), _pistol_support)
		gun_z = gun_z.lerp(Vector3(0.14, -0.31, 0.94), _pistol_support).normalized()


	# Decorative one-shot only. Either the real gameplay state or raw held
	# movement/interaction cancels it; even a blocked doorway counts as input.
	var right_free := _item not in ["pistol", "crowbar"] and not long_hands
	_idle_flourish_block = maxf(0.0, _idle_flourish_block - delta)
	var idle_input := Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right")
	idle_input = idle_input or Input.is_action_pressed("move_forward") or Input.is_action_pressed("move_back")
	idle_input = idle_input or Input.is_action_pressed("interact") or _idle_flourish_block > 0.0
	var flourish_allowed := _state == "Idle" and not crouching and not _fp and not idle_input and not long_hands and not greeting_live
	_idle_flourish.advance(delta, flourish_allowed, not _flashlight, right_free, not _flashlight and _item != "pistol")
	var flourish := 0.0 if _fp else _idle_flourish.amount
	var head_flourish := _idle_flourish.head() * flourish
	if flourish > 0.0:
		var stretch := _idle_flourish.name == "Yawn"
		if not _flashlight and (stretch or _idle_flourish.mirror):
			left_arm = left_arm.lerp(_idle_flourish.arm(0), flourish)
			left_fore = left_fore.lerp(_idle_flourish.arm(3), flourish)
		if (stretch and _item != "pistol") or (not stretch and not _idle_flourish.mirror and right_free):
			var arm_weight := flourish if right_free else flourish * 0.67
			right_arm = right_arm.lerp(_idle_flourish.arm(6), arm_weight)
			right_fore = right_fore.lerp(_idle_flourish.arm(9), arm_weight)
		scan *= 1.0 - flourish

	match _state:
		"Swim":
			# Use treading for vertical input and blend towards the sampled
			# breaststroke only with physical horizontal travel.
			var hold_both := long_hands
			if not hold_both and not _fp:
				left_arm = left_arm.lerp(_swim_tracks[0], _swim_pose_weight)
				left_fore = left_fore.lerp(_swim_tracks[1], _swim_pose_weight)
				var right_free_weight := _swim_pose_weight * (1.0 if _item.is_empty() else 0.23)
				right_arm = right_arm.lerp(_swim_tracks[4], right_free_weight)
				right_fore = right_fore.lerp(_swim_tracks[5], right_free_weight)
			elif _fp and not hold_both:
				left_arm = left_arm.lerp(_swim_tracks[0], _swim_pose_weight * 0.36)
				left_fore = left_fore.lerp(_swim_tracks[1], _swim_pose_weight * 0.36)
				if _item.is_empty():
					right_arm = right_arm.lerp(_swim_tracks[4], _swim_pose_weight * 0.36)
					right_fore = right_fore.lerp(_swim_tracks[5], _swim_pose_weight * 0.36)
			body_pitch = 0.02 * sin(_swim_stroke * TAU)
			body_roll = 0.045 * sin(_swim_tread * TAU) * (1.0 - _swim_mix)
		"Catch_Breath":
			# CC0 Idle_Loop supplies the low-amplitude pelvis/head baseline.
			# The hand-on-hip contact below holds through the authored exhale.
			var calm := _ground_curve("Glide", p * 0.18)
			hips_offset -= (0.017 + 0.007 * breath_pulse) * breath_weight
			body_pitch += (0.112 + 0.037 * breath_pulse + clampf(calm.y, 0.0, 0.26) * 0.035) * breath_weight
			body_roll += -0.075 * breath_weight
			shoulder_yaw += 0.036 * breath_weight
		"Dash_Slide":
			var on_heel := DashRhythm.crouch_amount(p)
			# Source has a contact-compressed pelvis and reclined chest. Reign
			# in the depth for this shorter VRoid leg, without reusing root travel.
			var lower := clampf(_slide[1] * 0.70, -0.515, 0.02)
			hips_offset = lerpf(hips_offset, lower, slide_weight)
			hips_offset = lerpf(hips_offset, _slide_entry_hips.y, match_entry)
			body_pitch = lerpf(body_pitch, clampf(_slide[3] * 0.72, -0.69, 0.35), slide_weight)
			body_yaw = lerpf(body_yaw, _slide[4] * 0.49, slide_weight)
			body_roll = lerpf(body_roll, _slide[5] * 0.62 - 0.06 * on_heel, slide_weight)
			shoulder_yaw = lerpf(shoulder_yaw, _slide[6] * 0.51, slide_weight)
			swivel = _slide[4] * 0.44 * slide_weight
			if not _fp and not _flashlight:
				left_arm = left_arm.lerp(Vector3(_slide[15], _slide[16], _slide[17]), slide_weight).lerp(_slide_entry_arms[0], match_entry)
				left_fore = left_fore.lerp(Vector3(_slide[18], _slide[19], _slide[20]), slide_weight).lerp(_slide_entry_arms[1], match_entry)
			if _item.is_empty() and not _fp:
				right_arm = right_arm.lerp(Vector3(_slide[21], _slide[22], _slide[23]), slide_weight).lerp(_slide_entry_arms[2], match_entry)
				right_fore = right_fore.lerp(Vector3(_slide[24], _slide[25], _slide[26]), slide_weight).lerp(_slide_entry_arms[3], match_entry)
			# Keep the carried crowbar outside the planted knee's path.
			if _item == "crowbar":
				right_arm = right_arm.lerp(Vector3(-0.36, -0.63, 0.42), on_heel * slide_weight)
				right_fore = right_fore.lerp(Vector3(0.20, 0.16, 0.93), on_heel * slide_weight)
				crowbar_z = crowbar_z.lerp(Vector3(-0.28, 0.57, 0.76), on_heel * slide_weight).normalized()
		"Attack_Melee":
			# Wind up, cross through the target on the actual 0.15 s hit,
			# then settle low instead of snapping straight to the carry pose.
			var chamber := smoothstep(0.0, 0.26, p) * (1.0 - smoothstep(0.26, 0.48, p))
			var impact := smoothstep(0.26, 0.43, p) * (1.0 - smoothstep(0.64, 1.0, p))
			body_yaw += -0.49 * chamber + 0.51 * impact
			body_pitch += 0.19 * impact
			right_arm = right_arm.lerp(Vector3(-0.80, 0.21, 0.40), chamber).lerp(Vector3(0.03, -0.10, 1.0), impact)
			right_fore = right_fore.lerp(Vector3(0.12, 0.78, 0.41), chamber).lerp(Vector3(0.25, 0.02, 1.0), impact)
			crowbar_z = crowbar_z.lerp(Vector3(-0.25, 0.86, 0.34), chamber).lerp(Vector3(0.91, -0.13, 0.52), impact).normalized()
		"Attack_Punch":
			var chamber := smoothstep(0.0, 0.18, p) * (1.0 - smoothstep(0.18, 0.32, p))
			var jab := smoothstep(0.16, 0.32, p) * (1.0 - smoothstep(0.34, 0.57, p))
			var load_right := smoothstep(0.34, 0.52, p) * (1.0 - smoothstep(0.54, 0.67, p))
			var lift_right := smoothstep(0.52, 0.67, p) * (1.0 - smoothstep(0.72, 1.0, p))
			hips_offset += -0.047 * chamber - 0.035 * jab - 0.072 * load_right + 0.029 * lift_right
			body_yaw += 0.32 * chamber - 0.51 * jab - 0.32 * load_right + 0.50 * lift_right
			body_pitch += 0.14 * jab + 0.13 * load_right - 0.15 * lift_right
			body_roll += 0.08 * chamber - 0.10 * jab + 0.13 * lift_right
			shoulder_yaw += -0.24 * jab + 0.28 * lift_right
			left_arm = left_arm.lerp(Vector3(0.46, -0.26, 0.43), chamber).lerp(Vector3(0.06, -0.05, 1.0), jab)
			left_fore = left_fore.lerp(Vector3(-0.45, 0.43, 0.87), chamber).lerp(Vector3(-0.05, 0.025, 1.0), jab)
			left_arm = left_arm.lerp(Vector3(0.34, -0.63, 0.66), lift_right * 0.70)
			left_fore = left_fore.lerp(Vector3(-0.30, 0.52, 0.82), lift_right * 0.82)
			right_arm = right_arm.lerp(Vector3(-0.45, -0.74, 0.12), load_right).lerp(Vector3(-0.25, 0.58, 0.78), lift_right)
			right_fore = right_fore.lerp(Vector3(0.14, -0.49, 0.78), load_right).lerp(Vector3(0.19, 0.91, 0.43), lift_right)
		"Attack_SideKick":
			var source := _side_kick_sample(p)
			var brace := smoothstep(0.02, 0.27, p) * (1.0 - smoothstep(0.71, 0.99, p))
			var reach := _kick_accent(p)
			swivel = (1.03 + 0.23 * reach) * brace
			hips_offset += -0.072 * brace + 0.044 * reach
			body_pitch += -0.19 * reach + float(source[4]) * 0.20 * brace
			body_roll += 0.27 * reach - float(source[5]) * 0.11 * brace
			body_yaw += -0.12 * brace
			shoulder_yaw += 0.10 * brace
			if not _flashlight:
				left_arm = left_arm.lerp(Vector3(0.82, -0.30, 0.31), brace)
				left_fore = left_fore.lerp(Vector3(-0.17, 0.33, 0.88), brace)
			right_arm = right_arm.lerp(Vector3(-0.36, -0.68, 0.51), reach)
			right_fore = right_fore.lerp(Vector3(0.26, 0.11, 0.96), reach)
			crowbar_z = crowbar_z.lerp(Vector3(-0.23, 0.74, 0.63), reach).normalized()
		"Attack_Katana_Diagonal", "Attack_Katana_Reverse", "Attack_Katana_Overhead", "Attack_Katana_Toss", "Attack_Katana_Retrieve":
			var gather := smoothstep(0.0, 0.23, p) * (1.0 - smoothstep(0.24, 0.45, p))
			var cut := smoothstep(0.25, 0.42, p) * (1.0 - smoothstep(0.62, 0.99, p))
			var from: Vector3
			var to: Vector3
			var wind: Vector3
			var end: Vector3
			var blade_in: Vector3
			var blade_out: Vector3
			var turn := 1.0
			match _state:
				"Attack_Katana_Reverse":
					from = Vector3(0.38, 0.22, 0.81)
					to = Vector3(-0.93, -0.14, 0.42)
					wind = Vector3(0.72, 0.24, 0.66)
					end = Vector3(-0.88, -0.04, 0.48)
					blade_in = Vector3(0.65, 0.49, 0.57)
					blade_out = Vector3(-0.86, -0.10, 0.52)
					turn = -1.0
				"Attack_Katana_Overhead":
					from = Vector3(-0.22, 0.95, 0.25)
					to = Vector3(-0.16, -0.45, 0.89)
					wind = Vector3(-0.05, 0.81, -0.59)
					end = Vector3(0.12, -0.57, 0.81)
					blade_in = Vector3(-0.27, 0.85, -0.27)
					blade_out = Vector3(-0.04, -0.52, 0.85)
					turn = 0.16
				"Attack_Katana_Toss":
					from = Vector3(-0.40, 0.65, 0.21)
					to = Vector3(-0.12, 0.06, 0.99)
					wind = Vector3(0.11, 0.95, -0.26)
					end = Vector3(0.02, 0.02, 0.98)
					blade_in = Vector3(-0.24, 0.66, 0.58)
					blade_out = Vector3(-0.05, 0.05, 0.99)
					turn = 0.65
				"Attack_Katana_Retrieve":
					from = Vector3(-0.22, -0.42, 0.86)
					to = Vector3(-0.19, -0.03, 0.98)
					wind = Vector3(0.11, -0.13, 0.98)
					end = Vector3(0.11, 0.14, 0.98)
					blade_in = Vector3(-0.12, -0.34, 0.93)
					blade_out = Vector3(-0.15, 0.50, 0.86)
					turn = 0.28
				_:
					from = Vector3(-0.75, 0.53, 0.37)
					to = Vector3(0.41, -0.45, 0.77)
					wind = Vector3(-0.42, 0.84, 0.34)
					end = Vector3(0.88, -0.31, 0.35)
					blade_in = Vector3(-0.47, 0.66, 0.58)
					blade_out = Vector3(0.75, -0.46, 0.47)
			right_arm = right_arm.lerp(from, gather).lerp(to, cut)
			right_fore = right_fore.lerp(wind, gather).lerp(end, cut)
			crowbar_z = crowbar_z.lerp(blade_in, gather).lerp(blade_out, cut).normalized()
			body_yaw += (-0.38 * gather + 0.44 * cut) * turn
			body_pitch += -0.073 * gather + 0.24 * cut
			shoulder_yaw += 0.22 * cut * turn
			hips_offset -= 0.048 * cut
		"Attack_Ranged":
			var rise := 1.0 - smoothstep(0.50, 1.0, p)
			var kick := sin(smoothstep(0.0, 0.16, p) * PI * 0.5) * (1.0 - smoothstep(0.16, 0.65, p)) * 0.33
			var sight := gun_sight
			body_pitch -= kick * 0.27
			right_arm = right_arm.lerp((sight + Vector3(-0.22, -0.08 + kick, 0.0)).normalized(), rise)
			right_fore = right_fore.lerp((sight + Vector3(0.08, 0.10 + kick, 0.0)).normalized(), rise)
			gun_z = gun_z.lerp((sight + Vector3.UP * kick).normalized(), rise)
		"Interact":
			if targeted:
				var available := not _flashlight and not long_hands and not furnishing and _pistol_support < .01
				_reach.sample(_skeleton, p, available)
				if not _fp and not crouching:
					hips_offset -= .086 * _reach.lower_body
					body_pitch += .26 * _reach.lower_body
			else:
				if not _flashlight:
					left_arm = left_arm.lerp(Vector3(0.07, -0.22, 0.97), gesture)
					left_fore = left_fore.lerp(Vector3(-0.18, 0.04, 1.0), gesture)
				body_pitch += gesture * 0.09
		"Dodge":
			crouch = maxf(crouch, gesture * 0.83)
			body_pitch += 0.55 * gesture
			body_roll += 0.20 * gesture
			left_arm = left_arm.lerp(Vector3(0.45, -0.35, 0.76), gesture)
			right_arm = right_arm.lerp(Vector3(-0.46, -0.39, 0.72), gesture)
		"Hurt":
			body_pitch -= 0.34 * gesture
			body_roll -= 0.14 * gesture
			left_arm.x += 0.28 * gesture
			right_arm.x -= 0.26 * gesture
		"Death":
			var fall := smoothstep(0.0, 1.0, p)
			body_roll += 1.3 * fall
			body_pitch -= 0.37 * fall
			hips_offset -= 0.47 * fall
			crouch = maxf(crouch, 0.9 * fall)
		"Turn_L", "Turn_R":
			body_yaw += (0.22 if _state == "Turn_L" else -0.22) * gesture

	# The game camera kick is independent of visible avatar inertia. A real
	# release pushes chest/shoulder pose, then settles smoothly in every view.
	_weapon_kick_time = maxf(0.0, _weapon_kick_time - delta)
	var recoil := _weapon_kick * smoothstep(0.0, 0.24, _weapon_kick_time)
	if recoil > 0.0:
		body_pitch -= recoil * 0.27
		body_roll -= recoil * 0.115
		hips_offset -= recoil * 0.032
		right_arm.y -= recoil * 0.46
		right_arm.z -= recoil * 0.62
		right_fore.y += recoil * 0.22
		gun_z = (gun_z + Vector3.UP * recoil * 0.32).normalized()

	if long_hands:
		_sample_prop_carriage(delta, immediate)
		# Ease into the shoulder turn (and out of it after stow) as the
		# hand travels; switching a slot must not snap the torso first.
		var carrying := smoothstep(0.02, 0.36, _long_cycle.phase) if _long_cycle.id != "" else 1.0
		body_pitch = lerpf(body_pitch, body_pitch * 0.66 + _carry_angles.x * 0.55 + 0.030, carrying)
		shoulder_yaw = lerpf(shoulder_yaw, shoulder_yaw * 0.34 + _carry_angles.y * 0.52 + 0.13, carrying)
		body_roll = lerpf(body_roll, body_roll * 0.58 + _carry_angles.z * 0.68, carrying)
	else:
		_carry_view_weight = 0.0

	var hips_z := -.049 * _reach.lower_body if not _fp and not crouching else 0.0
	if shotgun_cast:
		var bump := ShotgunAccent.strength(p)
		var brace := ShotgunAccent.plant_bend(p)
		var retreat := ShotgunAccent.back_step(p)
		# The torso, pelvis and head recoil as one weighted body; the rear
		# shoe picks up independently. It is not a camera-only punch.
		body_pitch += -0.39 * bump + 0.11 * brace
		body_roll -= 0.14 * bump - 0.055 * brace
		shoulder_yaw += 0.15 * bump
		hips_offset -= 0.055 * bump + 0.077 * brace
		hips_z = -0.126 * bump - 0.105 * retreat
		if _stance_crouch:
			hips_z *= 0.62

	if furnishing:
		var w := _furniture_weight
		var row := _furniture_curve
		var z_pitch := clampf(row[3], -0.36, 0.95)
		if _furniture_seated:
			var idx := int(_indices.get("C_Hips", -1))
			var rest_hips: Transform3D = _rests[idx] if idx >= 0 else Transform3D.IDENTITY
			var seat_height := float(_furniture_pose.seat_height)
			# The rig's hip joint sits above the posterior shorts/contact plane.
			# Do not import source-clip translation: it breaks measured contact.
			var hip_clearance := float(_furniture_pose.get("pelvis",.175))
			hips_offset = lerpf(hips_offset,seat_height+hip_clearance-rest_hips.origin.y,w)
			var engaged := _sip_strength()
			var seat_lean := float(_furniture_pose.get("lean",0.0))
			var recline_release := .045 if seat_lean<0.0 else -.038
			var seat_gesture := z_pitch*.12*(1.0-w)
			body_pitch = lerpf(body_pitch,seat_lean+seat_gesture+engaged*recline_release,w)
			body_roll = lerpf(body_roll,float(_furniture_pose.get("roll",0.0)),w)
			head_flourish.x -= engaged * 0.23
			left_arm = left_arm.lerp(_furniture_vec(15), w)
			left_fore = left_fore.lerp(_furniture_vec(18), w)
			right_arm = right_arm.lerp(_furniture_vec(21), w)
			right_fore = right_fore.lerp(_furniture_vec(24), w)
		else:
			var desk: bool = _furniture_pose.action == "Vault_Desk"
			var phase := float(_furniture_pose.phase)
			var loading := smoothstep(.02,.13,phase) * (1.0-smoothstep(.20,.40,phase))
			# Keep the bound motion compact enough to meet the furniture plane,
			# while the continuous capsule path carries the model across.
			hips_offset -= w * (0.28 if desk else 0.24) + loading * (0.25 if desk else 0.40)
			body_pitch += w * (0.48 + z_pitch * 0.45 if desk else 0.30 + z_pitch * 0.37) + loading * (.39 if desk else .52)
			body_roll += w * clampf(row[5], -0.36, 0.36)
			shoulder_yaw += w * clampf(row[6], -0.50, 0.50)
			left_arm = left_arm.lerp(_furniture_vec(15), w)
			left_fore = left_fore.lerp(_furniture_vec(18), w)
			right_arm = right_arm.lerp(_furniture_vec(21), w)
			right_fore = right_fore.lerp(_furniture_vec(24), w)
	var hello_head := _apply_greeting_pose(hello)
	if hello > 0.0:
		var fore : Vector3 = hello_head[1]
		var upper : Vector3 = hello_head[0]
		left_arm = left_arm.lerp(upper, hello)
		left_fore = left_fore.lerp(fore, hello)
		scan *= 1.0 - hello
	_avatar.rotation.y = _avatar_base_yaw + (0.0 if _fp else swivel + _greeting_yaw * hello)
	_avatar.rotation.x = _avatar_base_pitch + (0.0 if _fp else _swim_lean)
	# Tilt about the visible torso rather than the feet; without this offset
	# the head sinks through the waterline even while the gameplay is afloat.
	var visual_parent := _avatar.get_parent() as Node3D
	var lean := _swim_lean - (visual_parent.rotation.x if visual_parent != null else 0.0)
	var buoy_visual := 1.14 * (1.0 - cos(lean)) * _swim_pose_weight
	_avatar.position = _avatar_base_position + Vector3.UP * (0.0 if _fp else buoy_visual)
	var hips_x := clampf(_locomotion[0], -0.052, 0.052) * _move_weight + clampf(_idle_curve[0], -0.018, 0.018) * _idle_weight
	hips_x += .025 * shift
	if furnishing and _furniture_seated:
		hips_x *= 1.0-_furniture_weight
	if side_kick:
		hips_x += 0.064 * _kick_accent(p)
	if sliding:
		hips_x = lerpf(lerpf(hips_x, clampf(_slide[0] * 0.56, -0.045, 0.045), slide_weight), _slide_entry_hips.x, match_entry)
	_hips(hips_offset - crouch * 0.29, hips_x, hips_z)
	var seat_pelvis_roll := float(_furniture_pose.get("tilt",0.0))*_furniture_weight if furnishing and _furniture_seated else 0.0
	_angles("C_Hips", Vector3(body_pitch * 0.26+seat_pelvis_roll, body_yaw * 0.48, body_roll * 0.8))
	_angles("C_Spine", Vector3(body_pitch * 0.55-seat_pelvis_roll*.83, body_yaw * 0.35, body_roll * 0.18 - bank * .78) + _reach.torso)
	_angles("C_Chest", Vector3(body_pitch * 0.33 + 0.009 * breath + 0.033 * breath_pulse * breath_weight, -body_yaw * 0.28 + shoulder_yaw * 0.40 + glance * .68, -body_roll * 0.1 - bank * .38))
	_angles("C_UpperChest", Vector3(-0.012 * breath - 0.028 * breath_pulse * breath_weight, 0.0, 0.0))
	_angles("C_Head", Vector3(-body_pitch * 0.45 + clampf(_idle_curve[5], -0.08, 0.08) * _idle_weight, -body_yaw * 0.35 + scan * 0.19 + glance * 1.62, bank * .72 + 0.008 * breath + float(hello_head[2]) * hello) + head_flourish * (1.0 - hello) + _reach.head)
	if swimming and not _fp:
		_angles("C_Head", Vector3(-0.17 * _swim_mix - 0.14 * _swim_up, 0.0, 0.0))
	var step_angle := lerpf(0.45, 0.66, _walk_mix) * lerpf(1.0, 0.65, crouch)
	if swimming:
		_swim_legs()
	elif sliding:
		_ground_slide_legs(p, slide_weight, match_entry)
	elif furnishing:
		_furniture_legs()
	elif side_kick:
		_side_kick_legs(p, swivel if not _fp else 0.0)
	elif shotgun_cast:
		_shotgun_legs(p, crouch)
	elif _state in ["Death", "Dodge"]:
		_leg("L", wave * step_angle, crouch)
		_leg("R", -wave * step_angle, crouch)
	else:
		# The pelvis already eases the gather. Filtering its leg solution a
		# second time would let the ankles slide during a standing pickup.
		var active_blend := _blend
		if targeted and _reach.mode == _reach.Mode.TAKE and not crouching and not _fp:
			_blend = lerpf(_blend, 1.0, 1.0 - smoothstep(.05, .32, _move_weight))
		_plant_leg("L", 6)
		_plant_leg("R", 10)
		_blend = active_blend
		_ground_walking_shoes()
	_aim("L_UpperArm", "L_LowerArm", left_arm)
	_aim("R_UpperArm", "R_LowerArm", right_arm)
	_aim("L_LowerArm", "L_Hand", left_fore)
	_aim("R_LowerArm", "R_Hand", right_fore)

	if _item == "pistol":
		_handle_wrist("R", _item, gun_z, Vector3.UP)
		_grip_fingers("R", "pistol", p if _state == "Attack_Ranged" else 1.0)
	elif left_punch:
		_angles("R_Hand", Vector3(0.12 * p, 0.03, 0.08 * p))
		_grip_fingers("R", "fist", smoothstep(0.33, 0.58, p) * (1.0 - smoothstep(0.81, 1.0, p)))
	elif _item == "crowbar":
		_fit_tool_wrist("R", crowbar_z)
		_grip_fingers("R", "crowbar")
	else:
		_angles("R_Hand", Vector3.ZERO)
		_grip_fingers("R", "")
	if left_punch:
		_angles("L_Hand", Vector3(-0.19 * punch_clench, 0.0, -0.07 * punch_clench))
		_grip_fingers("L", "fist", punch_clench)
	elif _flashlight:
		_fit_tool_wrist("L", light_z)
		_grip_fingers("L", "flashlight")
	else:
		_angles("L_Hand", Vector3(0.0, 0.08 * gesture if left_reach else 0.0, 0.0))
		if targeted and _reach.mode == _reach.Mode.TAP and _reach.hand > .001:
			_grip_fingers("L", "tap", _reach.hand)
		elif targeted and _reach.gather > .001:
			_grip_fingers("L", "gather", _reach.gather)
		else:
			_grip_fingers("L", "" if not left_reach else "reach")
	if _long_cycle.id != "" or long_hands:
		_pose_prop_carriage(recoil, p if shotgun_cast else -1.0)
	if long_hands:
		var right_close := _long_cycle.right_grip() if _long_cycle.id != "" else 1.0
		var left_close := _long_cycle.left_grip() if _long_cycle.id != "" else 1.0
		if right_close > 0.0:
			if _state == "Attack_Ranged" and right_close >= 0.999:
				_grip_fingers("R", "pistol", p)
			else:
				_grip_fingers("R", "long_grasp", right_close)
		if left_close > 0.0:
			_grip_fingers("L", "long_support", left_close)
	elif _item == "pistol" and _pistol_support > 0.01:
		_solve_pistol_support(_pistol_support)
		_grip_fingers("L", "pistol_support")
	# The active torch clips onto the chest for this pose. A supported rifle
	# retains both hand contacts rather than playing an incompatible hip pose.
	if breath_weight > 0.0 and not _fp and not long_hands:
		_set_hand_on_hip(breath_weight)
		_grip_fingers("L", "")
	elif swimming and not _fp and not long_hands:
		_grip_fingers("L", "")
	if furnishing and not long_hands:
		_furniture_hands()
	elif targeted and _reach.hand > .001 and _indices.has("L_Index3"):
		# Target and elbow pole already interpolate from the captured starting
		# pose; avoid feeding the previous frame's IK back into the easing.
		_furniture_arm("L", _reach.goal(_skeleton, _indices), _reach.pole(), 1.0)
	var swivel_rate := angle_difference(_last_swivel, swivel) / maxf(delta, 0.0001)
	_last_swivel = swivel
	_secondary_follow(delta, body_pitch, body_roll, breath_weight * breath_pulse, swivel_rate + _turn_lead * 8.5)
	_seated_skirt.apply(_furniture_weight if furnishing and _furniture_seated else 0.0,
		float(_furniture_pose.get("lean", 0.0)))
	if furnishing and _furniture_seated and not long_hands:
		_seated_left_hand()
	if hello > 0.001:
		_greeting_wrist(hello)
	var stamina_fraction := GameState.stamina / maxf(float(GameState.max_stamina), 1.0)
	_face.update(delta, _state, stamina_fraction, breath_pulse if recovering else breath, Vector2(scan * 0.055 + glance * .80, -landing_load * .015) + _reach.eyes, _idle_flourish.mouth() * (1.0 - hello) if not _fp else 0.0, breath_weight, hello_smile)
	if hello > 0.001:
		_grip_fingers("L", "wave")
	var eye := _face.gaze_angles()
	for i in _eye_rests:
		var rest: Quaternion = _eye_rests[i]
		_skeleton.set_bone_pose_rotation(i, rest * Quaternion.from_euler(Vector3(eye.y, eye.x, 0.0)))


func _update_furniture_curve() -> void:
	_furniture_weight = 0.0
	if _furniture_pose.is_empty():
		return
	var phase := float(_furniture_pose.phase)
	var action := str(_furniture_pose.action)
	_furniture_seated = action.begins_with("Seat_")
	var clip: String = {"Vault_Chair":"Safety", "Vault_Desk":"Mantle", "Seat_Down":"Sit", "Seat_Up":"Stand", "Seat_Idle":"Seated", "Seat_Sip":"Sip"}[action]
	var source_phase := phase
	if action == "Vault_Desk":
		source_phase = lerpf(0.13, 0.91, phase)
	elif action == "Seat_Sip":
		source_phase = lerpf(0.06, 0.93, phase)
	_furniture_curve = Furniture.sampled(clip, source_phase)
	_furniture_weight = float(_furniture_pose.seat_blend) if _furniture_seated else smoothstep(0.0, .24, phase) * (1.0-smoothstep(.76,1.0,phase))


func _furniture_vec(base: int) -> Vector3:
	return Vector3(_furniture_curve[base], _furniture_curve[base+1], _furniture_curve[base+2])


func _furniture_legs() -> void:
	var w := _furniture_weight
	var row := _furniture_curve
	for side in ["L", "R"]:
		var at := 7 if side == "L" else 11
		if _furniture_seated:
			_signal_seat_ankle(side,w)
		else:
			var lift := clampf(row[at+1], -0.07, 0.63)
			var stride := clampf(row[at+2], -0.46, 0.52)
			var desk: bool = _furniture_pose.action == "Vault_Desk"
			_action_ankle(side, Vector3(clampf(row[at] * 0.65, -.22, .22), lift * (0.48 if desk else 0.57) - 0.14, stride * (0.48 if desk else .63)) * w, clampf(row[at+3], -.80, 1.07) * w)


func _signal_seat_ankle(side: String, w: float) -> void:
	var fi := int(_indices.get(side+"_Foot",-1))
	if fi<0:
		return
	var rest: Transform3D = _foot_rest[fi]
	var floor_support: Vector3 = _furniture_pose.left_foot if side=="L" else _furniture_pose.right_foot
	var ankle := _skeleton.to_local(floor_support)+Vector3.UP*rest.origin.y
	var toe := float(_furniture_pose.get("toe",0.0)) * (1.0 if side=="L" else -1.0) * w
	# The target already eases with the sit/stand clip. Another round of
	# rotational blending here raises the planted soles off the floor.
	var prior_blend := _blend
	_blend = 1.0
	_solve_leg_to(side,rest.origin.lerp(ankle,w),0.0,toe)
	_blend = prior_blend


func _sip_strength() -> float:
	if _furniture_pose.get("action", "") != "Seat_Sip":
		return 0.0
	var phase := float(_furniture_pose.phase)
	return smoothstep(0.18, 0.44, phase) * (1.0-smoothstep(0.62,0.82,phase))


func _furniture_hands() -> void:
	var phase := float(_furniture_pose.phase)
	var chest_i := int(_indices.get("C_Chest", -1))
	var head_i := int(_indices.get("C_Head", -1))
	var rhand_i := int(_indices.get("R_Hand", -1))
	if mini(mini(chest_i, head_i), rhand_i) < 0:
		return
	var chest := _skeleton.get_bone_global_pose(chest_i)
	if not _furniture_seated:
		var w := smoothstep(.035,.105,phase) * (1.0-smoothstep(.214,.37,phase))
		var contact := _skeleton.to_local(_furniture_pose.palm)
		var existing := _skeleton.get_bone_global_pose(rhand_i)
		var down_fingers := Basis(Vector3.BACK, PI * 0.5) * existing.basis
		var wrist := contact + Vector3.UP * 0.025 - Vector3.BACK * 0.040
		_furniture_arm("R", Transform3D(down_fingers, wrist), Vector3(-0.76, -0.15, -0.26), w)
		_grip_fingers("R", "reach")
		return
	if _furniture_pose.action != "Seat_Sip":
		return
	var reach := smoothstep(.02,.16,phase) * (1.0-smoothstep(.86,.996,phase))
	var sip := _sip_strength()
	var head := _skeleton.get_bone_global_pose(head_i)
	var mouth := head.origin + head.basis.y.normalized() * 0.021 + head.basis.z.normalized() * 0.083
	var rest := chest.origin + Vector3(-0.205,-0.255,0.255)
	var up := Vector3(0.02,0.997,-0.07).normalized().lerp(Vector3(0.16,0.42,-0.89).normalized(),sip).normalized()
	var distal := Vector3(0.29, 0.54, 0.70).lerp(Vector3(0.33, 0.78, 0.51), sip)
	distal = (distal - up * distal.dot(up)).normalized()
	var pole := Vector3(-0.96, -0.62, 0.25)
	var hand_goal := Transform3D.IDENTITY
	# A tumbler has no azimuthal handle constraint. Reorient its roll to the
	# solved forearm, preserving the rim's approach while keeping the wrist
	# between flexion and radial deviation rather than folding sideways.
	for _refine in 5:
		var x := -distal
		var cup_basis := Basis(x, up, x.cross(up)).orthonormalized()
		var cup_center := rest.lerp(mouth - cup_basis * SipProp.sip_lip(), sip)
		hand_goal = Transform3D(cup_basis,cup_center) * SipProp.mount().affine_inverse()
		var forearm := _sip_forearm(hand_goal.origin,pole,reach)
		var projected := forearm - up*forearm.dot(up)
		if projected.length_squared() > .015:
			distal = distal.lerp(projected.normalized(),.58).normalized()
	_furniture_arm("R", hand_goal, pole, reach)
	_grip_sip_cup(SipProp.grip_weight(phase))


func _seated_left_hand() -> void:
	var rail: Vector3 = _furniture_pose.get("left_arm",Vector3.INF)
	if rail.is_finite():
		if _furniture_weight<=.0001:return
		# On this model the wooden armrest is well outside the skirt.
		var palm_frame := Basis(Vector3.BACK,Vector3.UP,Vector3.LEFT)
		var wrist := _skeleton.to_local(rail)-palm_frame*Grip.LEFT_PALM_CENTER
		_furniture_arm("L",Transform3D(palm_frame,wrist),Vector3(.38,-.29,-.31),_furniture_weight*.94)
		return
	var arm_weight := _furniture_weight
	if _furniture_pose.action=="Seat_Down":
		# Bring the palm up ahead of the torso lowering. Blending this with the
		# later pelvis weight leaves the hand inside the cloth on the way down.
		arm_weight=smoothstep(.025,.32,float(_furniture_pose.phase))
	if arm_weight<=.0001:return
	var thigh_i := int(_indices.get("L_UpperLeg",-1))
	var knee_i := int(_indices.get("L_LowerLeg",-1))
	if mini(thigh_i,knee_i)<0:return
	var thigh := _skeleton.get_bone_global_pose(thigh_i).origin
	var knee := _skeleton.get_bone_global_pose(knee_i).origin
	var tangent := Vector3(knee.x-thigh.x,0.0,knee.z-thigh.z).normalized()
	if tangent.length_squared()<.5:tangent=Vector3.BACK
	var sideways := tangent.cross(Vector3.UP).normalized()
	var palm_frame := Basis(tangent,Vector3.UP,sideways)
	var pad := thigh.lerp(knee,.59)-sideways*.018
	var samples := PackedVector3Array()
	for z: float in [-.06,-.02,.02,.066,.091]:
		for side: float in [-.037,0.0,.037]:
			samples.append(pad+tangent*z+sideways*side)
	var cloth := _lap_contact.surface_heights(samples,pad.y)
	var top := pad.y+.062
	for h in cloth:
		top=maxf(top,h)
	# Use the palm pad rather than the wrist as the physical contact point.
	var phase := float(_furniture_pose.phase)
	var entering: bool = _furniture_pose.action=="Seat_Down"
	pad.y=top+.013+(.052*(1.0-smoothstep(.31,.92,phase)) if entering else 0.0)
	var wrist := pad-palm_frame*Grip.LEFT_PALM_CENTER
	var pole := Vector3(.34,-.42,-.32)
	_furniture_arm("L",Transform3D(palm_frame,wrist),pole,arm_weight)
	if entering or _furniture_pose.action=="Seat_Up":
		var hand_i := int(_indices.get("L_Hand",-1))
		if hand_i<0:return
		var posed := _skeleton.get_bone_global_pose(hand_i)
		var lift := _lap_contact.approach_lift(posed.origin.y)
		if lift>.0005:
			posed.origin.y+=lift
			_furniture_arm("L",posed,pole,1.0)


# Same two-bone reach as _furniture_arm; only evaluates the forearm direction.
func _sip_forearm(goal: Vector3, pole_hint: Vector3, weight: float) -> Vector3:
	var shoulder_index := int(_indices.get("R_UpperArm", -1))
	var elbow_index := int(_indices.get("R_LowerArm", -1))
	var wrist_index := int(_indices.get("R_Hand", -1))
	if mini(mini(shoulder_index,elbow_index),wrist_index) < 0:
		return Vector3.UP
	var shoulder := _skeleton.get_bone_global_pose(shoulder_index).origin
	var current := _skeleton.get_bone_global_pose(wrist_index).origin
	var ray := current.lerp(goal,weight)-shoulder
	var direction := ray.normalized()
	var upper_rest: Transform3D = _rests[elbow_index]
	var lower_rest: Transform3D = _rests[wrist_index]
	var a := upper_rest.origin.length()
	var b := lower_rest.origin.length()
	var d := clampf(ray.length(),absf(a-b)+.003,a+b-.002)
	var along := (a*a-b*b+d*d)/(2.0*d)
	var bend := sqrt(maxf(0.0,a*a-along*along))
	var pole := (pole_hint-direction*direction.dot(pole_hint)).normalized()
	return (direction*(d-along)-pole*bend).normalized()


func _grip_sip_cup(closed: float) -> void:
	# Independent calibrated MCP/PIP/DIP envelopes for this five-digit
	# VRoid skeleton. They are not the cylindrical flashlight fist: index
	# and little finger are staggered across the open cup's outside wall.
	var flex := [
		Vector3(0.553, 0.552, 0.570),
		Vector3(0.639, 0.650, 0.570),
		Vector3(0.611, 0.631, 0.517),
		Vector3(0.510, 0.639, 0.552),
	]
	var active_blend := _blend
	_blend = 1.0
	for i in 4:
		var digit: String = ["Index", "Middle", "Ring", "Little"][i]
		var lag := [0.06, 0.0, 0.04, 0.13][i] as float
		var f := smoothstep(lag, 1.0, closed)
		var pose := Vector3(0.12, 0.17, 0.09).lerp(flex[i], f)
		for j in 3:
			_angles("R_" + digit + str(j+1), Vector3(0.0, 0.0, pose[j]))
	# Thumb comes in from the wrist side, opposite the hooked fingers. Each
	# target is in the hand frame, with the distal pad on a separate sector
	# of the cup; never pass the thumb through the circle toward the nail side.
	var hand_index := int(_indices.get("R_Hand", -1))
	if hand_index >= 0:
		var hand := _skeleton.get_bone_global_pose(hand_index)
		for j in 3:
			var label := "R_Thumb" + str(j+1)
			var idx := int(_indices.get(label, -1))
			if idx < 0:
				continue
			_angles(label, Vector3.ZERO)
			var jaw := smoothstep(0.04, 0.94, closed)
			if j == 2:
				var parent := _skeleton.get_bone_parent(idx)
				var rest: Transform3D = _rests[idx]
				var root := _skeleton.get_bone_global_pose(idx).origin
				var wanted := hand * Vector3(-0.049, -0.082, 0.029)
				var inv := _skeleton.get_bone_global_pose(parent).basis.orthonormalized().inverse()
				var start := rest.basis.x.normalized() * -1.0
				var turn := Quaternion(start, (inv * (wanted - root)).normalized())
				var normal := rest.basis.orthonormalized().get_rotation_quaternion()
				_skeleton.set_bone_pose_rotation(idx, normal.slerp((turn * normal).normalized(), jaw))
			else:
				var target := "R_Thumb" + str(j+2)
				var next_index := int(_indices.get(target, -1))
				if next_index < 0:
					continue
				var origin := _skeleton.get_bone_global_pose(idx).origin
				var normal := (_skeleton.get_bone_global_pose(next_index).origin - origin).normalized()
				var points := [Vector3(-0.0145, -0.042, 0.031), Vector3(-0.0295, -0.0725, 0.033)]
				var aimed := (hand * Vector3(points[j]) - origin).normalized()
				_aim(label, target, normal.lerp(aimed, jaw))
	_blend = active_blend


func _furniture_arm(side: String, goal: Transform3D, pole_hint: Vector3, weight: float) -> void:
	if weight <= 0.001:
		return
	var upper := int(_indices.get(side + "_UpperArm", -1))
	var lower := int(_indices.get(side + "_LowerArm", -1))
	var hand := int(_indices.get(side + "_Hand", -1))
	if mini(mini(upper, lower), hand) < 0:
		return
	var shoulder := _skeleton.get_bone_global_pose(upper).origin
	var wrist := _skeleton.get_bone_global_pose(hand)
	var radial := wrist.origin.lerp(goal.origin, weight) - shoulder
	var direction := radial.normalized()
	if direction.length_squared() < 0.5:
		return
	var upper_rest: Transform3D = _rests[lower]
	var lower_rest: Transform3D = _rests[hand]
	var humerus := upper_rest.origin.length()
	var forearm := lower_rest.origin.length()
	var dist := clampf(radial.length(), absf(humerus-forearm)+.003, humerus+forearm-.002)
	var along := (humerus*humerus-forearm*forearm+dist*dist)/(2.0*dist)
	var bend := sqrt(maxf(0.0,humerus*humerus-along*along))
	var pole := (pole_hint - direction * direction.dot(pole_hint)).normalized()
	if pole.length_squared() < .5:
		pole = direction.cross(Vector3.BACK).normalized()
	var elbow := direction * along + pole * bend
	var prior := _blend
	_blend = 1.0
	_aim(side + "_UpperArm", side + "_LowerArm", elbow)
	_aim(side + "_LowerArm", side + "_Hand", shoulder + direction * dist - _skeleton.get_bone_global_pose(lower).origin)
	_orient_bone(hand, wrist.basis.orthonormalized().slerp(goal.basis.orthonormalized(),weight))
	_blend = prior


func _apply_greeting_pose(weight: float) -> Array:
	if weight <= 0.0:
		return [Vector3.ZERO, Vector3.ZERO, 0.0]
	var at := clampf(_greeting_phase * 1.13 - 0.035, 0.0, 1.0) * float(Greeting.FRAMES.size() - 1)
	var n := floori(at)
	var a: Array = Greeting.FRAMES[n]
	var b: Array = Greeting.FRAMES[mini(n + 1, Greeting.FRAMES.size() - 1)]
	var fraction := at - floorf(at)
	var arm := Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), fraction)
	var fore := Vector3(a[3], a[4], a[5]).lerp(Vector3(b[3], b[4], b[5]), fraction)
	var roll := -0.13 + lerpf(float(a[6]), float(b[6]), fraction)
	if _fp:
		# Keep the open palm low and left of the lens. Same source forearm
		# oscillation, reduced amplitude, no visual root/camera yaw rotation.
		arm = (Vector3(0.44, -0.21, 0.85) + arm * 0.24).normalized()
		fore = (Vector3(-0.09, 0.29, 0.88) + fore * 0.45).normalized()
		roll = 0.0
	return [arm, fore, roll]


func _greeting_wrist(weight: float) -> void:
	var index := int(_indices.get("L_Hand", -1))
	if index < 0:
		return
	var frame := _skeleton.get_bone_global_pose(index).basis.orthonormalized()
	var accent := sin(_greeting_phase * TAU * 3.0) * (0.23 if _fp else 0.27)
	var palms_forward := Basis(Vector3.UP, Vector3.FORWARD, Vector3.LEFT)
	var wave := palms_forward.rotated(Vector3.BACK, accent)
	_orient_bone(index, frame.slerp(wave, weight))


func _sample_swim(delta: float, swimming: bool) -> void:
	var smoothing := 1.0 - exp(-delta * 7.5)
	var aim_mix := 0.0
	var aim_up := 0.0
	var body := get_parent() as CharacterBody3D
	if swimming and body != null:
		var v := body.get_real_velocity()
		aim_mix = smoothstep(0.22, 1.95, Vector2(v.x, v.z).length())
		aim_up = clampf(v.y * 0.5, -1.0, 1.0)
	_swim_mix = lerpf(_swim_mix, aim_mix, smoothing)
	_swim_up = lerpf(_swim_up, aim_up, smoothing)
	_swim_pose_weight = lerpf(_swim_pose_weight, float(swimming), smoothing)
	_swim_lean = lerpf(_swim_lean, (0.09 + 1.01 * _swim_mix - 0.23 * _swim_up) if swimming else 0.0, smoothing)
	if not swimming:
		return
	_swim_tread = fposmod(_swim_tread + delta * (0.74 + 0.23 * absf(_swim_up)) * _speed, 1.0)
	_swim_stroke = fposmod(_swim_stroke + delta * _speed / float(Ground.SWIM["Stroke"]["duration"]), 1.0)
	for i in _swim_tracks.size():
		var idle := _swim_vector("Tread", _swim_tread, i * 3)
		var stroke := _swim_vector("Stroke", _swim_stroke, i * 3)
		if i % 4 < 2:
			# Pair the source arms at the same phase rather than allowing one
			# hand to lag or switch sides. Preserve the source pull and glide.
			var opposite := _swim_vector("Stroke", _swim_stroke, ((i + 4) % 8) * 3)
			stroke = (stroke + Vector3(-opposite.x, opposite.y, opposite.z)).normalized()
		else:
			stroke = _compact_swim_kick(stroke, i % 4 == 3)
		_swim_tracks[i] = idle.lerp(stroke, _swim_mix).normalized()


static func _compact_swim_kick(direction: Vector3, shin: bool) -> Vector3:
	# Retain the original fore/aft knee bend and squeeze; change only lateral
	# spread. The bones keep their actual lengths and both feet still trail.
	var lateral := 0.25 if shin else 0.30
	return Vector3(direction.x * lateral, direction.y, direction.z).normalized()


func _swim_vector(clip: String, phase: float, col: int) -> Vector3:
	var frames: Array = Ground.SWIM[clip]["frames"]
	var at := phase * float(frames.size())
	var i := floori(at) % frames.size()
	var a: Array = frames[i]
	var b: Array = frames[(i + 1) % frames.size()]
	return Vector3(a[col], a[col + 1], a[col + 2]).lerp(Vector3(b[col], b[col + 1], b[col + 2]), at - floorf(at))


func _swim_legs() -> void:
	_sole_contact.clear()
	_contact_weight.clear()
	for side in ["L", "R"]:
		var col := 2 if side == "L" else 6
		var upper: String = side + "_UpperLeg"
		var lower: String = side + "_LowerLeg"
		var foot: String = side + "_Foot"
		var glide := _swim_pose_weight
		_aim(upper, lower, Vector3.DOWN.lerp(_swim_tracks[col], glide).normalized())
		_aim(lower, foot, Vector3.DOWN.lerp(_swim_tracks[col + 1], glide).normalized())
		_angles(foot, Vector3(0.26 * glide, 0.0, 0.0))


func _ground_curve(kind: String, phase: float) -> Vector3:
	var frames: Array = Ground.ACTIONS[kind]["frames"]
	var at := phase * float(frames.size() - 1)
	var i := mini(floori(at), frames.size() - 1)
	var j := mini(i + 1, frames.size() - 1)
	var a: Array = frames[i]
	var b: Array = frames[j]
	return Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), at - float(i))


func _set_hand_on_hip(weight: float) -> void:
	var a := int(_indices.get("L_UpperArm", -1))
	var b := int(_indices.get("L_LowerArm", -1))
	var c := int(_indices.get("L_Hand", -1))
	var h := int(_indices.get("C_Hips", -1))
	if mini(mini(a, b), mini(c, h)) < 0:
		return
	var hip := _skeleton.get_bone_global_pose(h)
	var palm_position := hip.origin + Vector3(0.148, 0.062, 0.036)
	var shoulder := _skeleton.get_bone_global_pose(a).origin
	var frame_now := _skeleton.get_bone_global_pose(c)
	var palm_frame := Basis(Vector3.DOWN, Vector3.LEFT, Vector3.FORWARD)
	var desired := frame_now.origin.lerp(palm_position - palm_frame * Grip.LEFT_PALM_CENTER, weight)
	var length_a := (_rests[b] as Transform3D).origin.length()
	var length_b := (_rests[c] as Transform3D).origin.length()
	var ray := (desired - shoulder).normalized()
	var distance := clampf(shoulder.distance_to(desired), absf(length_a - length_b) + 0.004, length_a + length_b - 0.004)
	var guide := Vector3(1.0, -0.11, -0.2)
	var side := (guide - ray * guide.dot(ray)).normalized()
	var along := (length_a * length_a - length_b * length_b + distance * distance) / (2.0 * distance)
	var elbow := shoulder + along * ray + side * sqrt(maxf(0.0, length_a * length_a - along * along))
	var prior := _blend
	_blend = 1.0
	_aim("L_UpperArm", "L_LowerArm", elbow - shoulder)
	_aim("L_LowerArm", "L_Hand", shoulder + ray * distance - _skeleton.get_bone_global_pose(b).origin)
	_orient_bone(c, frame_now.basis.orthonormalized().slerp(palm_frame, weight))
	_blend = prior


func _run_arm(start: int) -> Vector3:
	var t := _gait / TAU * RunTake.ARMS.size()
	var i := floori(t) % RunTake.ARMS.size()
	var a: Array = RunTake.ARMS[i]
	var b: Array = RunTake.ARMS[(i+1)%RunTake.ARMS.size()]
	return Vector3(a[start],a[start+1],a[start+2]).lerp(Vector3(b[start],b[start+1],b[start+2]),t-floorf(t))


func _secondary_follow(delta: float, pitch: float, roll: float, breath: float, swivel_rate: float) -> void:
	# Small, critically damped overlap on modeled hair/hem bones. The shirt
	# follows the chest rig; attached props remain under their socket solver.
	var torque := clampf(-swivel_rate * 0.0045, -0.064, 0.064)
	var target := Vector2(pitch * -0.10 - 0.022 * breath, roll * -0.17 + 0.020 * sin(_gait) * _move_weight + torque)
	target += Vector2(_travel_pitch*.42 - _settle*.062, -_turn_bank*.44)
	var step := minf(delta, 0.033)
	_hem_speed += ((target * .78 - _hem) * 155.0 - _hem_speed * 18.0) * step
	_hem += _hem_speed * step
	_follow_velocity += ((target - _follow) * 76.0 - _follow_velocity * 12.8) * step
	_follow += _follow_velocity * step
	for index in _spring_bones:
		var bind: Array = _spring_bones[index]
		var rest: Quaternion = bind[0]
		var gain: float = bind[1]
		if bind[2]:
			var swing := float(bind[3]) * sin(_gait + .52) * _move_weight
			var panel := -.12 * maxf(0.0, swing) if bind[4] else .046 * swing
			var hem := Vector3(clampf(_hem.x + panel,-.17,.12), torque*.57,clampf(_hem.y,-.095,.095))
			_skeleton.set_bone_pose_rotation(index, rest * Quaternion.from_euler(hem * (1.0-_furniture_weight)))
			continue
		_skeleton.set_bone_pose_rotation(index, rest * Quaternion.from_euler(Vector3(clampf(_follow.x, -0.095, 0.095) * gain, 0.0, clampf(_follow.y, -0.075, 0.075) * gain)))


func _capture_slide_entry() -> void:
	if _skeleton == null:
		return
	var center := int(_indices.get("C_Hips", -1))
	if center >= 0:
		var base: Transform3D = _rests[center]
		_slide_entry_hips = _skeleton.get_bone_pose_position(center) - base.origin
	for i in 2:
		var side := "L" if i == 0 else "R"
		var ankle := int(_indices.get(side + "_Foot", -1))
		if ankle >= 0:
			var rest: Transform3D = _foot_rest[ankle]
			var current := _skeleton.get_bone_global_pose(ankle)
			_slide_entry_feet[i] = current.origin - rest.origin
			var rotation := current.basis.orthonormalized() * rest.basis.orthonormalized().inverse()
			_slide_entry_toes[i] = clampf(rotation.get_euler().x, -0.54, 0.70)
		var shoulder := int(_indices.get(side + "_UpperArm", -1))
		var elbow := int(_indices.get(side + "_LowerArm", -1))
		var wrist := int(_indices.get(side + "_Hand", -1))
		if mini(mini(shoulder, elbow), wrist) >= 0:
			var base := _skeleton.get_bone_global_pose(shoulder).origin
			var joint := _skeleton.get_bone_global_pose(elbow).origin
			var end := _skeleton.get_bone_global_pose(wrist).origin
			_slide_entry_arms[i * 2] = (joint - base).normalized()
			_slide_entry_arms[i * 2 + 1] = (end - joint).normalized()


func _clip_channel(key: String, t: float, index: int) -> float:
	var frames: Array = SlideSource.CLIPS[key]
	var at := clampf(t, 0.0, 1.0) * (frames.size() - 1)
	var i := floori(at)
	var a: float = frames[i][index]
	var b: float = frames[mini(i + 1, frames.size() - 1)][index]
	var prev: float = frames[maxi(i - 1, 0)][index]
	var next: float = frames[mini(i + 2, frames.size() - 1)][index]
	var h := at - float(i)
	var step := b - a
	var pre := a - prev
	var post := next - b
	# Monotone Hermite interpolation smooths sampled FK curves without
	# inventing below-floor foot extrema around contacts.
	var m := 2.0 * pre * step / (pre + step) if pre * step > 0.0 else 0.0
	var n := 2.0 * step * post / (step + post) if step * post > 0.0 else 0.0
	return lerpf(a, b, h * h * (3.0 - 2.0 * h)) + h * (1.0 - h) * (m * (1.0 - h) - n * h)


func _sample_slide(p: float) -> void:
	# Wide overlaps match first heel plant and final step rather than cutting
	# the three original clips at their boundaries. Collision still owns travel.
	var start := 0.64 * clampf(p / 0.43, 0.0, 1.0)
	var middle := 0.30 * clampf((p - 0.27) / 0.49, 0.0, 1.0)
	var finish := 0.76 * clampf((p - 0.61) / 0.39, 0.0, 1.0)
	var join := DashRhythm.ease_window(0.25, 0.43, p)
	var lift := DashRhythm.ease_window(0.61, 0.88, p)
	for i in _slide.size():
		var on_heel := lerpf(_clip_channel("Start", start, i), _clip_channel("Slide", middle, i), join)
		_slide[i] = lerpf(on_heel, _clip_channel("Recover", finish, i), lift)


func _ground_slide_legs(p: float, weight: float, match_entry: float) -> void:
	_sole_contact.clear()
	_contact_weight.clear()
	var low := DashRhythm.crouch_amount(p)
	for i in 2:
		var at := 7 + i * 4
		var drive := Vector3(_slide[at], _slide[at+1], _slide[at+2])
		drive.x *= 0.68
		drive.y = clampf(drive.y * 0.72, -0.008, 0.235) * (1.0 - low * 0.85)
		drive.z *= 0.87
		if drive.z > 0.0:
			drive.z *= _dash_clearance
		if i == 0:
			drive.z -= 0.11 * low
			drive.x += 0.09 * low
		else:
			drive.x -= 0.018 * low
		var gait_at := 6 + i * 4
		var locomotion := Vector3(_locomotion[gait_at], _locomotion[gait_at+1], _locomotion[gait_at+2]) * _move_weight
		var entry: Vector3 = _slide_entry_feet[i]
		var on_ground := locomotion.lerp(drive, weight).lerp(entry, match_entry)
		var pitch := lerpf(clampf(_locomotion[gait_at+3], -0.54, 0.70) * _move_weight, clampf(_slide[at+3], -0.54, 0.53), weight)
		_action_ankle("L" if i == 0 else "R", on_ground, lerpf(pitch, _slide_entry_toes[i], match_entry))


func _side_kick_sample(p: float) -> Array:
	var t := clampf(p, 0.0, 1.0) * (SideKickPose.FRAMES.size() - 1)
	var i := int(floorf(t))
	var j := mini(i + 1, SideKickPose.FRAMES.size() - 1)
	var a: Array = SideKickPose.FRAMES[i]
	var b: Array = SideKickPose.FRAMES[j]
	var out: Array = []
	for q in a.size():
		out.append(lerpf(float(a[q]), float(b[q]), t - i))
	return out


func _kick_accent(p: float) -> float:
	return smoothstep(0.41, 0.565, p) * (1.0 - smoothstep(0.635, 0.815, p))


func _side_kick_legs(p: float, swivel: float) -> void:
	_sole_contact.clear()
	_contact_weight.clear()
	var k := _side_kick_sample(p)
	var weight := smoothstep(0.045, 0.23, p) * (1.0 - smoothstep(0.82, 0.99, p))
	var reach := _kick_accent(p)
	var l_id := int(_indices.get("L_Foot", -1))
	var r_id := int(_indices.get("R_Foot", -1))
	var hip_id := int(_indices.get("R_UpperLeg", -1))
	var knee_id := int(_indices.get("R_LowerLeg", -1))
	if mini(mini(l_id, r_id), mini(hip_id, knee_id)) < 0:
		return
	var planted: Vector3 = (_foot_rest[l_id] as Transform3D).origin
	var sole := planted.rotated(Vector3.UP, -swivel) + Vector3(0.028, 0.006, 0.055).rotated(Vector3.UP, -swivel) * weight
	_solve_leg_to("L", sole, 0.08 * weight)
	var rest: Vector3 = (_foot_rest[r_id] as Transform3D).origin
	var hip := _skeleton.get_bone_global_pose(hip_id).origin
	var length := (_rests[knee_id] as Transform3D).origin.length() + (_rests[r_id] as Transform3D).origin.length()
	# ACCAD's raised ankle / recoil trace drives the whole arc. Compress
	# the source's upward accent into a near-horizontal silhouette on the
	# shorter rig, with a planted support sole and soft remaining knee angle.
	# The anticipation has a compact raised knee before the heel extends.
	# Delay the reference strike until the visible contact and keep its return.
	var tuck := smoothstep(0.08, 0.27, p) * (1.0 - smoothstep(0.41, 0.56, p))
	var template := Vector3(-float(k[0]) * 0.93, float(k[1]) * 0.65 - 0.046, float(k[2]) * 0.57)
	var chamber := hip + template.lerp(Vector3(-0.14, -0.26, 0.25), tuck)
	var direction := Vector3(-1.0, -0.035, 0.10 + float(k[2]) * 0.23).normalized()
	if _fp:
		chamber = (chamber - hip).rotated(Vector3.UP, 1.18) + hip
		direction = direction.rotated(Vector3.UP, 1.18)
	var extended := hip + direction * length * 0.994
	var ankle := rest.lerp(chamber.lerp(extended, reach), weight)
	var normal_blend := _blend
	_blend = lerpf(_blend, 1.0, reach)
	_solve_leg_to("R", ankle, lerpf(-0.19 * weight, -0.05, reach))
	_blend = normal_blend


func _shotgun_legs(p: float, crouch: float) -> void:
	_sole_contact.clear()
	_contact_weight.clear()
	var scale := lerpf(1.0, 0.55, crouch)
	var kick := ShotgunAccent.strength(p)
	var retreat := ShotgunAccent.back_step(p)
	var lift := ShotgunAccent.step_lift(p)
	var lead := Vector3(0.033 * kick, 0.014 * kick, -0.032 * kick)
	var rear := Vector3(-0.071 * retreat, lift, -0.265 * retreat)
	var entry := 1.0 - smoothstep(0.0, 0.24, p)
	var left_before: Vector3 = _shotgun_entry_feet[0]
	var right_before: Vector3 = _shotgun_entry_feet[1]
	_action_ankle("L", (lead * scale).lerp(left_before, entry), -0.085 * kick)
	_action_ankle("R", (rear * scale).lerp(right_before, entry), -0.28 * retreat + lift * 0.72)


func _action_ankle(side: String, offset: Vector3, pitch: float) -> void:
	var fi := int(_indices.get(side + "_Foot", -1))
	if fi < 0:
		return
	var rest: Transform3D = _foot_rest[fi]
	_solve_leg_to(side, rest.origin + offset, pitch)


func _sample_idle(kind: String, delta: float) -> void:
	var clip: Dictionary = UAL.IDLES[kind]
	var frames: Array = clip["frames"]
	var at := fposmod(_age / float(clip["duration"]), 1.0) * frames.size()
	var i := floori(at) % frames.size()
	var j := (i + 1) % frames.size()
	var f := at - floorf(at)
	var release := 1.0 - exp(-delta * 10.0)
	for k in _idle_curve.size():
		_idle_curve[k] = lerpf(_idle_curve[k], lerpf(float(frames[i][k]), float(frames[j][k]), f), release)


func _carry_channel(state: String, one_shot: float = -1.0) -> Array:
	var clip: Dictionary = Carriage.CLIPS[state]
	var frames: Array = clip["frames"]
	var phase := _gait / TAU if state in ["Walk", "Run"] else fposmod(_age / float(clip["duration"]), 1.0)
	var sample := phase * frames.size() if one_shot < 0.0 else clampf(one_shot,0.0,1.0) * (frames.size()-1)
	var i := floori(sample) % frames.size()
	var first: Array = frames[i]
	var second: Array = frames[(i + 1) % frames.size()]
	var f := sample - floorf(sample)
	var out := []
	for j in range(0, 9, 3):
		out.append(Vector3(first[j], first[j+1], first[j+2]).lerp(Vector3(second[j], second[j+1], second[j+2]), f))
	return out


func _sample_prop_carriage(delta: float, immediate: bool) -> void:
	var gain := 1.0 if immediate else 1.0 - exp(-delta * 14.0)
	_carry_view_weight = lerpf(_carry_view_weight, float(_fp), gain)
	var idle := _carry_channel("Rest")
	var walk := _carry_channel("Walk")
	var run := _carry_channel("Run")
	var focus := _carry_channel("Focus")
	var draw_weight := sin(_long_cycle.phase * PI)
	var transfer := _carry_channel("Transfer", _long_cycle.phase) if draw_weight > 0.01 else idle
	for i in 3:
		var base: Vector3 = idle[i]
		var walk_sample: Vector3 = walk[i]
		var run_sample: Vector3 = run[i]
		var aim_sample: Vector3 = focus[i]
		var value := base.lerp(walk_sample.lerp(run_sample, _walk_mix), _move_weight)
		value = value.lerp(aim_sample, _carry_view_weight * 0.82)
		var transfer_sample: Vector3 = transfer[i]
		value = value.lerp(transfer_sample, draw_weight * 0.44)
		if i == 0:
			_carry_angles = _carry_angles.lerp(value, gain)
		else:
			_carry_poles[i-1] = _carry_poles[i-1].lerp(value, gain)


func _pose_prop_carriage(recoil: float, shotgun_phase: float = -1.0) -> void:
	var chest_id := int(_indices.get("C_UpperChest", -1))
	if chest_id < 0 or not _indices.has_all(["L_UpperArm", "L_LowerArm", "L_Hand", "R_UpperArm", "R_LowerArm", "R_Hand"]):
		return
	var chest := _skeleton.get_bone_global_pose(chest_id)
	chest.basis = chest.basis.orthonormalized()
	# Solve both wrists around one shared prop transform, not a separately
	# offset mesh. Carry runs diagonally in front of the body; in the focused
	# views the rear pad turns toward the outside shoulder, never its center.
	var aim := chest.basis.inverse() * _aim_dir
	var running := _move_weight * _walk_mix
	var carry_axis := Vector3(0.87 + 0.13 * running, -0.39 + 0.04 * running, 0.51 - 0.07 * running)
	var ready_axis := Vector3(0.34 + clampf(aim.x, -0.36, 0.36) * 0.20, clampf(aim.y, -0.64, 0.28), 0.92)
	var axis := carry_axis.normalized().lerp(ready_axis.normalized(), _carry_view_weight).normalized()
	axis = (axis + Vector3.UP * recoil * 0.16).normalized()
	var prop_basis := Grip.orientation(chest.basis * axis, chest.basis.y)
	var size := Grip.mount("scoped_rifle").basis.x.length()
	var carry_pad := Vector3(-0.203 - 0.014 * running, 0.031, 0.081 - running * 0.010)
	if not _fp and _state in ["Walk","Run","Idle"]:
		carry_pad.y += .006 * sin(_gait*2.0-.6) * _move_weight + .003 * sin(_age*2.32)
		carry_pad.x += .006 * sin(_gait) * _move_weight
	var ready_pad := Vector3(-0.216, 0.083, -0.036)
	var pad := carry_pad.lerp(ready_pad, _carry_view_weight)
	pad.y += 0.018 * recoil + clampf(_carry_angles.z, -0.10, 0.10) * 0.04
	pad.z += 0.009 * running - 0.011 * recoil
	if shotgun_phase >= 0.0:
		var focus := ShotgunAccent.face_aim(shotgun_phase)
		var bump := ShotgunAccent.strength(shotgun_phase)
		var rig_dir := _skeleton.global_basis.orthonormalized().inverse() * _shotgun_world_direction
		var shot_axis := (rig_dir + Vector3.UP * (0.26 * bump)).normalized()
		var toward := Grip.orientation(shot_axis, chest.basis.y)
		prop_basis = prop_basis.slerp(toward, focus)
		pad = pad.lerp(Vector3(-0.164, 0.078, -0.081), focus)
		pad.y += 0.028 * bump
		pad.z -= 0.03 * bump
	var scaled := prop_basis.scaled(Vector3.ONE * size)
	var prop := Transform3D(scaled, chest * pad - scaled * _long_rear)
	var attached := _long_mount != null and not _long_cycle.id.is_empty()
	var right_weight := 1.0
	var left_weight := 1.0
	if attached:
		prop = _long_cycle.transform_in(chest, prop)
		_long_mount.transform = prop
		right_weight = _long_cycle.right_weight()
		left_weight = _long_cycle.left_weight()
		if right_weight <= 0.0:
			return
	var dominant := prop * Grip.mount("scoped_rifle").affine_inverse()
	var support_socket := Grip.rifle_support_palm()
	support_socket.origin = _long_support
	var support := prop * support_socket
	support.basis = support.basis.orthonormalized()
	support.origin -= support.basis * Grip.LEFT_PALM_CENTER
	var left_source: Vector3 = _carry_poles[0]
	var right_source: Vector3 = _carry_poles[1]
	var left_pole := Vector3(0.62, -0.86, -0.34).lerp(left_source, 0.30)
	var right_pole := Vector3(-0.54, -0.71, -0.09).lerp(right_source, 0.48)
	if attached:
		right_pole = _long_cycle.right_elbow(right_pole)
		var hover := _long_cycle.left_hover()
		support.origin += chest.basis * Vector3(0.055, -0.07, 0.045) * hover
		left_pole = Vector3(0.73, -0.85, -0.22).lerp(left_pole, 1.0 - hover)
	_set_prop_arm("R", dominant, chest.basis * right_pole, right_weight)
	# In transit this is a carrying contact, not the final hand pose. Let
	# the wrist follow the forearm while pinning its palm to the same point.
	# The correction fades before the prop becomes ready for gameplay.
	if attached and right_weight >= 0.99:
		var pivot := smoothstep(0.22,0.35,_long_cycle.phase) * (1.0 - smoothstep(0.78,0.97,_long_cycle.phase))
		if pivot > 0.001:
			var line := (_skeleton.get_bone_global_pose(int(_indices["R_Hand"])).origin -
				_skeleton.get_bone_global_pose(int(_indices["R_LowerArm"])).origin).normalized()
			var distal := -dominant.basis.x.normalized()
			var bend_axis := distal.cross(line)
			if bend_axis.length_squared() > 0.01:
				var palm_center := Grip.LONG_RIGHT_PALM_CENTER
				var on_prop := dominant * palm_center
				var wrist_basis := dominant.basis.rotated(bend_axis.normalized(), clampf(distal.angle_to(line) - 0.52, 0.0, 1.62) * pivot)
				dominant = Transform3D(wrist_basis, on_prop - wrist_basis * palm_center)
				_set_prop_arm("R", dominant, chest.basis * right_pole)
	_set_prop_arm("L", support, chest.basis * left_pole, left_weight)


func _set_prop_arm(side: String, hand_goal: Transform3D, pole_hint: Vector3, weight: float = 1.0) -> void:
	if weight <= 0.0:
		return
	var upper := int(_indices[side + "_UpperArm"])
	var lower := int(_indices[side + "_LowerArm"])
	var hand := int(_indices[side + "_Hand"])
	var a: Transform3D = _rests[lower]
	var b: Transform3D = _rests[hand]
	var len_a := a.origin.length()
	var len_b := b.origin.length()
	var shoulder := _skeleton.get_bone_global_pose(upper).origin
	var wrist := _skeleton.get_bone_global_pose(hand)
	var reach := wrist.origin.lerp(hand_goal.origin, weight) - shoulder
	var direction := reach.normalized()
	var dist := clampf(reach.length(), absf(len_a - len_b) + 0.004, len_a + len_b - 0.003)
	var pole := (pole_hint - direction * pole_hint.dot(direction)).normalized()
	if pole.length_squared() < 0.5:
		pole = direction.cross(Vector3.BACK).normalized()
	if not _long_cycle.id.is_empty() and _long_cycle.phase < 0.998:
		var distal := hand_goal.basis.x.normalized() * (1.0 if side == "L" else -1.0)
		var natural := -distal + direction * distal.dot(direction)
		if natural.length_squared() > 0.04:
			var twist := pole.signed_angle_to(natural.normalized(), direction)
			var ease := sin(_long_cycle.phase * PI) * weight
			pole = pole.rotated(direction, clampf(twist, -0.42, 0.42) * ease)
	var along := (len_a * len_a + dist * dist - len_b * len_b) / (2.0 * dist)
	var height := sqrt(maxf(0.0, len_a * len_a - along * along))
	var elbow := direction * along + pole * height
	var solved := shoulder + direction * dist
	var prior := _blend
	_blend = 1.0
	_aim(side + "_UpperArm", side + "_LowerArm", elbow)
	_aim(side + "_LowerArm", side + "_Hand", solved - _skeleton.get_bone_global_pose(lower).origin)
	_orient_bone(hand, wrist.basis.orthonormalized().slerp(hand_goal.basis.orthonormalized(), weight))
	_blend = prior


func _solve_pistol_support(weight: float) -> void:
	var off_upper := int(_indices.get("L_UpperArm", -1))
	var off_lower := int(_indices.get("L_LowerArm", -1))
	var off_hand := int(_indices.get("L_Hand", -1))
	var main_hand := int(_indices.get("R_Hand", -1))
	if mini(mini(off_upper, off_lower), mini(off_hand, main_hand)) < 0:
		return
	var prop := _skeleton.get_bone_global_pose(main_hand) * Grip.mount("pistol")
	var contact := prop * Grip.pistol_support_palm()
	var palm_basis := contact.basis.orthonormalized()
	var wrist_world := contact.origin - palm_basis * Grip.LEFT_PALM_CENTER
	var shoulder := _skeleton.get_bone_global_pose(off_upper).origin
	var wrist := _skeleton.get_bone_global_pose(off_hand).origin.lerp(wrist_world, weight)
	var ray := (wrist - shoulder).normalized()
	var lower_rest: Transform3D = _rests[off_lower]
	var hand_rest: Transform3D = _rests[off_hand]
	var len_a := lower_rest.origin.length()
	var len_b := hand_rest.origin.length()
	var distance := clampf(shoulder.distance_to(wrist), absf(len_a - len_b) + 0.002, len_a + len_b - 0.002)
	var pole_hint := Vector3(0.46, -0.92, -0.35)
	var pole := (pole_hint - ray * pole_hint.dot(ray)).normalized()
	var projected := (len_a * len_a - len_b * len_b + distance * distance) / (2.0 * distance)
	var bend := sqrt(maxf(0.0, len_a * len_a - projected * projected))
	var elbow := shoulder + ray * projected + pole * bend
	# Arm positions are already smoothed by the Run transition and gait.
	# Solve to the moving socket exactly rather than trailing behind the hand.
	var prior_blend := _blend
	_blend = 1.0
	_aim("L_UpperArm", "L_LowerArm", elbow - shoulder)
	_aim("L_LowerArm", "L_Hand", shoulder + ray * distance - _skeleton.get_bone_global_pose(off_lower).origin)
	var resting_wrist := _skeleton.get_bone_global_pose(off_hand).basis.orthonormalized()
	_orient_bone(off_hand, resting_wrist.slerp(palm_basis, weight))
	_blend = prior_blend


func _torch_forearm(aim: Vector3, first_person: bool) -> Vector3:
	var z := aim.normalized()
	# Raise the forearm almost at a right angle to the barrel. The wrist is
	# driven by its actual elbow-to-hand line; the thumb points to the lens.
	var hint := Vector3(-0.18, 1.0, 0.04)
	var up := hint - z * hint.dot(z)
	return (up.normalized() + z * (0.42 if first_person else 0.20)).normalized()


func _fit_tool_wrist(side: String, tool_axis: Vector3) -> void:
	var lower := int(_indices.get(side + "_LowerArm", -1))
	var hand := int(_indices.get(side + "_Hand", -1))
	if mini(lower, hand) < 0:
		return
	var elbow := _skeleton.get_bone_global_pose(lower).origin
	var forearm := (_skeleton.get_bone_global_pose(hand).origin - elbow).normalized()
	var left := side == "L"
	var axis := tool_axis.normalized()
	if not left:
		# The freely carried bar may follow the forearm a little. This lets
		# the wrist stay within a comfortable bend even at extreme aim/pitch.
		# Only the torch is constrained to the unchanged camera beam axis.
		var close := axis.dot(forearm)
		if absf(close) > 0.53:
			var hinge := axis - forearm * close
			if hinge.length_squared() < 0.01:
				var previous := _skeleton.get_bone_global_pose(hand).basis.z.normalized()
				hinge = previous - forearm * previous.dot(forearm)
			if hinge.length_squared() < 0.01:
				var axis_hint := Vector3.UP if absf(forearm.dot(Vector3.UP)) < 0.80 else Vector3.BACK
				hinge = axis_hint - forearm * axis_hint.dot(forearm)
			var limit := clampf(close, -0.53, 0.53)
			axis = (hinge.normalized() * sqrt(1.0 - limit * limit) + forearm * limit).normalized()
	var hand_frame := Grip.anatomical_frame(axis, forearm, _tool_distal[side], left)
	_tool_distal[side] = hand_frame.x * (1.0 if left else -1.0)
	_orient_bone(hand, hand_frame)


func _handle_wrist(side: String, kind: String, tool_forward: Vector3, tool_up: Vector3) -> void:
	var i := int(_indices.get(side + "_Hand", -1))
	if i < 0:
		return
	var par := _skeleton.get_bone_parent(i)
	var local := _skeleton.get_bone_global_pose(par).basis.orthonormalized().inverse()
	var target_frame := Grip.orientation(tool_forward, tool_up) * Grip.barrel_frame(kind).inverse()
	var target := (local * target_frame).orthonormalized().get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(i, _skeleton.get_bone_pose_rotation(i).slerp(target, _blend))


func _grip_fingers(side: String, kind: String, trigger_phase: float = 1.0) -> void:
	var bend_sign := -1.0 if side == "L" else 1.0
	var primary := 0.19
	var middle := 0.24
	var tips := 0.14
	var thumb := 0.18
	match kind:
		"crowbar":
			primary = 0.76
			middle = 1.26
			tips = 0.89
			thumb = 0.54
		"pistol":
			primary = 0.83
			middle = 1.03
			tips = 0.77
			thumb = 0.46
		"long_grasp":
			primary = lerpf(primary, 0.83, trigger_phase)
			middle = lerpf(middle, 1.03, trigger_phase)
			tips = lerpf(tips, 0.77, trigger_phase)
			thumb = lerpf(thumb, 0.46, trigger_phase)
		"long_support":
			primary = lerpf(primary, 0.55, trigger_phase)
			middle = lerpf(middle, 0.88, trigger_phase)
			tips = lerpf(tips, 0.61, trigger_phase)
			thumb = lerpf(thumb, 0.43, trigger_phase)
		"pistol_support":
			primary = 0.72
			middle = 1.10
			tips = 0.65
			thumb = 0.31
		"rifle_support":
			primary = 0.55
			middle = 0.88
			tips = 0.61
			thumb = 0.43
		"flashlight":
			primary = 0.68
			middle = 0.96
			tips = 0.69
			thumb = 0.56
		"wave":
			primary = 0.12
			middle = 0.09
			tips = 0.10
			thumb = 0.18
		"fist":
			primary = lerpf(primary, 0.95, trigger_phase)
			middle = lerpf(middle, 1.36, trigger_phase)
			tips = lerpf(tips, 1.14, trigger_phase)
			thumb = lerpf(thumb, 0.61, trigger_phase)
		"gather":
			primary = lerpf(primary, .60, trigger_phase)
			middle = lerpf(middle, .74, trigger_phase)
			tips = lerpf(tips, .56, trigger_phase)
			thumb = lerpf(thumb, .37, trigger_phase)
		"tap":
			primary = lerpf(primary, .50, trigger_phase)
			middle = lerpf(middle, .85, trigger_phase)
			tips = lerpf(tips, .52, trigger_phase)
			thumb = lerpf(thumb, .35, trigger_phase)
		"reach":
			primary = 0.06
			middle = 0.08
			tips = 0.06
			thumb = 0.04

	for i in 4:
		var finger: String = ["Index", "Middle", "Ring", "Little"][i]
		var curl := 1.0 - absf(float(i) - 2.0) * 0.085
		if kind == "tap" and i == 0:
			curl = lerpf(curl, .04, trigger_phase)
		if kind == "long_grasp" and i == 0:
			curl = lerpf(curl, 0.16, trigger_phase)
		if kind == "pistol" and i == 0:
			# Keep index indexed along the frame until it presses and releases.
			curl = 0.16 + 0.42 * (1.0 - smoothstep(0.10, 0.53, trigger_phase))
		var bone := side + "_" + finger
		_angles(bone + "1", Vector3(0.0, 0.0, bend_sign * primary * curl))
		_angles(bone + "2", Vector3(0.0, 0.0, bend_sign * middle * curl))
		_angles(bone + "3", Vector3(0.0, 0.0, bend_sign * tips * curl))
	var thumb_start := 0.17 if not kind.is_empty() else 0.0
	if kind in ["long_grasp", "long_support"]:
		thumb_start *= trigger_phase
	_angles(side + "_Thumb1", Vector3(thumb_start, bend_sign * thumb * 0.30, bend_sign * thumb * 0.31))
	_angles(side + "_Thumb2", Vector3(0.0, bend_sign * -thumb, bend_sign * thumb * 0.35))
	_angles(side + "_Thumb3", Vector3(0.0, bend_sign * -thumb * 0.67, 0.0))


func _sample_locomotion(phase: float) -> void:
	var walk: Array = UAL.CLIPS["Walk"]["frames"]
	var sprint: Array = UAL.CLIPS["Run"]["frames"]
	var crouch: Array = UAL.CLIPS["Crouch_Walk"]["frames"]
	var cycle := fposmod(phase, 1.0) * float(walk.size())
	var i := int(floor(cycle))
	var j := (i + 1) % walk.size()
	var blend := cycle - float(i)
	# Align heel strikes, not the source clips' frontmost leg poses.
	# Sprint is still airborne at sample zero and lands eight samples later.
	var run_i := (i + 8) % sprint.size()
	var run_j := (run_i + 1) % sprint.size()
	for k in _locomotion.size():
		var w := lerpf(float(walk[i][k]), float(walk[j][k]), blend)
		var r := lerpf(float(sprint[run_i][k]), float(sprint[run_j][k]), blend)
		var c := lerpf(float(crouch[i][k]), float(crouch[j][k]), blend)
		_locomotion[k] = lerpf(lerpf(w, r, _walk_mix), c, _crouch_mix)


func _track_vec(start: int) -> Vector3:
	return Vector3(_locomotion[start], _locomotion[start + 1], _locomotion[start + 2]).normalized()


func _plant_leg(side: String, start: int) -> void:
	var thigh := side + "_UpperLeg"
	var shin := side + "_LowerLeg"
	var foot: String = side + "_Foot"
	var thigh_i := int(_indices.get(thigh, -1))
	var shin_i := int(_indices.get(shin, -1))
	var foot_i := int(_indices.get(foot, -1))
	if min(thigh_i, shin_i, foot_i) < 0:
		return
	var rest_foot: Transform3D = _foot_rest[foot_i]
	var lift := maxf(0.0, float(_locomotion[start + 1]) - 0.014)
	var reach := lerpf(0.94, 0.78, _walk_mix)
	var offset := Vector3(clampf(_locomotion[start], -0.075, 0.075),
		clampf(lift, 0.0, lerpf(0.19, 0.32, _walk_mix)), _locomotion[start + 2] * reach)
	offset.z *= _stride_scale
	offset.y *= lerpf(.50, 1.0, _stride_scale)
	var ankle := rest_foot.origin + offset * _move_weight
	var hip := _skeleton.get_bone_global_pose(thigh_i).origin
	# Lock the short contact section in world XZ, released gradually during
	# the source swing or if physical movement outruns the reachable footprint.
	var phase := fposmod(_gait / PI + (1.0 if side == "R" else 0.0), 2.0)
	var walking := _grounded_pose and not _stance_crouch and _move_weight > .5
	var support := phase < lerpf(.83, .26, _walk_mix)
	if _move_weight > .5 and (support if walking else lift < .031):
		if not _sole_contact.has(side):
			_sole_contact[side] = _skeleton.to_global(ankle)
		_contact_weight[side] = 1.0 if walking else lerpf(float(_contact_weight.get(side, 0.0)), 1.0, _blend)
	else:
		_contact_weight[side] = lerpf(float(_contact_weight.get(side, 0.0)), 0.0, _blend)
		if _contact_weight[side] < 0.04:
			_sole_contact.erase(side)
	if _sole_contact.has(side):
		var locked := _skeleton.to_local(_sole_contact[side] as Vector3)
		var separation := Vector2(locked.x - hip.x, locked.z - hip.z).length()
		var factor := float(_contact_weight[side]) * _stride_scale * (1.0 - smoothstep(0.26, 0.45, separation))
		# At walking speed the capsule outpaces the authored step. Let the
		# heel roll off a bounded trailing arc instead of snapping forward
		# when the world anchor passes the reach limit.
		if walking and locked.z < hip.z and support:
			var tail := hip.z - locked.z
			var behind := minf(.23, tail) + .08 * (1.0 - exp(-maxf(tail - .23, 0.0) / .08))
			var release := smoothstep(.38, .86, phase)
			var straight := 1.0 - smoothstep(.08, .32, absf(locked.x - hip.x))
			var carry := (1.0 - _walk_mix) * straight * _stride_scale
			locked.z = lerpf(locked.z, hip.z - behind, carry)
			factor = lerpf(factor, 1.0 - release, carry)
		ankle.x = lerpf(ankle.x, locked.x, factor)
		ankle.z = lerpf(ankle.z, locked.z, factor)
	var pitch := clampf(_locomotion[start + 3], -.54, .70) * _move_weight * _stride_scale
	var prior := _blend
	if walking:
		# Roll from heel to toe, accounting for the shoe's asymmetric sole.
		var swivel := Basis(Vector3.RIGHT, pitch)
		var toe := swivel * Vector3(0, -.0931, .1505)
		var heel := swivel * Vector3(0, -.091, -.0451)
		var ground := -minf(heel.y, toe.y)
		ankle.y = maxf(ankle.y, ground)
		# Filtering each joint independently makes the shin chase a moving
		# thigh. Trust the constrained solution most during weight transfer.
		var plant := 1.0 - smoothstep(.22, .58, phase)
		_blend = lerpf(_blend, 1.0, (.36 + .64 * plant) * smoothstep(.5,.9,_move_weight))
	if is_instance_valid(flight) and _stairs > .001:
		var span: Vector4 = flight.get_meta("flight")
		var depth := (span.y-span.x)/span.w
		var swing := smoothstep(.52,1.98,phase)
		var signed_distance := lerpf(.24,-.27,clampf(phase,0,1)) + .51*swing
		ankle.z = lerpf(ankle.z,rest_foot.origin.z+signed_distance*_move_weight,_stairs)
		var local := flight.to_local(_skeleton.to_global(ankle))
		var tread := (local.z-span.x)/depth
		var top := clampf(floorf(tread)+.5,0.0,span.w)*span.z/span.w
		var rise := flight.to_global(Vector3(local.x,top,local.z)).y - _skeleton.global_position.y
		var clearance := sin(PI*smoothstep(.52,2.0,phase)) * _move_weight
		ankle.y = lerpf(ankle.y,.101+clampf(rise,-.22,.25)+clearance*.165,_stairs)
		pitch = lerpf(pitch,.24*clearance,_stairs)
		_blend = lerpf(_blend,.54,_stairs)
	_solve_leg_to(side, ankle, pitch)
	_blend = prior


func _solve_leg_to(side: String, ankle: Vector3, pitch: float, yaw: float = 0.0) -> void:
	var thigh := side + "_UpperLeg"
	var shin := side + "_LowerLeg"
	var foot: String = side + "_Foot"
	var thigh_i := int(_indices.get(thigh, -1))
	var shin_i := int(_indices.get(shin, -1))
	var foot_i := int(_indices.get(foot, -1))
	if min(thigh_i, shin_i, foot_i) < 0:
		return
	var hip := _skeleton.get_bone_global_pose(thigh_i).origin
	var rest_foot: Transform3D = _foot_rest[foot_i]
	var rest_shin: Transform3D = _rests[shin_i]
	var rest_ankle: Transform3D = _rests[foot_i]
	var len_a := rest_shin.origin.length()
	var len_b := rest_ankle.origin.length()
	var ray := (ankle - hip).normalized()
	var distance := clampf(hip.distance_to(ankle), absf(len_a - len_b) + 0.002, len_a + len_b - 0.002)
	var pole := (Vector3.BACK - ray * Vector3.BACK.dot(ray)).normalized()
	var projected := (len_a * len_a - len_b * len_b + distance * distance) / (2.0 * distance)
	var bend := sqrt(maxf(0.0, len_a * len_a - projected * projected))
	var knee := hip + ray * projected + pole * bend
	_aim(thigh, shin, knee - hip)
	_aim(shin, foot, ankle - _skeleton.get_bone_global_pose(shin_i).origin)
	var toes := rest_foot.basis.orthonormalized().rotated(Vector3.RIGHT,pitch).rotated(Vector3.UP,yaw)
	_orient_bone(foot_i, toes)


func _orient_bone(i: int, global_frame: Basis) -> void:
	var par := _skeleton.get_bone_parent(i)
	var parent_basis := _skeleton.get_bone_global_pose(par).basis.orthonormalized() if par >= 0 else Basis.IDENTITY
	var q := (parent_basis.inverse() * global_frame).orthonormalized().get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(i, _skeleton.get_bone_pose_rotation(i).slerp(q, _blend))


func _leg(side: String, swing: float, crouch: float) -> void:
	var knee := maxf(0.0, -swing) * 1.1
	var pitch := -0.91 * crouch + swing
	_angles(side + "_UpperLeg", Vector3(pitch, 0.0, 0.0))
	_angles(side + "_LowerLeg", Vector3(1.74 * crouch + knee, 0.0, 0.0))
	_angles(side + "_Foot", Vector3(-0.82 * crouch - (swing + knee) * 0.70, 0.0, 0.0))

func _hips(offset_y: float, offset_x: float, offset_z: float = 0.0) -> void:
	var i := int(_indices.get("C_Hips", -1))
	if i < 0:
		return
	var rest: Transform3D = _rests[i]
	var pose := _skeleton.get_bone_pose_position(i)
	_skeleton.set_bone_pose_position(i, pose.lerp(rest.origin + Vector3(offset_x, offset_y, offset_z), _blend))

func _angles(name: String, angles: Vector3) -> void:
	var i := int(_indices.get(name, -1))
	if i < 0:
		return
	var rest: Transform3D = _rests[i]
	var target := rest.basis.orthonormalized().get_rotation_quaternion() * Quaternion.from_euler(angles)
	_skeleton.set_bone_pose_rotation(i, _skeleton.get_bone_pose_rotation(i).slerp(target, _blend))

func _aim(name: String, tip: String, desired: Vector3) -> void:
	var i := int(_indices.get(name, -1))
	var tip_i := int(_indices.get(tip, -1))
	if i < 0 or tip_i < 0:
		return
	var rest: Transform3D = _rests[i]
	var tip_rest: Transform3D = _rests[tip_i]
	var par := _skeleton.get_bone_parent(i)
	var rest_dir := (rest.basis * tip_rest.origin).normalized()
	var inv_parent := _skeleton.get_bone_global_pose(par).basis.inverse() if par >= 0 else Basis.IDENTITY
	var target_dir := (inv_parent * desired).normalized()
	var align := Quaternion(rest_dir, target_dir)
	var target := (align * rest.basis.orthonormalized().get_rotation_quaternion()).normalized()
	_skeleton.set_bone_pose_rotation(i, _skeleton.get_bone_pose_rotation(i).slerp(target, _blend))

