class_name StreetAndLobbyScene
extends Node3D
## Floor 0: Overcast City Street looking up at the impossibly towering infinite modernist building,
## leading seamlessly into the refined modernist architectural lobby with Receptionist badge handoff,
## security turnstiles, floor directory board, non-top-floor elevators, lounge seating, and Stairwell to 1F.

const OFFICE_PROPS = preload("res://src/rendering/OfficePropLibrary.gd")
const PHYSICAL_STAIRS = preload("res://src/world/PhysicalStairwell.gd")
const DREAM_ELEVATOR = preload("res://src/world/DreamElevator.gd")
const CITY_BACKDROP = preload("res://src/world/CityBackdrop.gd")
const RECEPTION = preload("res://src/world/ReceptionClerk.gd")
const GREETING := "欢迎入职。请收好工牌。您的办公室位于顶层。电梯暂时无法抵达顶层，请使用楼梯。祝您工作愉快。"
const REMINDER := "请刷工牌通过门禁闸机，东侧楼梯间可通往一楼办公区。祝您工作愉快。"

signal enter_tower_requested(target_floor: int)

var spawn_position: Vector3 = Vector3(0.0, 0.1, 22.0)
var stairwell: Node3D
var _turnstile_blocker: StaticBody3D
var _turnstile_wings: Array[Node3D] = []
var _receptionist
var _reception_prompt: Interactable
var _lobby_lights: Array[Light3D] = []
var _lobby_environment: Environment
var _light_rig := preload("res://src/rendering/PracticalLightRig.gd").new()


func _ready() -> void:
	_build_environment()
	_build_city_street_and_tower_exterior()
	_build_modernist_lobby()
	preload("res://src/rendering/ReceptionJoinery.gd").install(self)


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	_lobby_environment = env
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var smat := ProceduralSkyMaterial.new()
	# Heavy overcast vintage-anime sky (cool muted slate-cream cloud deck — NO neon!)
	smat.sky_top_color = Color(0.42, 0.45, 0.49)
	smat.sky_horizon_color = Color(0.68, 0.70, 0.71)
	smat.ground_bottom_color = Color(0.24, 0.25, 0.27)
	smat.ground_horizon_color = Color(0.56, 0.58, 0.60)
	smat.sun_angle_max = 12.0
	sky.sky_material = smat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.79, 0.84, 0.92)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	_light_rig.configure(env, "STREET_LOBBY")
	env.fog_enabled = true
	env.fog_light_color = Color(0.64, 0.66, 0.68)
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 9.0
	env.fog_depth_end = 167.0
	env.fog_depth_curve = 0.72
	env.fog_aerial_perspective = 0.18
	env.fog_density = 0.985
	env.fog_sky_affect = 0.55
	env.glow_enabled = false # Restrained vintage cel look — zero cheap bloom!
	we.environment = env
	add_child(we)

	# Overcast diffused sunlight
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.95, 0.94, 0.91)
	sun.light_energy = 0.71
	sun.shadow_blur = 1.65
	sun.directional_shadow_max_distance = 54.0
	sun.shadow_enabled = not OS.has_feature("web")
	sun.rotation_degrees = Vector3(-48, 32, 0)
	add_child(sun)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _lobby_environment == null:
		return
	# Fade out the exterior haze across the glazing instead of fogging the small lobby.
	var rig := camera.get_parent() as CameraRig
	_light_rig.cutaway(rig != null and rig.get_effective_mode() == CameraRig.Mode.ISOMETRIC)
	var at := camera.global_position
	var ahead := smoothstep(4.7,14.0,at.z)
	var aside := smoothstep(11.9,17.0,absf(at.x))
	var behind := 1.0-smoothstep(-27.0,-21.3,at.z)
	var outside := maxf(ahead,maxf(aside,behind))
	var target_density := lerpf(0.20, 0.985, outside)
	_lobby_environment.fog_density = lerpf(_lobby_environment.fog_density, target_density, 1.0 - exp(-delta * 6.0))


