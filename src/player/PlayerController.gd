class_name PlayerController
extends CharacterBody3D
## Responsive 3D protagonist controller with full cel-shaded anime character rig,
## Procedural or baked animation, BoneAttachment3D hand weapon/flashlight sockets,
## 3-mode camera compatibility, surface-aware footsteps, stealth, dodge, and combat.

signal noise_emitted(world_pos: Vector3, radius: float, awareness_delta: float, reason: String)
signal interact_prompt_changed(prompt_text: String)
signal weapon_fired(origin: Vector3, hit_pos: Vector3)
signal player_died()

const WALK_SPEED := 3.85
const RUN_SPEED := 6.35
const CROUCH_SPEED := 2.05
const DashRhythm = preload("res://src/player/DashRhythm.gd")
const RECOVERY_TIME := 2.62
const CROWBAR_MOVES := ["Attack_Melee", "Attack_Punch", "Attack_SideKick"]
const KATANA_MOVES := ["Attack_Katana_Diagonal", "Attack_Katana_Reverse", "Attack_Katana_Overhead", "Attack_Katana_Toss"]
const KatanaThrow = preload("res://src/items/KatanaThrow.gd")
const MELEE_CONTACT := 0.15
const MELEE_LOCK := 0.36
const MELEE_COOLDOWN := 0.58
const PUNCH_PLAYBACK := 1.11
const PUNCH_LOCK := 0.445
const PUNCH_COOLDOWN := 0.65
const SIDE_KICK_PLAYBACK := 1.06
const SIDE_KICK_CONTACT := 0.263
const SIDE_KICK_LOCK := 0.47
const SIDE_KICK_COOLDOWN := 0.66
const TRACKPAD_SLOT_STEP := 1.85
const MAC_TRACKPAD_SLOT_STEP := 16.0
const HOTBAR_SCROLL_REPEAT_MS := 180
const HOTBAR_SCROLL_REVERSE_MS := 85
const SNIPER_DAMAGE := 112.0
const SHOTGUN_NEAR_DAMAGE := 126.0
const SHOTGUN_EDGE_DAMAGE := 22.0
const GRAVITY := 22.0
const STANDARD_AVATAR_PATH := "res://assets/characters/standard-avatar.glb"
const StandardAvatarMotion = preload("res://src/player/StandardAvatarMotion.gd")
const AvatarGreeting = preload("res://src/player/AvatarGreeting.gd")
const FurnitureAction = preload("res://src/player/AvatarFurnitureAction.gd")
const SipProp = preload("res://src/player/AvatarSipProp.gd")
const FieldCharge = preload("res://src/items/FieldCharge.gd")
const ScopedRifle = preload("res://src/items/ScopedRifleProp.gd")
const ShotgunAccent = preload("res://src/player/ShotgunAccent.gd")
const PlayerAcoustics = preload("res://src/audio/PlayerAcoustics.gd")
const AvatarGrip = preload("res://src/player/StandardAvatarGrip.gd")
const STANDARD_AVATAR_CEL = preload("res://src/player/StandardAvatarCel.gdshader")

var camera_rig: CameraRig
var swim_controller
var current_surface: String = "asphalt"
var is_crouching: bool = false
var is_dead: bool = false
var is_dodging: bool = false
var is_invulnerable: bool = false
var action_lock_timer: float = 0.0
var dodge_timer: float = 0.0
var dodge_dir: Vector3 = Vector3.ZERO
var _dash_hit_fired := false
var _dash_plant_fired := false
var _dash_heel_fired := false
var _dash_blocked := false
var _dash_entry_speed := 4.4
var _dash_forward_clearance := 1.0
var _sprint_charge := 0.0
var _shift_last := false
var _recovery_window := 0.0
var _recovery_timer := 0.0
var attack_cooldown: float = 0.0
var _crowbar_move := 0
var _hotbar_pan_y := 0.0
var _hotbar_last_scroll_ms := -1000
var _hotbar_last_scroll_source := 0
var _hotbar_last_switch_ms := -1000
var _hotbar_last_switch_direction := 0
var _katana_move := 0
var _katana_throw: KatanaThrow
var _melee_followup_left := -1.0
var _melee_contact_left := -1.0
var _melee_facing := Vector3.FORWARD
var adrenaline_timer: float = 0.0
# One physics clock for both shoes, hearing and first-person suspension.
# Zero = left strike, one = right strike. Retain partial travel across taps.
var _step_phase := 1.83
var _flight: Node3D

func _find_flight() -> Node3D:
	if not is_on_floor():
		return null
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().y > .5:
			return _on_flight(hit.get_collider() as Node3D)
	# Downhill, floor snap can maintain support with zero slide contacts.
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * .24,
		global_position - Vector3.UP * .38, 1, [get_rid()])
	var support := get_world_3d().direct_space_state.intersect_ray(ray)
	return _on_flight(support.get("collider") as Node3D)


func _on_flight(floor_node: Node3D) -> Node3D:
	if floor_node and floor_node.has_meta("flight"):
		var span: Vector4 = floor_node.get_meta("flight")
		var z := floor_node.to_local(global_position).z
		if z >= span.x - .16 and z <= span.y + .16:
			return floor_node
	return null

var _turn_anim_timer: float = 0.0
var _last_yaw: float = 0.0

var _visual_root: Node3D
var _char_instance: Node3D
var _anim_player: AnimationPlayer
var _standard_motion: StandardAvatarMotion
var _avatar_greeting: AvatarGreeting
var _furniture := FurnitureAction.new()
var _furniture_bottle: Node3D
var _queued_seat := false
var _skeleton: Skeleton3D
var _head_meshes: Array[MeshInstance3D] = []
var _right_hand_attach: BoneAttachment3D
var _left_hand_attach: BoneAttachment3D
var _sprint_light_socket: Node3D
var _light_meshes: Array[MeshInstance3D] = []
var _visual_is_fp := false
var _crowbar_node: Node3D
var _crowbar_belt: BoneAttachment3D
var _crowbar_transfer: Tween
var _pistol_node: Node3D
var _revolver_node: Node3D
var _katana_node: Node3D
var _melee_amount := 34.0
var _rifle_node: Node3D
const ARCADE_RELICS = preload("res://src/items/ArcadeRelics.gd")
var _night_laser_node: Node3D
var _shotgun_node: Node3D
var _long_prop_mount: Node3D
var _shotgun_visual_points: Dictionary = {}
var _rifle_flash: OmniLight3D
var _charge: Node3D
var _held_charge: Node3D
var _grenade: Node3D
var _held_grenade: Node3D
var _rifle_mouse_captured := false
var _flashlight_node: Node3D
var _flashlight_spot: SpotLight3D
var _muzzle_light: OmniLight3D
var _collider: CollisionShape3D
var _current_anim: String = ""
var _nearest_interactable: Node = null
var _hit_flash_timer: float = 0.0
var _acoustics: PlayerAcoustics


func _ready() -> void:
	collision_layer = 2 # Player layer
	collision_mask = 1 | 4 | (1 << 5) # World, enemies, sealed street perimeter
	add_to_group("player")

	_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.52
	_collider.shape = cap
	_collider.position = Vector3(0.0, 0.76, 0.0)
	add_child(_collider)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_load_protagonist_model()
	if _right_hand_attach != null:
		_furniture_bottle = SipProp.make()
		_right_hand_attach.add_child(_furniture_bottle)
		_furniture_bottle.hide()
	_setup_flashlight_and_muzzle()
	_acoustics = PlayerAcoustics.new()
	_acoustics.name = "PlayerAcoustics"
	_acoustics.bind(self)
	add_child(_acoustics)
	GameState.floor_changed.connect(func(_number: int, _theme: String): _acoustics.reset())
	_katana_throw = KatanaThrow.new()
	_katana_throw.name = "KatanaAction"
	_katana_throw.bind(self, _katana_node)
	add_child(_katana_throw)
	_charge = _make_field_throwable("FieldCharge", false)
	_grenade = _make_field_throwable("TimedGrenade", true)
	GameState.floor_changed.connect(_on_dash_floor_change)
	GameState.floor_changed.connect(_reset_melee_on_floor)
	if _standard_motion != null:
		_avatar_greeting = AvatarGreeting.new()
		_avatar_greeting.name = "AvatarGreeting"
		_avatar_greeting.bind(self, _standard_motion)
		add_child(_avatar_greeting)


func _load_protagonist_model() -> void:
	if _load_standard_avatar():
		return
	var res_path := "res://assets/characters/protagonist.glb"
	if ResourceLoader.exists(res_path):
		var scene: PackedScene = load(res_path)
		if scene:
			_char_instance = scene.instantiate()
			_visual_root.add_child(_char_instance)
			# glTF exports Seed-san facing +Z; rotate 180 deg so visual forward aligns with Godot -Z!
			_char_instance.rotation.y = PI
			CelMaterialFactory.apply_cel_to_imported_tree(_char_instance, true, 0.0042, Color(0.50, 0.42, 0.47))
			_anim_player = _find_node_by_type(_char_instance, AnimationPlayer)
			_skeleton = _find_node_by_type(_char_instance, Skeleton3D)
			_collect_head_meshes(_char_instance)
			_setup_hand_sockets()
			_play_anim("Idle", 0.0, true)



func _load_standard_avatar() -> bool:
	if not ResourceLoader.exists(STANDARD_AVATAR_PATH):
		return false
	var scene := load(STANDARD_AVATAR_PATH) as PackedScene
	if scene == null:
		return false
	var model := scene.instantiate() as Node3D
	var rig := _find_node_by_type(model, Skeleton3D) as Skeleton3D
	if rig == null or rig.find_bone("J_Bip_C_Hips") < 0:
		model.free()
		return false
	_char_instance = model
	_skeleton = rig
	_visual_root.add_child(_char_instance)
	# VRoid's avatar faces +Z; game movement and combat face -Z.
	_char_instance.rotation.y = PI
	_apply_standard_cel(_char_instance)
	_standard_motion = StandardAvatarMotion.new()
	_standard_motion.name = "AvatarMotion"
	_standard_motion.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_standard_motion)
	_standard_motion.configure(_char_instance, _skeleton)
	var contact := preload("res://src/rendering/SoleOcclusion.gd").new()
	add_child(contact)
	contact.bind(self, _skeleton)
	_setup_hand_sockets()
	_play_anim("Idle", 0.0, true)
	return true