func _build_city_street_and_tower_exterior() -> void:
	var mat_sidewalk := CelMaterialFactory.make_arch_material("concrete_wall", Color(0.76, 0.76, 0.74), Color(0.34, 0.36, 0.41), Vector2(0.25, 0.25), true)
	var mat_tower_stone := CelMaterialFactory.make_arch_material("concrete_wall", Color(0.74, 0.73, 0.70), Color(0.32, 0.35, 0.42), Vector2(0.12, 0.12), true)
	var mat_tower_glass := CelMaterialFactory.make_arch_material("metal_plate", Color(0.34, 0.42, 0.48), Color(0.16, 0.22, 0.28), Vector2(0.22, 0.22), true)
	var mat_dark_steel := CelMaterialFactory.make_arch_material("metal_plate", Color(0.22, 0.24, 0.27), Color(0.10, 0.11, 0.14), Vector2(0.5, 0.5), true)

	# One closed physical perimeter and a city that visually continues
	# outside it. The paved shader sits flush with the old approach geometry.
	var backdrop := CITY_BACKDROP.new()
	add_child(backdrop)
	backdrop.build()
	_add_static_box("StreetAsphalt", Vector3(0, -0.169, 25), Vector3(72, 0.28, 40), null)
	_add_static_box("PlazaSidewalk", Vector3(0, -0.04, 12.5), Vector3(44, 0.2, 13.0), mat_sidewalk)
	# Curb edge & crosswalk stripes
	for i in range(-5, 6):
		_add_static_box("Crosswalk_%d" % i, Vector3(i * 1.45, 0.015, 22.8), Vector3(0.72, 0.02, 3.2), mat_sidewalk, false)

	# Streetlamps lining the overcast street
	for sx in [-12.0, -5.5, 5.5, 12.0]:
		_add_static_box("LampPole_%s" % str(sx), Vector3(sx, 2.4, 18.6), Vector3(0.14, 4.8, 0.14), mat_dark_steel)
		_add_static_box("LampHead_%s" % str(sx), Vector3(sx, 4.75, 19.2), Vector3(0.28, 0.12, 0.85), mat_dark_steel, false)

	# =========================================================================
	# THE INFINITE BUILDING: Towering 280m modernist monolith vanishing into fog!
	# =========================================================================
	# Upper tower shaft starting right above the lobby roof (Y = 7.2 .. 285.0)
	_add_static_box("InfiniteTower_Core", Vector3(0, 146.0, -10.5), Vector3(26.0, 278.0, 26.0), mat_tower_glass, false)
	# Iconic vertical brutalist-modernist concrete fins rising endlessly into clouds
	for fx in range(-12, 13, 3):
		_add_static_box("TowerFin_F_%d" % fx, Vector3(fx, 146.0, 2.65), Vector3(0.65, 278.0, 0.95), mat_tower_stone, false)
		_add_static_box("TowerFin_L_%d" % fx, Vector3(-13.1, 146.0, -10.5 + fx), Vector3(0.95, 278.0, 0.65), mat_tower_stone, false)
		_add_static_box("TowerFin_R_%d" % fx, Vector3(13.1, 146.0, -10.5 + fx), Vector3(0.95, 278.0, 0.65), mat_tower_stone, false)
	# Horizontal floor spandrel bands (shows 50+ unmistakable floors soaring into the clouds!)
	var mat_lit_window := CelMaterialFactory.make_arch_material("", Color(0.88, 0.85, 0.74), Color(0.5, 0.5, 0.5), Vector2.ONE, false, false, false, Color(0.92, 0.88, 0.72), 0.55)
	for fl in range(2, 55):
		var fy := 7.2 + fl * 4.4
		_add_static_box("Spandrel_%d" % fl, Vector3(0, fy, 2.55), Vector3(26.8, 0.52, 0.45), mat_tower_stone, false)
		if fl % 3 == 0 or fl == 10 or fl == 23:
			# Subtle illuminated office strips high in the overcast sky
			_add_static_box("LitBand_%d" % fl, Vector3(((fl * 7) % 14) - 7, fy + 1.8, 2.58), Vector3(5.5, 1.35, 0.12), mat_lit_window, false)

	# Monumental Entrance Canopy & Sign: "DISINFEST CORP. / ANNEX TOWER"
	_add_static_box("EntranceCanopy", Vector3(0, 4.45, 7.2), Vector3(11.0, 0.45, 5.2), mat_dark_steel)
	_add_static_box("CanopyCol_L", Vector3(-4.8, 2.2, 9.2), Vector3(0.45, 4.4, 0.45), mat_dark_steel)
	_add_static_box("CanopyCol_R", Vector3(4.8, 2.2, 9.2), Vector3(0.45, 4.4, 0.45), mat_dark_steel)
	_add_label_3d("THE BUILDING  |  REGISTERED: 10F", Vector3(0, 4.95, 9.85), 44, Color(0.92, 0.90, 0.85))