func _apply_standard_cel(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi := node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			var source := mi.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var cel := ShaderMaterial.new()
			cel.shader = STANDARD_AVATAR_CEL
			cel.set_shader_parameter("albedo_color", source.albedo_color)
			cel.set_shader_parameter("albedo_texture", source.albedo_texture)
			cel.set_shader_parameter("alpha_cutoff", source.alpha_scissor_threshold)
			cel.set_shader_parameter("shadow_tint", Color(0.47, 0.43, 0.48))
			cel.set_shader_parameter("is_face_material", "face" in mi.name.to_lower())
			cel.set_shader_parameter("paper_grain", 0.009)
			mi.set_surface_override_material(surface, cel)
	for child in node.get_children():
		_apply_standard_cel(child)


func _find_node_by_type(node: Node, type_class) -> Node:
	if is_instance_of(node, type_class):
		return node
	for c in node.get_children():
		var found := _find_node_by_type(c, type_class)
		if found != null:
			return found
	return null


func _collect_head_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var n := node.name.to_lower()
		if "head" in n or "hair" in n or "glasses" in n or "ponytail" in n or "torus" in n:
			_head_meshes.append(node)
	for c in node.get_children():
		_collect_head_meshes(c)


func _setup_hand_sockets() -> void:
	if _skeleton == null:
		return
	var r_name := "J_Bip_R_Hand" if _standard_motion != null else "hand.R"
	var r_idx := _skeleton.find_bone(r_name)
	if r_idx >= 0:
		_right_hand_attach = BoneAttachment3D.new()
		_right_hand_attach.name = "RightHandSocket"
		_right_hand_attach.bone_name = r_name
		_skeleton.add_child(_right_hand_attach)

		_crowbar_node = _load_prop("res://assets/models/props/crowbar.glb")
		if _crowbar_node:
			_crowbar_node.position = Vector3(0.0, 0.04, 0.0)
			_crowbar_node.rotation_degrees = Vector3(78, 0, -10)
			if _standard_motion != null:
				_crowbar_node.transform = AvatarGrip.mount("crowbar")
			_right_hand_attach.add_child(_crowbar_node)
			if _standard_motion != null and _skeleton.find_bone("J_Bip_C_Hips") >= 0:
				_crowbar_belt = BoneAttachment3D.new()
				_crowbar_belt.name = "CrowbarBeltSocket"
				_crowbar_belt.bone_name = "J_Bip_C_Hips"
				_skeleton.add_child(_crowbar_belt)

		_pistol_node = _load_prop("res://assets/models/props/service_pistol.glb")
		if _pistol_node:
			_pistol_node.position = Vector3(0.0, 0.04, 0.02)
			_pistol_node.rotation_degrees = Vector3(82, 180, 0)
			if _standard_motion != null:
				_pistol_node.transform = AvatarGrip.mount("pistol")
			_pistol_node.visible = false
			_right_hand_attach.add_child(_pistol_node)
		var props_path := "res://src/items/ArmouryProps.gd"
		if ResourceLoader.exists(props_path):
			var arsenal = load(props_path)
			_revolver_node = arsenal.model("revolver")
			_katana_node = arsenal.model("katana")
			if _revolver_node != null:
				_revolver_node.transform = AvatarGrip.mount("pistol")
				_revolver_node.hide()
				_right_hand_attach.add_child(_revolver_node)
			if _katana_node != null:
				_katana_node.transform = AvatarGrip.mount("katana")
				_katana_node.hide()
				_right_hand_attach.add_child(_katana_node)
		_rifle_node = ScopedRifle.create()
		_rifle_node.name = "ScopedRifle"
		_rifle_node.hide()
		if _standard_motion != null:
			_long_prop_mount = Node3D.new()
			_long_prop_mount.name = "LongPropVisualSocket"
			_skeleton.add_child(_long_prop_mount)
			_long_prop_mount.add_child(_rifle_node)
			_standard_motion.bind_long_prop_visual(_long_prop_mount)
		else:
			_rifle_node.transform = AvatarGrip.mount("scoped_rifle")
			_right_hand_attach.add_child(_rifle_node)
		if ResourceLoader.exists(props_path):
			var prop_factory = load(props_path)
			_shotgun_node = prop_factory.model("shotgun")
			if _shotgun_node != null:
				_shotgun_visual_points = prop_factory.pose_points("shotgun")
				_shotgun_node.hide()
				if _long_prop_mount != null:
					_long_prop_mount.add_child(_shotgun_node)
				else:
					_shotgun_node.transform = AvatarGrip.mount("shotgun")
					_right_hand_attach.add_child(_shotgun_node)
		_night_laser_node=ARCADE_RELICS.laser()
		_night_laser_node.transform=AvatarGrip.mount("pistol")
		_night_laser_node.hide()
		_right_hand_attach.add_child(_night_laser_node)
		_held_charge = FieldCharge.model()
		_held_charge.scale = Vector3.ONE * 0.80
		_held_charge.position = Vector3(0.0, 0.015, 0.058)
		_held_charge.hide()
		_right_hand_attach.add_child(_held_charge)
		_held_grenade = FieldCharge.model(true)
		_held_grenade.scale = Vector3.ONE * 0.80
		_held_grenade.position = Vector3(0.0, 0.010, 0.053)
		_held_grenade.hide()
		_right_hand_attach.add_child(_held_grenade)

	var l_name := "J_Bip_L_Hand" if _standard_motion != null else "hand.L"
	var l_idx := _skeleton.find_bone(l_name)
	if l_idx >= 0:
		_left_hand_attach = BoneAttachment3D.new()
		_left_hand_attach.name = "LeftHandSocket"
		_left_hand_attach.bone_name = l_name
		_skeleton.add_child(_left_hand_attach)
		_flashlight_node = _load_prop("res://assets/models/props/flashlight.glb")
		if _flashlight_node:
			_flashlight_node.position = Vector3(0.0, 0.05, 0.0)
			_flashlight_node.rotation_degrees = Vector3(75, 0, 0)
			if _standard_motion != null:
				_flashlight_node.transform = AvatarGrip.mount("flashlight")
			_left_hand_attach.add_child(_flashlight_node)
			if _standard_motion != null:
				_sprint_light_socket = Node3D.new()
				_sprint_light_socket.name = "SprintLightClip"
				_sprint_light_socket.position = Vector3(-0.08, 1.18, -0.11)
				for visual in _flashlight_node.find_children("*", "MeshInstance3D", true, false):
					_light_meshes.append(visual)
				_visual_root.add_child(_sprint_light_socket)
				_standard_motion.sprint_support_changed.connect(_mount_sprint_flashlight)

	update_equipped_visuals()


func _mount_sprint_flashlight(two_handed: bool) -> void:
	# Keep the same spotlight and battery behavior while the left hand braces.
	if not is_instance_valid(_flashlight_node) or not is_instance_valid(_sprint_light_socket):
		return
	var socket: Node3D = _sprint_light_socket if two_handed else _left_hand_attach
	if _flashlight_node.get_parent() != socket:
		_flashlight_node.reparent(socket, false)
	if two_handed:
		_set_sprint_light_direction(_torch_world_forward())
	else:
		_flashlight_node.transform = AvatarGrip.mount("flashlight")
	_sync_flashlight_meshes()


func _set_sprint_light_direction(direction: Vector3) -> void:
	var chest := _skeleton.find_bone("J_Bip_C_Chest")
	if chest >= 0:
		var chest_pos := _skeleton.get_bone_global_pose(chest).origin
		_sprint_light_socket.global_position = _skeleton.to_global(chest_pos + Vector3(0.075, -0.035, 0.107))
	var local := _sprint_light_socket.global_basis.inverse() * direction
	_flashlight_node.transform = Transform3D(AvatarGrip.orientation(local, Vector3.UP).scaled(Vector3.ONE * 0.82), Vector3.ZERO)


func _sync_flashlight_meshes() -> void:
	var hidden := _visual_is_fp and _flashlight_node.get_parent() == _sprint_light_socket
	for visual in _light_meshes:
		visual.visible = not hidden


func _load_prop(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path)
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	CelMaterialFactory.apply_cel_to_imported_tree(inst, true, 0.003, Color(0.35, 0.35, 0.40))
	return inst


func _setup_flashlight_and_muzzle() -> void:
	_flashlight_spot = SpotLight3D.new()
	_flashlight_spot.name = "PlayerFlashlight"
	_flashlight_spot.position = Vector3(0.0, 1.28, -0.22)
	_flashlight_spot.light_color = Color(1.0, 0.94, 0.80)
	_flashlight_spot.light_energy = 4.2
	_flashlight_spot.spot_range = 24.0
	_flashlight_spot.spot_angle = 36.0
	_flashlight_spot.spot_attenuation = 1.25
	_flashlight_spot.shadow_enabled = true
	_flashlight_spot.visible = false
	if _standard_motion != null and _flashlight_node != null:
		# Flashlight asset lens is at local +Z, while a Godot spotlight
		# points down local -Z; the origin and cone follow the actual lens.
		_flashlight_spot.position = Vector3(0.0, 0.0, 0.161)
		_flashlight_spot.rotation.y = PI
		_flashlight_node.add_child(_flashlight_spot)
	else:
		add_child(_flashlight_spot)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.position = Vector3(0.18, 1.22, -0.55)
	_muzzle_light.light_color = Color(1.0, 0.80, 0.45)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 7.0
	if _standard_motion != null and _pistol_node != null:
		_muzzle_light.position = Vector3(0.0, 0.066, 0.179)
		_pistol_node.add_child(_muzzle_light)
	else:
		add_child(_muzzle_light)

	if _rifle_node != null:
		_rifle_flash = OmniLight3D.new()
		_rifle_flash.position = ScopedRifle.MUZZLE
		_rifle_flash.light_color = Color(1.0, 0.77, 0.45)
		_rifle_flash.light_energy = 0.0
		_rifle_flash.omni_range = 8.0
		_rifle_node.add_child(_rifle_flash)


func set_first_person_visibility(is_fp: bool) -> void:
	_visual_is_fp = is_fp
	if _flashlight_node != null and _sprint_light_socket != null:
		_sync_flashlight_meshes()
	if _standard_motion != null:
		_standard_motion.set_first_person(is_fp)
	for mi in _head_meshes:
		if is_instance_valid(mi):
			mi.visible = not is_fp


func _sync_swim_gear_visuals(eq_id: String) -> void:
	# A visual-only stow: the original hotbar slot, inventory and ammo persist.
	# The independent torch spotlight remains usable from its chest clip.
	var submerged: bool = swim_controller != null and swim_controller.swimming
	var manual_wave := is_instance_valid(_avatar_greeting) and _avatar_greeting.manual_active()
	var hold_id := "" if submerged or _furniture.active() or (manual_wave and AvatarGrip.is_long_prop(eq_id)) else eq_id
	var worn_id := GameState.get_heavy_weapon_id()
	_sync_long_prop_visual(worn_id, hold_id, submerged or is_dead or _furniture.active())
	if _standard_motion != null and _standard_motion.long_prop_occupies_hands() and not AvatarGrip.is_long_prop(hold_id):
		# Alternate handheld props wait only on the reversible presentation
		# transfer, without touching the slot or its inventory.
		hold_id = ""
	if _standard_motion != null:
		_standard_motion.set_equipment({"revolver":"pistol","katana":"crowbar","night_laser":"pistol"}.get(hold_id,hold_id), GameState.flashlight_on)
	if _revolver_node:
		_revolver_node.visible = hold_id == "revolver"
	if _katana_node:
		_katana_node.visible = hold_id == "katana" and (not is_instance_valid(_katana_throw) or not _katana_throw.away())
	if _crowbar_node:
		var punching: bool = hold_id == "crowbar" and _standard_motion != null and _standard_motion.get("_state") == "Attack_Punch"
		_sync_crowbar_belt(punching, hold_id == "crowbar")
		_crowbar_node.visible = hold_id == "crowbar" and not (_visual_is_fp and punching)
	if _pistol_node:
		_pistol_node.visible = hold_id == "pistol"
	if _night_laser_node:
		_night_laser_node.visible=hold_id=="night_laser"
	if _held_charge:
		_held_charge.visible = hold_id == "c4" and GameState.get_item_count("c4") > 0
	if _held_grenade:
		_held_grenade.visible = hold_id == "grenade" and GameState.get_item_count("grenade") > 0


func _sync_crowbar_belt(clip_to_belt: bool, shown: bool) -> void:
	if _crowbar_belt == null or _right_hand_attach == null:
		return
	var desired := _crowbar_belt if clip_to_belt else _right_hand_attach
	if _crowbar_node.get_parent() == desired:
		return
	if _crowbar_transfer != null and _crowbar_transfer.is_valid():
		_crowbar_transfer.kill()
	_crowbar_node.reparent(desired, true)
	var target := AvatarGrip.mount("crowbar")
	if clip_to_belt:
		# Right belt loop; the hook is external and the shaft follows the
		# skirt's seam away from both knees and the hand completing the combo.
		var along := Vector3(0.03, -0.97, -0.23).normalized()
		var across := Vector3.LEFT
		var side := along.cross(across).normalized()
		var m := Basis(side, along, side.cross(along)).scaled(Vector3.ONE * 0.68)
		var hook := Vector3(-0.156, 0.008, 0.018)
		target = Transform3D(m, hook - m * AvatarGrip.CROWBAR_TAIL)
	if not shown:
		_crowbar_node.transform = target
		return
	_crowbar_transfer = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_crowbar_transfer.tween_property(_crowbar_node, "transform", target, 0.075 if clip_to_belt else 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _sync_long_prop_visual(owned: String, active: String, stow_now: bool) -> void:
	if _standard_motion != null:
		var points := _shotgun_visual_points if owned == "shotgun" else {}
		_standard_motion.set_long_prop_target(owned, active == owned, stow_now, points)
	var display := owned if _standard_motion != null else active
	if _rifle_node != null:
		_rifle_node.visible = display == "scoped_rifle"
	if _shotgun_node != null:
		_shotgun_node.visible = display == "shotgun"


func long_prop_visual_ready() -> bool:
	return _standard_motion == null or _standard_motion.long_prop_visual_ready()


func get_long_prop_visual() -> Node3D:
	return _shotgun_node if GameState.get_heavy_weapon_id() == "shotgun" else _rifle_node


func update_equipped_visuals() -> void:
	var eq_id := get_equipped_item_id()
	_sync_swim_gear_visuals(eq_id)
	if eq_id != "scoped_rifle":
		cancel_rifle_scope()
	if _standard_motion != null and _flashlight_node:
		_flashlight_node.visible = GameState.flashlight_on


func get_equipped_item_id() -> String:
	var slot := clampi(GameState.equipped_slot, 0, GameState.hotbar_ids.size() - 1)
	return GameState.hotbar_ids[slot]


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity.x = lerp(velocity.x, 0.0, delta * 6.0)
		velocity.z = lerp(velocity.z, 0.0, delta * 6.0)
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		move_and_slide()
		if camera_rig:
			camera_rig.update_camera(delta, 0.0, true)
		return

	if swim_controller != null and swim_controller.step(self, delta):
		if _furniture.active():
			_finish_furniture(false)
		_queued_seat = false
		_acoustics.mute_breath()
		_melee_contact_left = -1.0
		_melee_followup_left = -1.0
		_katana_throw.interrupt()
		return
	if str(GameState.hotbar_ids[0]) != "katana" and _katana_throw.pending_or_away():
		_katana_throw.reset()
	_katana_throw.tick(delta)

	attack_cooldown = max(0.0, attack_cooldown - delta)
	action_lock_timer = max(0.0, action_lock_timer - delta)
	_tick_melee_contact(delta)
	adrenaline_timer = max(0.0, adrenaline_timer - delta)
	_turn_anim_timer = max(0.0, _turn_anim_timer - delta)
	if _queued_seat:
		_queued_seat = false
		if not _furniture.active() and is_on_floor() and not is_crouching and not is_dodging and action_lock_timer <= 0.0 and _standard_motion != null:
			if _furniture.try_sit(self):
				_begin_furniture()
	if _furniture.active():
		_update_furniture(delta)
		return
	if _muzzle_light.light_energy > 0.01:
		_muzzle_light.light_energy = max(0.0, _muzzle_light.light_energy - delta * 28.0)

	if is_instance_valid(_rifle_flash):
		_rifle_flash.light_energy = move_toward(_rifle_flash.light_energy, 0.0, delta * 38.0)
	if is_dodging:
		cancel_rifle_scope()

	# Movement input relative to active camera mode
	var in_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_basis := camera_rig.get_move_basis() if camera_rig else Basis.IDENTITY
	var wish_dir := (move_basis * Vector3(in_vec.x, 0.0, in_vec.y))
	wish_dir.y = 0.0
	if wish_dir.length() > 0.001:
		wish_dir = wish_dir.normalized()

	# Toggle crouch
	if Input.is_action_just_pressed("crouch") and not is_dodging:
		is_crouching = not is_crouching
		var cap := _collider.shape as CapsuleShape3D
		if cap:
			cap.height = 1.08 if is_crouching else 1.52
			_collider.position.y = 0.54 if is_crouching else 0.76

	# Swim owns Space while submerged. On dry ground, movement input
	# requests a slide; a settled player gets a quiet social gesture.
	if Input.is_action_just_pressed("dodge") and is_on_floor() and not is_crouching and not is_dodging and action_lock_timer <= 0.0:
		var travel := Vector3(velocity.x, 0.0, velocity.z)
		if wish_dir.length_squared() > 0.01 or travel.length_squared() > 0.24 * 0.24:
			var direction := wish_dir if wish_dir.length_squared() > 0.01 else travel.normalized()
			if _standard_motion != null and _furniture.try_vault(self, direction, travel.length()):
				_begin_furniture()
				_update_furniture(delta)
				return
			if not _furniture.vault_obstructed and GameState.stamina >= 22.0:
				_begin_slide(direction)
		elif is_instance_valid(_avatar_greeting):
			_recovery_timer = 0.0
			_recovery_window = 0.0
			_avatar_greeting.request_manual()

	# Horizontal velocity calculation
	var shift_held := Input.is_action_pressed("sprint") or Input.is_physical_key_pressed(KEY_SHIFT)
	var sprinting := shift_held and not is_crouching and wish_dir.length() > 0.1 and GameState.stamina > 3.0
	var speed_mult := 1.24 if adrenaline_timer > 0.0 else 1.0
	if is_dodging:
		_update_dash_chain(delta, speed_mult, 0 if wish_dir.length_squared() < 0.02 else (2 if sprinting else 1))
	elif action_lock_timer > 0.0:
		velocity.x = lerp(velocity.x, 0.0, delta * 9.0)
		velocity.z = lerp(velocity.z, 0.0, delta * 9.0)
	else:
		var target_speed := (CROUCH_SPEED if is_crouching else (RUN_SPEED if sprinting else WALK_SPEED)) * speed_mult
		if is_instance_valid(_flight):
			target_speed = minf(target_speed, 3.15 if sprinting else (1.35 if is_crouching else 2.32))
		velocity.x = lerp(velocity.x, wish_dir.x * target_speed, 1.0 - exp(-12.0 * delta))
		velocity.z = lerp(velocity.z, wish_dir.z * target_speed, 1.0 - exp(-12.0 * delta))

		if sprinting:
			GameState.stamina = max(0.0, GameState.stamina - 21.0 * delta)
			GameState.emit_signal("stats_changed")
		elif GameState.stamina < GameState.max_stamina:
			var regen := 16.0 if wish_dir.length() < 0.1 else 9.5
			GameState.stamina = min(GameState.max_stamina, GameState.stamina + regen * delta)
			GameState.emit_signal("stats_changed")

	# Gravity
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.1

	var dash_from := global_position
	move_and_slide()
	if is_dodging:
		_tick_slide_contacts(dash_from)

	# Smooth character orientation
	_flight = _find_flight()
	if _standard_motion:
		_standard_motion.flight = _flight
	var world_motion := get_real_velocity()
	var horiz_speed := Vector2(world_motion.x, world_motion.z).length()
	_update_sprint_recovery(delta, shift_held, sprinting, wish_dir.length_squared() > 0.01, horiz_speed)
	if camera_rig and camera_rig.current_mode == CameraRig.Mode.FIRST_PERSON:
		_visual_root.rotation.y = camera_rig.yaw
	elif horiz_speed > 0.25 and not is_dodging:
		var target_rot := atan2(-world_motion.x, -world_motion.z)
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_rot, 1.0 - exp(-12.0 * delta))
	elif is_dodging and dodge_dir.length() > 0.1:
		var heading := atan2(-dodge_dir.x, -dodge_dir.z)
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, heading, 1.0 - exp(-delta * 21.0))

	# Detect subtle turning in place for Turn_L / Turn_R animation polish
	var yaw_delta := angle_difference(_last_yaw, _visual_root.rotation.y)
	_last_yaw = _visual_root.rotation.y
	# Commit the new body heading before mounting the handheld light.
	_update_flashlight(delta)

	# Update grounded locomotion animations & footsteps
	if _standard_motion != null:
		_standard_motion.set_crouching(is_crouching)
	if not is_dodging and action_lock_timer <= 0.0:
		if sprinting and horiz_speed > 0.75:
			_play_anim("Run", 0.12, true, clamp(horiz_speed / RUN_SPEED, 0.85, 1.30))
		elif horiz_speed > 0.35:
			if is_crouching:
				_play_anim("Crouch_Walk", 0.14, true, clamp(horiz_speed / 2.0, 0.8, 1.3))
			else:
				_play_anim("Walk", 0.14, true, clamp(horiz_speed / 3.4, 0.75, 1.35))
		else:
			if is_crouching:
				_play_anim("Crouch_Idle", 0.18, true)
			elif abs(yaw_delta) > 0.045 and _turn_anim_timer <= 0.0:
				_turn_anim_timer = 0.25
				_play_anim("Turn_L" if yaw_delta > 0.0 else "Turn_R", 0.10, false, 1.2)
			elif _turn_anim_timer <= 0.0:
				_play_anim("Catch_Breath" if _recovery_timer > 0.0 else "Idle", 0.20, true)

	var breath_pose: float = _standard_motion.recovery_audio_phase() if _standard_motion != null else (-1.0 if _recovery_timer <= 0.0 else 1.0 - _recovery_timer / RECOVERY_TIME)
	var moving_run := sprinting and is_on_floor() and horiz_speed > 2.85 and not is_dodging and action_lock_timer <= 0.0
	_acoustics.update_breath(delta, moving_run, breath_pose)
	_update_footsteps(delta, horiz_speed, sprinting)
	_update_nearest_interactable()

	if camera_rig:
		var glide := DashRhythm.crouch_amount(_slide_phase()) if is_dodging else 0.0
		camera_rig.update_camera(delta, horiz_speed * (1.0 - glide * 0.90), is_crouching, _step_phase if is_on_floor() and not is_dodging else -1.0)

	if _hit_flash_timer > 0.0:
		_hit_flash_timer = max(0.0, _hit_flash_timer - delta)
		_set_hit_flash(_hit_flash_timer / 0.22)


func _body_aims_torch() -> bool:
	return camera_rig == null or camera_rig.current_mode != CameraRig.Mode.FIRST_PERSON


func _torch_world_forward() -> Vector3:
	if not _body_aims_torch():
		return camera_rig.get_aim_forward().normalized()
	return (_visual_root.global_basis * Vector3(0.0, -0.085, -1.0)).normalized()


func _update_flashlight(delta: float) -> void:
	if Input.is_action_just_pressed("flashlight_toggle"):
		if GameState.flashlight_battery > 0.5:
			GameState.flashlight_on = not GameState.flashlight_on
			AudioManager.play_sfx("ui_click", -8.0, 1.25 if GameState.flashlight_on else 0.9)
			GameState.emit_signal("stats_changed")
		else:
			GameState.flashlight_on = false
			GameState.emit_signal("message_logged", "手电筒电量耗尽 — 按 [5] 更换锂电池")

	if GameState.flashlight_on:
		GameState.flashlight_battery = max(0.0, GameState.flashlight_battery - delta * 0.9)
		if GameState.flashlight_battery <= 0.0:
			GameState.flashlight_on = false
			GameState.emit_signal("stats_changed")

	_flashlight_spot.visible = GameState.flashlight_on
	_sync_swim_gear_visuals(get_equipped_item_id())
	if _standard_motion != null:
		if _flashlight_node != null:
			_flashlight_node.visible = GameState.flashlight_on
		var direction := -_visual_root.global_basis.z
		var aim_origin := Vector3.INF
		if camera_rig and (camera_rig.current_mode != CameraRig.Mode.ISOMETRIC or _rifle_mouse_captured):
			direction = camera_rig.get_aim_forward()
			aim_origin = camera_rig.get_camera().global_position
		_standard_motion.set_world_aim(direction, aim_origin)
		_standard_motion.set_body_torch(_body_aims_torch())
		if _flashlight_node != null:
			if _flashlight_node.get_parent() == _sprint_light_socket:
				_set_sprint_light_direction(_torch_world_forward())
			return
	if _flashlight_spot.visible:
		var aim := _torch_world_forward()
		_flashlight_spot.global_position = global_position + Vector3(0.0, 1.05 if is_crouching else 1.32, 0.0)
		_flashlight_spot.look_at(_flashlight_spot.global_position + aim * 6.0, Vector3.UP)