func _build_modernist_lobby() -> void:
	# A still-double-height lobby, with a lower soffit and human-scale reception.
	var lobby_height := 5.85
	var wall_mid := lobby_height * 0.5
	var glass_over_door := 3.44
	var pendant_y := 3.72
	var suspension_height := lobby_height - pendant_y - 0.14
	var mat_marble := CelMaterialFactory.make_arch_material("lobby_marble", Color(0.86, 0.84, 0.80), Color(0.38, 0.39, 0.44), Vector2(0.28, 0.28), true)
	mat_marble.set_shader_parameter("polish", 0.93)
	var mat_wall := CelMaterialFactory.make_arch_material("concrete_wall", Color(0.82, 0.80, 0.76), Color(0.34, 0.36, 0.42), Vector2(0.24, 0.24), true, false, true)
	var mat_walnut := CelMaterialFactory.make_arch_material("wood_walnut", Color(0.64, 0.50, 0.38), Color(0.26, 0.20, 0.18), Vector2(0.35, 0.35), true, false, true)
	var mat_ceiling := CelMaterialFactory.make_arch_material("plaster_wall", Color(0.84, 0.84, 0.82), Color(0.40, 0.42, 0.46), Vector2(0.25, 0.25), true, true, false)
	var mat_steel := CelMaterialFactory.make_arch_material("metal_plate", Color(0.32, 0.34, 0.37), Color(0.15, 0.16, 0.20), Vector2(0.6, 0.6), true)
	var mat_brass := CelMaterialFactory.make_arch_material("metal_plate", Color(0.76, 0.64, 0.40), Color(0.35, 0.28, 0.18), Vector2(0.6, 0.6), true)

	# Lobby polished marble floor & cutaway ceiling
	_add_static_box("LobbyFloor", Vector3(0, -0.05, -8.0), Vector3(24.0, 0.15, 28.0), mat_marble)
	_add_static_box("LobbyCeiling", Vector3(0, lobby_height, -8.0), Vector3(24.4, 0.3, 28.4), mat_ceiling)

	# Left, Right, Back walls (with Isometric cutaway enabled on upper walls!)
	_add_static_box("LobbyWall_L", Vector3(-12.0, wall_mid, -8.0), Vector3(0.5, lobby_height, 28.0), mat_wall)
	# Two real east wall segments and a lintel leave the stair fire door's opening.
	# Lobby wall ends at the exterior of the annex shell, not on its
	# visible inner face; the joints no longer render coplanar surfaces.
	var east_half_gap: float = PHYSICAL_STAIRS.CLEAR_WIDTH * 0.5 + PHYSICAL_STAIRS.WALL_THICKNESS
	var gap_z := -16.5
	var upper_edge := gap_z + east_half_gap
	var lower_edge := gap_z - east_half_gap
	_add_static_box("LobbyEastWallRear", Vector3(12.0,wall_mid,(lower_edge-22.0)*0.5),
		Vector3(0.5,lobby_height,lower_edge+22.0), mat_wall)
	_add_static_box("LobbyEastWallFront", Vector3(12.0,wall_mid,(6.0+upper_edge)*0.5),
		Vector3(0.5,lobby_height,6.0-upper_edge), mat_wall)
	var lintel_height: float = PHYSICAL_STAIRS.DOOR_HEIGHT + 0.05
	_add_static_box("LobbyEastWallStairLintel", Vector3(12.0,(lobby_height+lintel_height)*0.5,gap_z),
		Vector3(0.5,lobby_height-lintel_height,east_half_gap*2.0), mat_wall)
	_add_static_box("LobbyWall_Back", Vector3(0.0, wall_mid, -22.0), Vector3(24.4, lobby_height, 0.5), mat_walnut)

	# Front glass curtain wall with wide 4.2m entrance opening in center!
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.66, 0.78, 0.82, 0.26)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.08
	glass_mat.metallic = 0.15
	_add_static_box("CurtainGlass_L", Vector3(-7.2, wall_mid, 6.0), Vector3(9.6, lobby_height, 0.14), glass_mat)
	_add_static_box("CurtainGlass_R", Vector3(7.2, wall_mid, 6.0), Vector3(9.6, lobby_height, 0.14), glass_mat)
	_add_static_box("CurtainHeader", Vector3(0.0, (lobby_height + glass_over_door) * 0.5, 6.0), Vector3(5.0, lobby_height - glass_over_door, 0.25), mat_steel)
	for mx in [-11.5, -8.5, -5.5, -2.4, 2.4, 5.5, 8.5, 11.5]:
		_add_static_box("Mullion_%s" % str(mx), Vector3(mx, wall_mid, 6.0), Vector3(0.18, lobby_height, 0.28), mat_steel)

	# Architectural colonnade pillars
	for px in [-7.5, 7.5]:
		for pz in [0.5, -7.5, -15.5]:
			_add_static_box("LobbyPillar", Vector3(px, wall_mid, pz), Vector3(0.85, lobby_height, 0.85), mat_wall)

	# A readable hierarchy: cool facade spill, quiet neutral pools, warm reception.
	var ceiling_lens := CelMaterialFactory.make_arch_material("", Color(1.0, 0.91, 0.74), Color(0.48, 0.42, 0.32), Vector2.ONE, false, true, false, Color(1.0, 0.91, 0.74), 0.88)
	for x: float in [-6.2, 0.0, 6.2]:
		for z: float in [2.4, -4.4, -14.6]:
			var is_reception := is_zero_approx(x) and is_equal_approx(z, -4.4)
			_add_static_box("RecessedLens", Vector3(x, lobby_height - 0.20, z), Vector3(1.95, 0.07, 0.39), ceiling_lens, false)
			var light := SpotLight3D.new()
			light.name = "ReceptionKey" if is_reception else "LobbyPractical"
			light.position = Vector3(x, lobby_height - 0.38, z)
			light.rotation_degrees.x = -90.0
			light.light_color = Color(1.0, 0.88, 0.73) if is_reception else Color(0.88, 0.92, 1.0)
			light.light_energy = 2.35 if is_reception else 1.62
			light.spot_range = 13.0 if is_reception else 10.5
			light.spot_angle = 62.0
			light.spot_attenuation = 0.78
			light.shadow_enabled = is_reception and not OS.has_feature("web")
			add_child(light)
			_lobby_lights.append(light)
	var doorway_spill := OmniLight3D.new()
	doorway_spill.name = "FacadeSkylightSpill"
	doorway_spill.position = Vector3(0.0, 3.1, 4.8)
	doorway_spill.light_color = Color(0.72, 0.81, 0.96)
	doorway_spill.light_energy = 0.75
	doorway_spill.omni_range = 9.0
	doorway_spill.omni_attenuation = 1.3
	add_child(doorway_spill)
	var exit_falloff := OmniLight3D.new()
	exit_falloff.name = "StairwellSignSpill"
	exit_falloff.position = Vector3(10.4, 3.15, -16.5)
	exit_falloff.light_color = Color(0.60, 0.84, 0.73)
	exit_falloff.light_energy = 0.48
	exit_falloff.omni_range = 4.6
	add_child(exit_falloff)

	# Side washes graze the concrete columns instead of raising the entire
	# room's ambient level. The canopy and reception keep different whites.
	for side: float in [-1.0, 1.0]:
		var wash := SpotLight3D.new()
		wash.name = "LobbyColumnWash"
		wash.position = Vector3(side * 6.25, lobby_height - 0.31, -6.3)
		wash.light_color = Color("#f2d3ad")
		wash.light_energy = 2.25
		wash.spot_range = 6.9
		wash.spot_angle = 36.0
		wash.spot_attenuation = 0.54
		add_child(wash)
		wash.look_at(Vector3(side * 7.50, 1.40, -7.50))

	# --- RECEPTION DESK & RECEPTIONIST NPC (Centerpiece of the Lobby!) ---
	if not _place_open_prop("reception_counter", Vector3(0.0, 0.02, -4.5), 0.0, Vector2(5.20, 1.15), 1.16, true):
		_add_static_box("ReceptionDesk_Main", Vector3(0.0, 0.56, -4.5), Vector3(5.2, 1.12, 1.15), mat_walnut)
		_add_static_box("ReceptionDesk_Top", Vector3(0.0, 1.14, -4.5), Vector3(5.4, 0.08, 1.28), mat_marble)
	_add_static_box("ReceptionBackWall", Vector3(0.0, 2.55, -7.2), Vector3(6.6, 5.1, 0.35), mat_walnut)
	_add_label_3d("ADMINISTRATIVE RECEPTION\n前台接待处", Vector3(0.0, 3.85, -6.98), 34, Color(0.86, 0.78, 0.62))

	# The signed desk gets an actual task light; it is the first destination from the street.
	_add_static_box("ReceptionPendant", Vector3(0.0, pendant_y, -4.55), Vector3(3.75, 0.13, 0.36), mat_brass, false)
	_add_static_box("ReceptionPendantDiffuser", Vector3(0.0, pendant_y - 0.09, -4.55), Vector3(3.60, 0.045, 0.25), ceiling_lens, false)
	for hook in [-1.55, 1.55]:
		_add_static_box("PendantRod", Vector3(hook, pendant_y + 0.09 + suspension_height * 0.5, -4.55), Vector3(0.036, suspension_height, 0.036), mat_steel, false)
	for slat in [-3.03, -2.89, -2.75, 2.75, 2.89, 3.03]:
		_add_static_box("ReceptionWalnutSlat", Vector3(slat, 2.78, -6.98), Vector3(0.07, 5.34, 0.11), mat_brass, false)
	var task_light := SpotLight3D.new()
	task_light.name = "ReceptionTaskPool"
	task_light.position = Vector3(0, pendant_y - 0.18, -4.55)
	task_light.rotation_degrees.x = -90.0
	task_light.spot_range = 6.4
	task_light.spot_angle = 54.0
	task_light.spot_attenuation = 0.70
	task_light.light_color = Color(1.0, 0.84, 0.65)
	task_light.light_energy = 1.44
	task_light.shadow_blur = 1.55
	task_light.shadow_enabled = not OS.has_feature("web")
	add_child(task_light)
	var sign_wash := SpotLight3D.new()
	sign_wash.name = "ReceptionSignWash"
	sign_wash.position = Vector3(0, 4.92, -5.23)
	sign_wash.spot_range = 4.8
	sign_wash.spot_angle = 55.0
	sign_wash.light_color = Color(1.0, 0.86, 0.69)
	sign_wash.light_energy = 1.36
	add_child(sign_wash)
	sign_wash.look_at(Vector3(0.0, 3.58, -7.04))

	if not _place_open_prop("monitor", Vector3(1.1, 1.18, -4.45), 0.18, Vector2(0.44, 0.39), 0.39):
		_place_prop("res://assets/models/polyhaven/laptop/classic_laptop_1k.gltf", Vector3(1.1, 1.18, -4.45), Vector3(0, PI, 0), 1.0)
	_place_prop("res://assets/models/polyhaven/desk_lamp/desk_lamp_arm_01_1k.gltf", Vector3(-1.6, 1.18, -4.45), Vector3(0, 0.5, 0), 1.0)

	# The supplied rig faces +Z into the approach. Position the stance just
	# behind the rear edge rather than leaving it too far to reach the counter.
	_receptionist = RECEPTION.new()
	_receptionist.name = "ReceptionClerk"
	_receptionist.position = Vector3(0.0, 0.02, -5.20)
	add_child(_receptionist)
	_receptionist.configure()
	_receptionist.badge_transferred.connect(_on_reception_badge_transfer)

	var rec_int := Interactable.new()
	rec_int.name = "ReceptionistInteract"
	rec_int.position = Vector3(0.0, 1.1, -3.5)
	rec_int.kind = "receptionist"
	rec_int.prompt_text = "[E] 与前台接待员交谈" if GameState.has_employee_badge else "[E] 与前台接待员交谈 (领取员工工牌)"
	rec_int.triggered.connect(_on_receptionist_interact)
	add_child(rec_int)
	_reception_prompt = rec_int

	# --- SECURITY TURNSTILE GATES (Z = -10.5, unlocked after receiving Employee Badge!) ---
	for tx in [-4.0, -1.6, 1.6, 4.0]:
		var tg := _place_prop("res://assets/models/props/turnstile_gate.glb", Vector3(tx, 0.02, -10.5), Vector3.ZERO, 1.0)
		if tg:
			_turnstile_wings.append(tg)
	# Invisible glass barrier across turnstiles until badge is collected
	_turnstile_blocker = _add_static_box("TurnstileBlocker", Vector3(0.0, 1.2, -10.5), Vector3(11.0, 2.4, 0.4), null, true)
	# Side partition walls flanking turnstiles
	_add_static_box("SecurityGlass_L", Vector3(-8.6, 1.4, -10.5), Vector3(6.8, 2.8, 0.18), glass_mat)
	_add_static_box("SecurityGlass_R", Vector3(8.6, 1.4, -10.5), Vector3(6.8, 2.8, 0.18), glass_mat)

	# --- LOUNGE AREA (West Wing) with Poly Haven CC0 Chairs & Potted Plants ---
	if not _place_open_prop("lounge_chair", Vector3(-9.6, 0.02, -2.5), 0.45, Vector2(0.97, 0.93), 0.88, true):
		_place_prop("res://assets/models/polyhaven/lounge_chair/modern_arm_chair_01_1k.gltf", Vector3(-9.6, 0.02, -2.5), Vector3(0, 1.2, 0), 1.05)
	if not _place_open_prop("lounge_chair", Vector3(-9.6, 0.02, 1.2), 2.68, Vector2(0.97, 0.93), 0.88, true):
		_place_prop("res://assets/models/polyhaven/lounge_chair/modern_arm_chair_01_1k.gltf", Vector3(-9.6, 0.02, 1.2), Vector3(0, 1.9, 0), 1.05)
	_place_open_prop("coffee_table", Vector3(-9.15, 0.02, -0.62), PI * 0.5, Vector2(0.64, 1.11), 0.46, true)
	_place_prop("res://assets/models/polyhaven/potted_plant/potted_plant_01_1k.gltf", Vector3(-10.6, 0.02, -6.2), Vector3.ZERO, 1.35)
	_place_prop("res://assets/models/polyhaven/potted_plant/potted_plant_01_1k.gltf", Vector3(10.6, 0.02, -6.2), Vector3.ZERO, 1.35)
	_place_prop("res://assets/models/polyhaven/potted_plant/potted_plant_01_1k.gltf", Vector3(-10.5, 0.02, 3.8), Vector3.ZERO, 1.25)
	_place_prop("res://assets/models/polyhaven/potted_plant/potted_plant_01_1k.gltf", Vector3(10.5, 0.02, 3.8), Vector3.ZERO, 1.25)

	# --- FLOOR DIRECTORY BOARD (East Wing) ---
	_add_static_box("DirectoryPedestal", Vector3(9.8, 1.45, -2.0), Vector3(0.25, 2.3, 2.6), mat_steel)
	_add_label_3d("楼层索引 / DIRECTORY\n01F  行政办公区\n05F  物资补给库\n10F  顶层审计厅\n??F  [数据溢出]", Vector3(9.62, 1.75, -2.0), 22, Color(0.90, 0.88, 0.82), Vector3(0, -PI * 0.5, 0))
	var dir_int := Interactable.new()
	dir_int.position = Vector3(8.8, 1.2, -2.0)
	dir_int.prompt_text = "[E] 查看楼层指示牌"
	dir_int.triggered.connect(func(_i, _p):
		GameState.emit_signal("dialogue_requested", "楼层索引牌", "登记备案高度：10 层。但指示牌最上方的金属铭牌已被强行刮去，露出向无限高处延伸的刻痕。", 5.5)
	)
	add_child(dir_int)

	# --- ELEVATOR BANK (Back Wall) ---
	for i in range(3):
		var ex := (float(i) - 1.0) * 4.5
		var lift := DREAM_ELEVATOR.new()
		lift.name = "LiminalLift%d" % i
		lift.position = Vector3(ex, 0.04, -21.34)
		lift.lift_number = i + 1
		lift.set_status("00" if i == 1 else "--", false)
		add_child(lift)
		var elev_int := Interactable.new()
		elev_int.kind = "lift_call"
		elev_int.position = Vector3(ex + 0.92, 1.2, -20.18)
		elev_int.prompt_text = "[E] 呼叫电梯"
		elev_int.triggered.connect(func(_i, _p):
			lift.call_lift()
			AudioManager.play_sfx("intercom_chime", -8.0)
			GameState.emit_signal("dialogue_requested", "电梯控制面板", "楼层数字在往下走，门没有打开。请使用东侧防火楼梯前往 01F。", 4.5)
		)
		add_child(elev_int)
	_add_label_3d("ELEVATOR BANK  |  顶层直达暂停使用", Vector3(0.0, 4.15, -21.35), 26, Color(0.88, 0.72, 0.44))

	# The doorway sits in the now-cut east wall. A real stairwell begins on the other side.
	stairwell = PHYSICAL_STAIRS.new()
	stairwell.name = "EastFireStairwell"
	stairwell.position = Vector3(11.75, 0.025, gap_z)
	stairwell.rotation.y = PI * 0.5
	stairwell.configure(0, 1, 0.5)
	stairwell.set_lock(func() -> bool: return GameState.has_employee_badge,
		"请先在大堂前台领取员工工牌。")
	stairwell.upper_landing_reached.connect(func(next_floor: int): enter_tower_requested.emit(next_floor))
	add_child(stairwell)

	if GameState.has_employee_badge:
		_unlock_turnstiles()