func _update_sprint_recovery(delta: float, shift_held: bool, sprinting: bool, moving: bool, horiz_speed: float) -> void:
	var available := not is_dodging and not is_crouching and action_lock_timer <= 0.0 and is_on_floor()
	if not available:
		_sprint_charge = 0.0
		_recovery_window = 0.0
		_recovery_timer = 0.0
		_shift_last = shift_held
		return
	if sprinting and moving and horiz_speed > 2.8:
		_sprint_charge = minf(_sprint_charge + delta, 0.9)
	elif shift_held:
		_sprint_charge = maxf(0.0, _sprint_charge - delta * 1.8)
	if _shift_last and not shift_held:
		_recovery_window = 0.37 if _sprint_charge >= 0.22 else 0.0
		_sprint_charge = 0.0
	_shift_last = shift_held
	_recovery_window = maxf(0.0, _recovery_window - delta)
	_recovery_timer = 0.0 if moving else maxf(0.0, _recovery_timer - delta)
	if not shift_held and not moving and horiz_speed < 0.53 and _recovery_window > 0.0:
		_recovery_timer = RECOVERY_TIME
		_recovery_window = 0.0


func _begin_furniture() -> void:
	cancel_rifle_scope()
	if is_instance_valid(_avatar_greeting):
		_avatar_greeting.interrupt()
	_recovery_timer = 0.0
	_recovery_window = 0.0
	_sprint_charge = 0.0
	_acoustics.mute_breath()
	velocity = Vector3.ZERO
	action_lock_timer = 0.10
	_set_furniture_capsule(FurnitureAction.VAULT_HEIGHT if _furniture.mode == "vault" else FurnitureAction.SIT_HEIGHT)
	_sync_swim_gear_visuals(get_equipped_item_id())
	if _furniture.mode == "vault":
		_acoustics.step(current_surface, global_position, -8.0)


func _set_furniture_capsule(height: float) -> void:
	var cap := _collider.shape as CapsuleShape3D
	cap.height = height
	_collider.position.y = height * 0.5


func _update_furniture(dt: float) -> void:
	var before := global_position
	var pose := _furniture.advance(self, dt)
	if bool(pose.get("done", false)):
		_finish_furniture(bool(pose.get("landed", false)))
		if is_on_floor():
			velocity.y = -0.10
		move_and_slide()
		return
	var heading: Vector3 = pose.heading
	var target := atan2(-heading.x, -heading.z)
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target, 1.0 - exp(-dt * 21.0))
	_last_yaw = _visual_root.rotation.y
	_standard_motion.set_furniture_pose(pose)
	if is_instance_valid(_furniture_bottle):
		_furniture_bottle.visible = bool(pose.get("bottle", false))
	_update_flashlight(dt)
	if camera_rig:
		camera_rig.update_camera(dt, before.distance_to(global_position) * 0.12 / maxf(dt, 0.001), _furniture.mode == "seat")


func _finish_furniture(landed: bool) -> void:
	_furniture.clear(self)
	action_lock_timer = 0.0
	if _standard_motion != null:
		_standard_motion.set_furniture_pose({})
	if is_instance_valid(_furniture_bottle):
		_furniture_bottle.hide()
	_set_furniture_capsule(1.08 if is_crouching else FurnitureAction.STAND_HEIGHT)
	_sync_swim_gear_visuals(get_equipped_item_id())
	if landed:
		current_surface = _acoustics.surface_at(global_position, current_surface)
		_acoustics.step(current_surface, global_position, -7.5)
	_step_phase = 1.83


func _begin_slide(wish_dir: Vector3) -> void:
	cancel_rifle_scope()
	is_dodging = true
	is_invulnerable = true
	_dash_hit_fired = false
	_dash_plant_fired = false
	_dash_heel_fired = false
	_dash_blocked = false
	_dash_forward_clearance = 1.0
	dodge_timer = DashRhythm.DURATION
	_recovery_timer = 0.0
	_recovery_window = 0.0
	_sprint_charge = 0.0
	GameState.stamina = maxf(0.0, GameState.stamina - 22.0)
	GameState.emit_signal("stats_changed")
	var forward := -_visual_root.global_basis.z
	dodge_dir = wish_dir if wish_dir.length_squared() > 0.01 else Vector3(forward.x, 0.0, forward.z).normalized()
	_dash_entry_speed = clampf(Vector3(velocity.x, 0.0, velocity.z).dot(dodge_dir), 4.4, RUN_SPEED)
	_play_anim("Dash_Slide", 0.06, false)
	if _standard_motion != null:
		_standard_motion.set_dash_phase(0.0)
	_acoustics.step(current_surface, global_position, -7.0)


func _slide_phase() -> float:
	return clampf(1.0 - dodge_timer / DashRhythm.DURATION, 0.0, 1.0)


func _update_dash_chain(delta: float, speed_mult: float, resume: int) -> void:
	if not is_on_floor():
		_cancel_dash_chain()
		return
	# Preserve the continuous clip at a solid edge. Fast-forward gently to
	# the step-out rather than snapping to a different animation phase.
	dodge_timer -= delta * (1.62 if _dash_blocked else 1.0)
	var phase := _slide_phase()
	is_invulnerable = phase < DashRhythm.LOW_BEGIN
	var drive := DashRhythm.drive(phase, _dash_entry_speed) * lerpf(1.0, speed_mult, 0.35)
	if resume > 0:
		var desired := RUN_SPEED if resume == 2 else WALK_SPEED
		drive = lerpf(drive, desired * speed_mult, DashRhythm.ease_window(0.78, 1.0, phase))
	if _dash_blocked:
		drive = 0.0
		resume = 0
	velocity.x = dodge_dir.x * drive
	velocity.z = dodge_dir.z * drive
	# Probe both sides of the capsule so the drawn heel can fold back at
	# a desk edge even when body-centre travel isn't fully obstructed.
	var safe := 1.0
	var toe_span := 1.0 + drive * delta
	var side := dodge_dir.cross(Vector3.UP)
	for offset: Vector3 in [Vector3.UP * 0.32, Vector3.UP * 0.19 + side * 0.18, Vector3.UP * 0.19 - side * 0.18]:
		var scan := global_position + offset
		var probe := PhysicsRayQueryParameters3D.create(scan, scan + dodge_dir * toe_span, 1, [get_rid()])
		probe.hit_from_inside = true
		var touch := get_world_3d().direct_space_state.intersect_ray(probe)
		if not touch.is_empty():
			safe = minf(safe, clampf((scan.distance_to(touch.position) - 0.23) / 0.70, 0.0, 1.0))
	_dash_forward_clearance = minf(safe, move_toward(_dash_forward_clearance, safe, delta * 5.0))
	if _standard_motion != null:
		_standard_motion.set_dash_phase(phase, _dash_forward_clearance, resume)
	if not _dash_heel_fired and phase >= DashRhythm.LOW_BEGIN and not _dash_blocked:
		_dash_heel_fired = true
		_acoustics.step(current_surface, global_position, -3.5)
		_acoustics.swing(global_position, "light", -14.0)

	if not _dash_plant_fired and phase >= 0.89:
		_dash_plant_fired = true
		_acoustics.step(current_surface, global_position + dodge_dir * 0.22, -9.0)
	if dodge_timer <= 0.0:
		_cancel_dash_chain()


func _tick_slide_contacts(previous: Vector3) -> void:
	var phase := _slide_phase()
	if not is_on_floor():
		_cancel_dash_chain()
		return
	if not _dash_hit_fired and not _dash_blocked and phase >= DashRhythm.LOW_BEGIN and phase <= DashRhythm.LOW_END:
		_resolve_slide_contact(previous)
	if _dash_blocked or phase >= DashRhythm.RECOVERY:
		return
	for i in get_slide_collision_count():
		var touch := get_slide_collision(i)
		if touch == null:
			continue
		var body := touch.get_collider() as CollisionObject3D
		if body == null or not body.get_collision_layer_value(1):
			continue
		var normal := touch.get_normal()
		if absf(normal.y) > 0.62 or dodge_dir.dot(normal) >= -0.10:
			continue
		var tangent := dodge_dir.slide(normal)
		tangent.y = 0.0
		if tangent.length_squared() > 0.52:
			dodge_dir = tangent.normalized()
		elif phase < 0.15:
			_cancel_dash_chain()
		else:
			_dash_blocked = true
			is_invulnerable = false
		return


func _make_field_throwable(node_name: String, is_timed: bool) -> Node3D:
	var item := FieldCharge.new()
	item.name = node_name
	item.timed = is_timed
	add_child(item)
	item.burst.connect(func(at: Vector3):
		noise_emitted.emit(at, 28.0, 12.0, "field_charge")
		if camera_rig != null and global_position.distance_to(at) < 8.0:
			camera_rig.add_shake(0.28))
	return item


func _on_dash_floor_change(_floor: int, _theme: String) -> void:
	_queued_seat = false
	if _furniture.active():
		_finish_furniture(false)
	_charge.reset()
	_grenade.reset()
	if is_dodging:
		_cancel_dash_chain()


func _cancel_dash_chain() -> void:
	is_dodging = false
	is_invulnerable = false
	dodge_timer = 0.0
	if _standard_motion != null:
		_standard_motion.clear_dash_phase()


func _resolve_slide_contact(previous: Vector3) -> void:
	# Sweep a narrow shoe-width corridor over actual body travel, stopping its
	# toe in front of walls/furniture. Choose the nearest candidate exactly once.
	var src := previous + Vector3.UP * 0.35
	var end := global_position + Vector3.UP * 0.35 + dodge_dir * (DashRhythm.REACH * _dash_forward_clearance + 0.22)
	var sweep := end - src
	if sweep.length_squared() < 0.02:
		return
	var blocker := PhysicsRayQueryParameters3D.create(src, end, 1, [get_rid()])
	blocker.hit_from_inside = true
	var wall := get_world_3d().direct_space_state.intersect_ray(blocker)
	if not wall.is_empty():
		end = wall.position
	var nearest := INF
	var victim: Node3D
	var impact := Vector3.ZERO
	for candidate in get_tree().get_nodes_in_group("enemies"):
		var enemy := candidate as Node3D
		if not is_instance_valid(enemy) or not enemy.has_method("take_damage"):
			continue
		var target := enemy.global_position + Vector3.UP * 0.35
		if absf(target.y - src.y) > 0.52 or (target - src).dot(dodge_dir) < -0.08:
			continue
		var flat_target := Vector3(target.x, src.y, target.z)
		var on_shoe := Geometry3D.get_closest_point_to_segment(flat_target, src, end)
		if on_shoe.distance_squared_to(flat_target) > 0.58 * 0.58:
			continue
		var gap := src.distance_squared_to(flat_target)
		if gap >= nearest:
			continue
		var line := PhysicsRayQueryParameters3D.create(src, target, 1, [get_rid()])
		line.hit_from_inside = true
		if not get_world_3d().direct_space_state.intersect_ray(line).is_empty():
			continue
		nearest = gap
		victim = enemy
		impact = target - dodge_dir * 0.20
	if victim == null:
		return
	_dash_hit_fired = true
	victim.take_damage(24.0, (dodge_dir + Vector3.UP * 0.075) * 3.2, false)
	if not victim is EnemyBase:
		AudioManager.play_sfx_3d("melee_hit", impact, -6.0, 0.96)
	emit_signal("noise_emitted", global_position, 5.0, 0.7, "dash_slide")


func play_swim_foley(level: float) -> void:
	_acoustics.step("water", global_position, level)


func _update_footsteps(delta: float, horiz_speed: float, sprinting: bool) -> void:
	if not is_on_floor() or horiz_speed < 0.45 or is_dodging:
		return
	var length := lerpf(WALK_SPEED * .44, RUN_SPEED * .30, smoothstep(WALK_SPEED, RUN_SPEED, horiz_speed))
	if is_crouching:
		length = CROUCH_SPEED * .58
	# Shorten the first and braking steps. Use post-collision speed, so
	# holding forward against a solid door cannot generate phantom noise.
	length *= lerpf(.48, 1.0, smoothstep(.0, CROUCH_SPEED if is_crouching else WALK_SPEED, horiz_speed))
	if is_instance_valid(_flight):
		var span: Vector4 = _flight.get_meta("flight")
		length = (span.y - span.x) / span.w * (1.0 if is_crouching else 2.0)
	var previous := floori(_step_phase)
	_step_phase = fposmod(_step_phase + delta * horiz_speed / length, 2.0)
	if _standard_motion != null:
		_standard_motion.travel_phase = PI * _step_phase
	if floori(_step_phase) == previous:
		return
	var foot := global_position + _visual_root.global_basis.x * (-.105 if _step_phase < 1.0 else .105)
	var volume := -6.5 if sprinting else (-19.0 if is_crouching else -12.0)
	var surface := _acoustics.surface_at(foot, current_surface)
	_acoustics.step_on_surface(surface, foot, volume)
	var radius := 14.0 if sprinting else (2.5 if is_crouching else 6.5)
	var awareness := .55 if sprinting else .0
	# Soft routes reward deliberate steps. A sprint always carries.
	if not sprinting:
		radius *= PlayerAcoustics.transmission(surface)
	noise_emitted.emit(foot, radius, awareness, "sprinting_footsteps" if sprinting else "footsteps")