func _on_receptionist_interact(_inter: Interactable, player: Node) -> void:
	if _receptionist.is_handing_badge():
		return
	if not GameState.has_employee_badge:
		if not _receptionist.deliver_to(player as Node3D):
			return
		AudioManager.play_sfx("intercom_chime", -8.0, 1.05)
		_receptionist.speak(GREETING, 8.8)
		GameState.emit_signal("dialogue_requested", "前台接待员", GREETING, 8.8)
	else:
		AudioManager.play_sfx("intercom_chime", -8.0, 1.05)
		_receptionist.speak(REMINDER, 5.9)
		GameState.emit_signal("dialogue_requested", "前台接待员", REMINDER, 5.9)


func _on_reception_badge_transfer() -> void:
	if GameState.has_employee_badge:
		return
	GameState.has_employee_badge = true
	if GameState.get_item_count("employee_badge") == 0:
		GameState.add_item("employee_badge", "员工工牌 (INV-0419)", 1, "badge", "大楼签发的正式入职证件，可通行门禁闸机。")
	AudioManager.play_sfx("item_use", -13.0, 1.10)
	_unlock_turnstiles()
	_reception_prompt.prompt_text = "[E] 与前台接待员交谈"
	# Prompt can be cached while the player stays still at the desk.
	get_tree().call_group("player", "refresh_reception_prompt")