func handle_action_input(event: InputEvent) -> void:
	if is_dead:
		return
	if _handle_hotbar_scroll(event):
		return
	if _furniture.active():
		if event.is_action_pressed("interact"):
			_furniture.request_stand()
		if event.is_action("interact") or event.is_action("attack_primary") or event.is_action("attack_secondary"):
			return
	if swim_controller != null and swim_controller.swimming:
		if event.is_action("attack_primary") or event.is_action("attack_secondary"):
			cancel_rifle_scope()
			return
	if event.is_action_pressed("charge_burst"):
		_charge.request_burst()
		return
	if event.is_action_pressed("dodge") and _rifle_mouse_captured:
		# Abort before the next physics tick, including a mouse release
		# arriving in the same input batch as the slide key.
		cancel_rifle_scope()
	if get_equipped_item_id() == "scoped_rifle":
		if event.is_action_pressed("attack_primary"):
			_begin_rifle_scope()
			return
		if event.is_action_released("attack_primary"):
			_release_rifle_scope()
			return
	if event.is_action_pressed("camera_toggle") and camera_rig:
		cancel_rifle_scope()
		camera_rig.cycle_mode()
		AudioManager.play_sfx("ui_click", -8.0, 1.05)
	elif event.is_action_pressed("interact"):
		cancel_rifle_scope()
		if _standard_motion != null:
			_standard_motion.note_idle_input()
		_try_interact()
	elif event.is_action_pressed("attack_primary"):
		if get_equipped_item_id() == "c4":
			_charge.request_throw()
		elif get_equipped_item_id() == "grenade":
			_grenade.request_throw()
		else:
			_try_primary_action()
	elif event.is_action_pressed("attack_secondary"):
		_try_secondary_ranged()
	elif event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc >= KEY_1 and kc <= KEY_5:
			select_hotbar_slot(kc - KEY_1)
		elif kc == KEY_6:
			select_hotbar_slot(GameState.hotbar_ids.find(GameState.get_heavy_weapon_id()))
		elif kc in [KEY_7, KEY_8]:
			select_hotbar_slot(GameState.hotbar_ids.find("c4" if kc == KEY_7 else "grenade"))
		elif kc==KEY_9:
			select_hotbar_slot(GameState.hotbar_ids.find("night_laser"))
		elif kc==KEY_0 and action_lock_timer<=0.0 and (GameState.hp<GameState.max_hp or GameState.composure<GameState.max_composure):
			if GameState.use_consumable("ration"):
				action_lock_timer=.55
				_play_anim("Use_Item",.08,false,1.2)
				AudioManager.play_sfx("item_use",-6.0)


func _handle_hotbar_scroll(event: InputEvent) -> bool:
	var step := 0
	var source := 0
	if event is InputEventMouseButton:
		if not event.pressed or event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return false
		source = 1
		step = -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
	elif event is InputEventPanGesture:
		if absf(event.delta.y) <= absf(event.delta.x) or is_zero_approx(event.delta.y):
			return false
		source = 2
	else:
		return false
	# Some touchpads report both wheel and pan for a single movement.
	var now := Time.get_ticks_msec()
	if source != _hotbar_last_scroll_source and now - _hotbar_last_scroll_ms < 90:
		return true
	if source == 2:
		if now - _hotbar_last_scroll_ms > 240 or _hotbar_pan_y * event.delta.y < 0.0:
			_hotbar_pan_y = 0.0
		var pan_direction := 1 if event.delta.y > 0.0 else -1
		var wait_ms := HOTBAR_SCROLL_REPEAT_MS if pan_direction == _hotbar_last_switch_direction else HOTBAR_SCROLL_REVERSE_MS
		if now - _hotbar_last_switch_ms < wait_ms:
			# Do not bank momentum during cooldown, or the next tiny
			# tail event would immediately switch another slot.
			_hotbar_pan_y = 0.0
		else:
			_hotbar_pan_y += event.delta.y
			# macOS sends native precise scroll deltas in pixels.
			var threshold := MAC_TRACKPAD_SLOT_STEP if OS.get_name() == "macOS" else TRACKPAD_SLOT_STEP
			if absf(_hotbar_pan_y) >= threshold:
				step = pan_direction
				_hotbar_pan_y = 0.0
	else:
		_hotbar_pan_y = 0.0
	_hotbar_last_scroll_ms = now
	_hotbar_last_scroll_source = source
	if step != 0:
		var wait := HOTBAR_SCROLL_REPEAT_MS if step == _hotbar_last_switch_direction else HOTBAR_SCROLL_REVERSE_MS
		if now - _hotbar_last_switch_ms >= wait:
			_hotbar_last_switch_ms = now
			_hotbar_last_switch_direction = step
			_scroll_hotbar(step)
	return true


func _scroll_hotbar(direction: int) -> void:
	var slots := GameState.hotbar_ids.size()
	if slots < 2:
		return
	for offset in range(1, slots):
		var index := posmod(GameState.equipped_slot + direction * offset, slots)
		var id: String = GameState.hotbar_ids[index]
		if (not id.is_empty() and (GameState.is_gear(id) or GameState.get_item_count(id) > 0)):
			# Scrolling never spends supplies. Press the slot key (or left
			# click a selected consumable) when you actually want to use it.
			select_hotbar_slot(index, false)
			return


func select_hotbar_slot(slot: int, use_selected: bool = true) -> void:
	if slot < 0 or slot >= GameState.hotbar_ids.size():
		return
	if slot != GameState.equipped_slot:
		cancel_rifle_scope()
		_melee_contact_left = -1.0
		_melee_followup_left = -1.0
		_katana_throw.interrupt()
	GameState.equipped_slot = slot
	update_equipped_visuals()
	var item_id := get_equipped_item_id()
	if use_selected and item_id in ["bandage", "adrenaline", "ration", "battery"]:
		if GameState.use_consumable(item_id):
			action_lock_timer = 0.55
			_play_anim("Use_Item", 0.08, false, 1.2)
			AudioManager.play_sfx("item_use", -6.0)
			if item_id == "adrenaline":
				adrenaline_timer = 8.0
	else:
		AudioManager.play_sfx("ui_click", -10.0)
	GameState.emit_signal("inventory_changed")


func _try_primary_action() -> void:
	if attack_cooldown > 0.0 or is_dodging:
		return
	var eq := get_equipped_item_id()
	if eq in GameState.SIDEARM_GEAR:
		_fire_pistol()
	elif eq == "shotgun":
		_fire_shotgun()
	elif eq == "night_laser":
		if _standard_motion==null or not _standard_motion.long_prop_occupies_hands():
			_fire_night_laser()
	elif eq in ["bandage", "adrenaline", "ration", "battery"]:
		if action_lock_timer <= 0.0:
			select_hotbar_slot(GameState.equipped_slot)
	elif eq in GameState.MELEE_GEAR:
		if _standard_motion == null or not _standard_motion.long_prop_occupies_hands():
			_swing_crowbar()


func _try_secondary_ranged() -> void:
	if attack_cooldown > 0.0 or is_dodging:
		return
	cancel_rifle_scope()
	# Quick-fire service pistol with Right Click if player has ammo
	_katana_throw.interrupt()
	_melee_contact_left = -1.0
	_melee_followup_left = -1.0
	GameState.equipped_slot = 1
	update_equipped_visuals()
	_fire_pistol()


func katana_action_direction() -> Vector3:
	if camera_rig and camera_rig.current_mode != CameraRig.Mode.ISOMETRIC:
		return camera_rig.get_aim_forward().normalized()
	return -_visual_root.global_basis.z.normalized()


func _swing_crowbar() -> void:
	var katana := get_equipped_item_id() == "katana"
	if katana and _katana_throw.pending_or_away():
		if not _katana_throw.try_retrieve() and _katana_throw.away():
			GameState.message_logged.emit("靠近并对准武士刀，点击收回")
		return
	if GameState.stamina < 12.0:
		return
	GameState.stamina = max(0.0, GameState.stamina - 12.0)
	GameState.stats_changed.emit()
	attack_cooldown = MELEE_COOLDOWN
	action_lock_timer = MELEE_LOCK
	_melee_amount = 47.0 if katana else 34.0
	var gesture: String
	if katana:
		gesture = KATANA_MOVES[_katana_move]
		_katana_move = (_katana_move + 1) % KATANA_MOVES.size()
		if _katana_node == null and gesture == "Attack_Katana_Toss":
			gesture = "Attack_Katana_Overhead"
	else:
		gesture = CROWBAR_MOVES[_crowbar_move]
		_crowbar_move = (_crowbar_move + 1) % CROWBAR_MOVES.size()
	if camera_rig and camera_rig.current_mode != CameraRig.Mode.ISOMETRIC:
		_visual_root.rotation.y = camera_rig.yaw
	_melee_facing = -_visual_root.global_basis.z.normalized()
	_melee_contact_left = MELEE_CONTACT
	_melee_followup_left = -1.0
	if gesture == "Attack_Punch":
		_melee_amount = 14.0
		_melee_contact_left = 0.140
		_melee_followup_left = 0.300
		action_lock_timer = PUNCH_LOCK
		attack_cooldown = PUNCH_COOLDOWN
	elif gesture == "Attack_SideKick":
		_melee_contact_left = SIDE_KICK_CONTACT
		action_lock_timer = SIDE_KICK_LOCK
		attack_cooldown = SIDE_KICK_COOLDOWN
	elif gesture == "Attack_Katana_Toss":
		_melee_contact_left = -1.0
		_katana_throw.windup()
	var playback := PUNCH_PLAYBACK if gesture == "Attack_Punch" else (SIDE_KICK_PLAYBACK if gesture == "Attack_SideKick" else 1.35)
	_play_anim(gesture, 0.05, false, playback)
	_acoustics.swing(global_position, "light" if gesture in ["Attack_Punch", "Attack_SideKick"] else "heavy")
	noise_emitted.emit(global_position, 8.0, 1.4, "melee_combat")


func _reset_melee_on_floor(_floor: int, _theme: String) -> void:
	_melee_contact_left = -1.0
	_melee_followup_left = -1.0
	if is_instance_valid(_katana_throw):
		_katana_throw.reset()


func _tick_melee_contact(delta: float) -> void:
	if _melee_contact_left >= 0.0:
		_melee_contact_left -= delta
		if _melee_contact_left <= 0.0001:
			_melee_contact_left = -1.0
			_resolve_melee_hit()
	if _melee_followup_left >= 0.0:
		_melee_followup_left -= delta
		if _melee_followup_left <= 0.0001:
			_melee_followup_left = -1.0
			_melee_amount = 20.0
			_acoustics.swing(global_position, "light", -10.5)
			_resolve_melee_hit()


func _resolve_melee_hit() -> void:
	if is_dead or is_dodging or not is_inside_tree():
		return
	var origin := global_position + Vector3.UP * 1.05
	var range_sq := 2.65 * 2.65
	var closest := range_sq
	var target: Node3D
	for candidate in get_tree().get_nodes_in_group("enemies"):
		var enemy := candidate as Node3D
		if not is_instance_valid(enemy) or not enemy.has_method("take_damage"):
			continue
		if enemy is EnemyBase and (enemy as EnemyBase).hp <= 0.0:
			continue
		var chest := enemy.global_position + Vector3.UP * 0.90
		var to_enemy := chest - origin
		var distance := to_enemy.length_squared()
		if distance > closest or _melee_facing.dot(to_enemy.normalized()) <= 0.18:
			continue
		var cover := PhysicsRayQueryParameters3D.create(origin, chest, 1, [get_rid()])
		cover.hit_from_inside = true
		if not get_world_3d().direct_space_state.intersect_ray(cover).is_empty():
			continue
		closest = distance
		target = enemy
	if target == null:
		return
	target.take_damage(_melee_amount, _melee_facing * (1.45 if _melee_amount == 14.0 else 4.5), false)
	if not target is EnemyBase:
		AudioManager.play_sfx_3d("melee_hit", global_position, -2.0, 1.02)
	if camera_rig:
		camera_rig.add_shake(0.32)


func _fire_night_laser() -> void:
	# Fictional arcade reward: infinite charge is balanced by a modest hit
	# and its recovery time, not by consuming any of the three ammo pools.
	attack_cooldown=.52
	action_lock_timer=.14
	if camera_rig and camera_rig.current_mode!=CameraRig.Mode.ISOMETRIC:
		_visual_root.rotation.y=camera_rig.yaw
	_play_anim("Attack_Ranged",.05,false,1.18)
	var origin:=global_position+Vector3.UP*1.31
	var facing:Vector3=-_visual_root.global_basis.z.normalized()
	if camera_rig and camera_rig.current_mode!=CameraRig.Mode.ISOMETRIC:
		var cam:=camera_rig.get_camera()
		origin=cam.global_position
		facing=-cam.global_basis.z.normalized()
	var space:=get_world_3d().direct_space_state
	var sight:=PhysicsRayQueryParameters3D.create(origin,origin+facing*36.0,1|4,[get_rid()])
	var preview:=space.intersect_ray(sight)
	var endpoint:Vector3=preview.get("position",sight.to)
	var muzzle:=global_position+Vector3.UP*1.31+facing*.36
	if _night_laser_node!=null and _night_laser_node.visible:
		muzzle=_night_laser_node.to_global(ARCADE_RELICS.LASER_TIP)
	# A second cast prevents the third-person camera from firing through an
	# obstacle that the character's own prop cannot see around.
	if muzzle.distance_squared_to(endpoint)>.001:
		var final_hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle,endpoint+facing*.07,1|4,[get_rid()]))
		if not final_hit.is_empty():
			endpoint=final_hit.position
			var target:Variant=final_hit.get("collider")
			if is_instance_valid(target) and target.has_method("take_damage"):
				target.take_damage(27.0,facing*2.0,true)
	ARCADE_RELICS.flash(get_parent(),muzzle,endpoint)
	AudioManager.play_sfx_3d("ui_click",muzzle,-3.5,1.62)
	noise_emitted.emit(global_position,16.0,5.0,"arcade_arc_discharge")
	weapon_fired.emit(muzzle,endpoint)


func _fire_pistol() -> void:
	if GameState.ammo_in_mag <= 0:
		if GameState.ammo_reserve > 0:
			var need := GameState.max_mag - GameState.ammo_in_mag
			var take := mini(need, GameState.ammo_reserve)
			GameState.ammo_in_mag += take
			GameState.ammo_reserve -= take
			GameState.emit_signal("inventory_changed")
			AudioManager.play_sfx("ui_click", -5.0, 0.72)
			GameState.emit_signal("message_logged", "装填弹匣 (%d / %d)" % [GameState.ammo_in_mag, GameState.ammo_reserve])
			attack_cooldown = 0.65
		else:
			AudioManager.play_sfx("ui_click", -7.0, 1.6)
			GameState.emit_signal("message_logged", "弹药耗尽")
			attack_cooldown = 0.25
		return

	GameState.ammo_in_mag -= 1
	GameState.emit_signal("inventory_changed")
	var revolver := GameState.get_sidearm_id() == "revolver"
	if _standard_motion != null:
		var prop := _revolver_node if revolver else _pistol_node
		if prop != null and _muzzle_light.get_parent() != prop:
			_muzzle_light.reparent(prop, false)
			_muzzle_light.position = Vector3(0, 0.076, 0.207) if revolver else Vector3(0, 0.066, 0.179)
	attack_cooldown = 0.22 if revolver else 0.34
	action_lock_timer = 0.14 if revolver else 0.18
	if camera_rig and camera_rig.current_mode != CameraRig.Mode.ISOMETRIC:
		_visual_root.rotation.y = camera_rig.yaw
	_play_anim("Attack_Ranged", 0.04, false, 1.4)
	_muzzle_light.light_energy = 5.5
	AudioManager.play_sfx_3d("gunshot", global_position, -2.5, randf_range(0.96, 1.05))
	if camera_rig:
		camera_rig.add_shake(0.42)

	if _standard_motion != null:
		_standard_motion.trigger_weapon_kick(false)
	if camera_rig and camera_rig.has_method("push_weapon_recoil"):
		camera_rig.call("push_weapon_recoil", false)

	# Firing a weapon inside the infinite building sharply elevates hidden Building Awareness!
	emit_signal("noise_emitted", global_position, 32.0, 11.5, "gunshot_inside_building")

	# Raycast shot from camera center (or forward in Isometric)
	var space := get_world_3d().direct_space_state
	var ray_from := global_position + Vector3(0.0, 1.32, 0.0)
	var ray_dir := -_visual_root.global_transform.basis.z.normalized()
	if camera_rig and camera_rig.current_mode != CameraRig.Mode.ISOMETRIC:
		var cam := camera_rig.get_camera()
		ray_from = cam.global_position
		ray_dir = -cam.global_transform.basis.z.normalized()
	var ray_to := ray_from + ray_dir * 45.0
	var q := PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1 | 4)
	q.exclude = [self]
	var res := space.intersect_ray(q)
	var hit_pos := ray_to
	if not res.is_empty():
		hit_pos = res["position"]
		var col_obj = res["collider"]
		if col_obj != null and col_obj.has_method("take_damage"):
			col_obj.take_damage(39.0 if revolver else 42.0, ray_dir * 3.0, true)
			if not col_obj is EnemyBase:
				AudioManager.play_sfx_3d("melee_hit", hit_pos, -4.0, 1.25)
	var visible_muzzle := _muzzle_light.global_position if _standard_motion != null and _pistol_node != null else global_position + Vector3(0.0, 1.25, 0.0)
	emit_signal("weapon_fired", visible_muzzle, hit_pos)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_rifle_scope()


func _begin_rifle_scope() -> void:
	if has_method("long_prop_visual_ready") and not call("long_prop_visual_ready"):
		return
	if _rifle_mouse_captured or not camera_rig or is_dead or is_dodging or attack_cooldown > 0.0 or get_tree().paused:
		return
	if not camera_rig.has_method("set_rifle_scope") or GameState.get_item_count("scoped_rifle") < 1:
		return
	_rifle_mouse_captured = true
	if _standard_motion != null:
		_standard_motion.note_idle_input()
	camera_rig.call("set_rifle_scope", true)


func cancel_rifle_scope() -> void:
	if not _rifle_mouse_captured:
		return
	_rifle_mouse_captured = false
	if is_instance_valid(camera_rig) and camera_rig.has_method("set_rifle_scope"):
		camera_rig.call("set_rifle_scope", false)


func _release_rifle_scope() -> void:
	if not _rifle_mouse_captured:
		return
	if not is_instance_valid(camera_rig) or not bool(camera_rig.call("is_rifle_scoped")) or is_dead or is_dodging or get_tree().paused:
		cancel_rifle_scope()
		return
	var camera := camera_rig.get_camera()
	var center := get_viewport().get_visible_rect().size * 0.5
	var direction := camera.project_ray_normal(center).normalized()
	var view_pos := camera.project_ray_origin(center)
	cancel_rifle_scope()
	if get_equipped_item_id() == "scoped_rifle":
		_fire_scoped_rifle(view_pos, direction)


func _fire_scoped_rifle(ray_origin: Vector3, direction: Vector3) -> void:
	if GameState.rifle_in_mag <= 0:
		var loaded := mini(GameState.RIFLE_MAX_MAG, GameState.rifle_reserve)
		GameState.rifle_in_mag += loaded
		GameState.rifle_reserve -= loaded
		attack_cooldown = 0.76 if loaded > 0 else 0.25
		AudioManager.play_sfx("ui_click", -6.0, 0.70 if loaded > 0 else 1.4)
		GameState.emit_signal("inventory_changed")
		GameState.emit_signal("message_logged", "狙击枪已装填" if loaded > 0 else "没有狙击备弹")
		return
	GameState.rifle_in_mag -= 1
	GameState.emit_signal("inventory_changed")
	attack_cooldown = 0.92
	action_lock_timer = 0.48
	_play_anim("Attack_Ranged", 0.05, false, 0.83)
	if _standard_motion != null:
		_standard_motion.trigger_weapon_kick(true)
	if is_instance_valid(_rifle_flash):
		_rifle_flash.light_energy = 7.2
	if camera_rig:
		camera_rig.call("push_weapon_recoil", true)
	AudioManager.play_sfx_3d("gunshot", global_position, -0.9, 0.73)
	emit_signal("noise_emitted", global_position, 39.0, 15.0, "scoped_rifle_noise")
	var end := ray_origin + direction * 75.0
	var q := PhysicsRayQueryParameters3D.create(ray_origin, end, 1 | 4)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var hit_pos: Vector3 = hit.get("position", end)
	var actor = hit.get("collider")
	if actor != null and actor.has_method("take_damage"):
		actor.take_damage(SNIPER_DAMAGE, direction * 3.6, true)
		if not actor is EnemyBase:
			AudioManager.play_sfx_3d("melee_hit", hit_pos, -4.0, 1.15)
	var flash_pos := _rifle_flash.global_position if is_instance_valid(_rifle_flash) else ray_origin
	emit_signal("weapon_fired", flash_pos, hit_pos)