func _unlock_turnstiles() -> void:
	if is_instance_valid(_turnstile_blocker):
		AudioManager.play_door(_turnstile_blocker.global_position - Vector3.UP * .94, true, "metal", -8.0)
		_turnstile_blocker.queue_free()
	GameState.emit_signal("message_logged", "门禁闸机已解锁 — 可前往东侧楼梯间")


func get_surface_at(pos: Vector3) -> String:
	if pos.z >= 6.0:
		return "concrete" if absf(pos.x) <= 22.0 and pos.z <= 19.0 else "asphalt"
	return "tile"


func _add_static_box(node_name: String, pos: Vector3, dims: Vector3, mat: Material, with_col: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	var surface: String = {"StreetAsphalt":"asphalt", "PlazaSidewalk":"concrete", "LobbyFloor":"tile"}.get(node_name, "")
	if not surface.is_empty():
		body.set_meta("audio_surface", surface)
	add_child(body)
	if mat != null:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = dims
		mi.mesh = bm
		mi.material_override = mat
		body.add_child(mi)
	if with_col:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = dims
		cs.shape = bs
		body.add_child(cs)
	return body


func _place_open_prop(id: String, at: Vector3, yaw: float, footprint: Vector2, height: float, solid: bool = false) -> bool:
	footprint = preload("res://src/player/AvatarFurnitureAction.gd").fitted_seat_footprint(id,footprint)
	var prop := OFFICE_PROPS.instantiate(id, footprint, height)
	if prop == null:
		return false
	prop.name = "OpenAsset_" + id
	prop.position = at
	prop.rotation.y = yaw
	add_child(prop)
	if solid:
		var body := StaticBody3D.new()
		body.name = "LobbyFurnitureCollision"
		body.position = at + Vector3.UP * height * 0.5
		body.rotation.y = yaw
		body.collision_layer = 1
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(footprint.x, height, footprint.y)
		preload("res://src/player/AvatarFurnitureAction.gd").tag(body, box.size, id)
		shape.shape = box
		body.add_child(shape)
		add_child(body)
	return true


func _place_prop(res_path: String, pos: Vector3, rot: Vector3, scale_f: float) -> Node3D:
	if not ResourceLoader.exists(res_path):
		return null
	var ps: PackedScene = load(res_path)
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	inst.position = pos
	inst.rotation = rot
	inst.scale = Vector3.ONE * scale_f
	add_child(inst)
	CelMaterialFactory.apply_cel_to_imported_tree(inst, false, 0.0035)
	return inst


func _add_label_3d(txt: String, pos: Vector3, font_size: int, col: Color, rot: Vector3 = Vector3.ZERO) -> void:
	var lb := Label3D.new()
	lb.text = txt
	lb.position = pos
	lb.rotation = rot
	lb.font_size = font_size
	lb.modulate = col
	lb.outline_modulate = Color(0.08, 0.08, 0.09)
	lb.outline_size = 8
	add_child(lb)