func _fire_shotgun() -> void:
	# Nonphysical, close-range game cone. One damage event per visible monster.
	if has_method("long_prop_visual_ready") and not call("long_prop_visual_ready"):
		return
	if GameState.shotgun_in_mag <= 0:
		var loaded := mini(GameState.SHOTGUN_MAX_MAG, GameState.shotgun_reserve)
		GameState.shotgun_reserve -= loaded
		GameState.shotgun_in_mag = loaded
		attack_cooldown = 0.72 if loaded > 0 else 0.24
		AudioManager.play_sfx("ui_click", -6.0, 0.75 if loaded > 0 else 1.4)
		GameState.inventory_changed.emit()
		GameState.message_logged.emit("霰弹枪已装填" if loaded > 0 else "没有霰弹备弹")
		return
	GameState.shotgun_in_mag -= 1
	GameState.inventory_changed.emit()
	attack_cooldown = 0.70
	action_lock_timer = ShotgunAccent.POSE_SEC
	var direction := -_visual_root.global_basis.z.normalized()
	if camera_rig and camera_rig.current_mode != CameraRig.Mode.ISOMETRIC:
		_visual_root.rotation.y = camera_rig.yaw
		direction = camera_rig.get_aim_forward().normalized()
	if _standard_motion != null:
		_standard_motion.start_shotgun(direction)
	else:
		_play_anim("Attack_Ranged", 0.04, false, 1.0)
	if camera_rig:
		camera_rig.push_weapon_recoil(true)
	AudioManager.play_sfx_3d("gunshot", global_position, -2.0, 0.83)
	noise_emitted.emit(global_position, 34.0, 13.0, "shotgun_noise")
	var origin := global_position + Vector3.UP * 1.19
	for candidate in get_tree().get_nodes_in_group("enemies"):
		var target := candidate as Node3D
		if not is_instance_valid(target) or not target.has_method("take_damage"):
			continue
		var center := target.global_position + Vector3.UP * 0.84
		var offset := center - origin
		var distance := offset.length()
		if distance >= 7.0 or offset.normalized().dot(direction) < 0.91:
			continue
		var ray := PhysicsRayQueryParameters3D.create(origin, center, 1)
		ray.hit_from_inside = true
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			target.take_damage(lerpf(SHOTGUN_NEAR_DAMAGE, SHOTGUN_EDGE_DAMAGE, clampf((distance - 1.1) / 5.9, 0.0, 1.0)), direction * 4.1, true)
	var effect_origin := origin
	if has_method("get_long_prop_visual"):
		var prop := get_long_prop_visual() as Node3D
		if is_instance_valid(prop):
			var painted_tip: Vector3 = _shotgun_visual_points.get("front", Vector3(0.0, 0.066, 0.49))
			effect_origin = prop.to_global(painted_tip)
	ShotgunAccent.burst_for(self, effect_origin, direction)
	weapon_fired.emit(effect_origin, origin + direction * 7.0)


func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO, composure_hit: float = 8.0) -> void:
	if is_dead or is_invulnerable:
		return
	_receive_damage(amount, knockback, composure_hit)


## Scripted game defeat shares the regular animation, cleanup and signals.
func defeat() -> void:
	if not is_dead:
		_receive_damage(GameState.hp, Vector3.ZERO, 0.0)


func _receive_damage(amount: float, knockback: Vector3, composure_hit: float) -> void:
	if is_instance_valid(_avatar_greeting):
		_avatar_greeting.interrupt()
	if is_dodging:
		_cancel_dash_chain()
	if _furniture.active():
		_furniture.try_emergency_exit(self)
		if not _furniture.active():
			_finish_furniture(false)
	_melee_contact_left = -1.0
	_melee_followup_left = -1.0
	_katana_throw.interrupt()
	_recovery_timer = 0.0
	_recovery_window = 0.0
	cancel_rifle_scope()
	var hp_before := GameState.hp
	GameState.damage_player(amount, composure_hit)
	_acoustics.hurt(maxf(0.0, hp_before - GameState.hp))
	_hit_flash_timer = 0.22
	velocity += knockback
	if camera_rig:
		camera_rig.add_shake(0.55)
	AudioManager.play_sfx("melee_hit", -13.0, 0.90)

	if GameState.hp <= 0.0:
		is_dead = true
		_play_anim("Death", 0.08, false, 1.0)
		AudioManager.play_sfx("horror_sting", -5.0)
		emit_signal("player_died")
	else:
		action_lock_timer = 0.28
		_play_anim("Hurt", 0.05, false, 1.25)


func _set_hit_flash(v: float) -> void:
	if _char_instance == null:
		return
	_apply_flash_recursive(_char_instance, clampf(v, 0.0, 1.0))


func _apply_flash_recursive(node: Node, v: float) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		for s in range(mi.get_surface_override_material_count()):
			var m := mi.get_surface_override_material(s)
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("hit_flash", v)
	for c in node.get_children():
		_apply_flash_recursive(c, v)


func _update_nearest_interactable() -> void:
	var best: Node = null
	var best_d := 2.75
	var near_pickup: Interactable
	var hand_distance := INF
	var reach_center := global_position - _visual_root.global_basis.z * .36
	for node in get_tree().get_nodes_in_group("interactables"):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		if node.has_method("can_interact") and not node.can_interact():
			continue
		if node.has_method("accepts_interaction_from") and not node.accepts_interaction_from(self):
			continue
		var d := global_position.distance_to((node as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = node
		if d < .85 and node is Interactable and node.kind == "pickup":
			var hand_d := reach_center.distance_squared_to(node.global_position)
			if hand_d < hand_distance:
				hand_distance = hand_d
				near_pickup = node
	# Only disambiguate a cluster of close pickups. Doors, switches and the
	# interaction radius keep their usual nearest-target rules.
	if near_pickup != null and best is Interactable and best.kind == "pickup":
		best = near_pickup
	if best != _nearest_interactable:
		_nearest_interactable = best
		var text := ""
		if best != null and best.has_method("get_prompt"):
			text = best.get_prompt()
		emit_signal("interact_prompt_changed", text)


func animate_reception_accept(desk: Vector3) -> void:
	# Natural catch at the end of the offer, but never interrupt a player who
	# deliberately walks away, ducks, dodges or swings during the discussion.
	if is_dead or is_dodging or is_crouching or not is_on_floor() or action_lock_timer > 0.0:
		return
	var offset := desk - global_position
	offset.y = 0.0
	if offset.length_squared() > 2.10 * 2.10 or Vector2(velocity.x, velocity.z).length_squared() > .20:
		return
	if camera_rig and camera_rig.current_mode != CameraRig.Mode.FIRST_PERSON:
		_visual_root.rotation.y = atan2(-offset.x,-offset.z)
	action_lock_timer = .28
	_play_anim("Interact", .07, false, 1.22)


func refresh_reception_prompt() -> void:
	if is_instance_valid(_nearest_interactable) and _nearest_interactable.get("kind") == "receptionist":
		emit_signal("interact_prompt_changed", _nearest_interactable.get_prompt())


func _try_interact() -> void:
	if not is_instance_valid(_nearest_interactable) or (_nearest_interactable.has_method("can_interact") and not _nearest_interactable.can_interact()):
		# Queried in the next physics tick; the seat deliberately has no HUD prompt.
		_queued_seat = true
		return
	action_lock_timer = 0.30
	_play_anim("Interact", 0.08, false, 1.35)
	if _standard_motion != null and _nearest_interactable is Interactable:
		_standard_motion.begin_reach(_nearest_interactable)
	if _nearest_interactable.has_method("interact"):
		_nearest_interactable.interact(self)
	_update_nearest_interactable()


func _play_anim(anim_name: String, blend: float = 0.12, loop: bool = true, speed: float = 1.0) -> void:
	if _standard_motion != null:
		_standard_motion.set_animation(anim_name, speed)
		return
	if _anim_player == null:
		return
	var target := anim_name
	if not _anim_player.has_animation(target):
		# Try matching case-insensitive substring from exported NLA track names
		for a in _anim_player.get_animation_list():
			if a.to_lower() == target.to_lower() or target.to_lower() in a.to_lower():
				target = a
				break
	if not _anim_player.has_animation(target):
		return
	var anim_res := _anim_player.get_animation(target)
	if anim_res:
		anim_res.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if _current_anim != target or not _anim_player.is_playing():
		_current_anim = target
		_anim_player.play(target, blend, speed)
	else:
		_anim_player.speed_scale = speed


func is_looking_at_point(world_pt: Vector3, max_angle_deg: float = 48.0, max_dist: float = 22.0) -> bool:
	var origin := global_position + Vector3(0.0, 1.35, 0.0)
	var to_pt := world_pt - origin
	var dist := to_pt.length()
	if dist > max_dist or dist < 0.1:
		return false
	var fwd := camera_rig.get_aim_forward() if (camera_rig and camera_rig.current_mode != CameraRig.Mode.ISOMETRIC) else -_visual_root.global_transform.basis.z.normalized()
	if fwd.dot(to_pt.normalized()) < cos(deg_to_rad(max_angle_deg)):
		return false
	# Line-of-sight wall check
	var q := PhysicsRayQueryParameters3D.create(origin, world_pt, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or Vector3(hit["position"]).distance_to(world_pt) < 1.1
