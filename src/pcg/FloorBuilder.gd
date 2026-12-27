class_name FloorBuilder
extends Node3D
var _light_rig := preload("res://src/rendering/PracticalLightRig.gd").new()
const WalkSurface = preload("res://src/audio/WalkSurface.gd")
## Constructs an interactive, cel-shaded 3D Godot floor scene from a deterministic FloorBlueprint.
## Includes:
##   - Poly Haven CC0 textures & 3D furniture + Blender architectural props
##   - Dynamic Isometric cutaway ceilings/walls + Room-by-room Fog-of-War exploration shroud
##   - NavigationRegion3D baked for enemy pathfinding
##   - BuildingAwareness hooks (CCTV cameras, flickering lights, mutating terminals)
##   - AnomalyManager hooks (water ripples, shifting corridors, power breakers)
##   - Clean disposal when transitioning floors (never keeps infinite floors resident in RAM!)

const OFFICE_PROPS = preload("res://src/rendering/OfficePropLibrary.gd")
const DREAM_THEME_ART = preload("res://src/rendering/DreamThemeArt.gd")
const SURREAL_BLACKOUT := preload("res://src/rendering/SurrealBlackout.gd")
const MECHANICAL_SERVICES := preload("res://src/rendering/MechanicalInstallations.gd")
const LOOT_ART = preload("res://src/items/InteractableVisuals.gd")
const PLACEMENT := preload("res://src/rendering/PlacementSurfaces.gd")
const PHYSICAL_STAIRS = preload("res://src/world/PhysicalStairwell.gd")
const FIRE_GATE := preload("res://src/world/FireDoorArt.gd")
const DREAM_ELEVATOR = preload("res://src/world/DreamElevator.gd")
const SUBMERGED_FLOOR = preload("res://src/world/SubmergedFloor.gd")

signal floor_transition_requested(target_floor: int)
signal boss_victory_choice_requested(boss_floor: int)

var blueprint: FloorBlueprint
var theme_data: Dictionary
var spawn_position: Vector3 = Vector3.ZERO
var nav_region: NavigationRegion3D
var cctv_pivots: Array[Node3D] = []
var floor_lights: Array[Light3D] = []
var _ceiling_housings: Array[MeshInstance3D] = []
var _dream_overhead: Array[Node3D] = []
var _runtime_enemies: Array[EnemyBase] = []
var _practicals_cut_away: bool = false
var water_materials: Array[ShaderMaterial] = []
var shift_partitions: Array[Node3D] = []
var fog_shrouds: Dictionary = {} # room_id -> MeshInstance3D
var visited_rooms: Dictionary = {}
var boss_node: EnemyBase = null
var boss_portal_interact: Interactable = null
var _boss_lift: Node3D
var _locked_door_bodies: Dictionary = {} # key_id -> Array[Node3D]
var _prop_cache: Dictionary = {}
var _exit_stair_plan: Dictionary = {}
var _arrival_stair_plan: Dictionary = {}
var _exit_key_id := ""
var stairwell: Node3D
var arrival_stair: Node3D
var submerged_field: Node3D
var surreal_blackout: Node3D
var _boss_stair_authorized := false
var _placement_tops: Array[Dictionary] = []
var _placement_solids: Array[Dictionary] = []


const FACILITY_ART := preload("res://src/pcg/FacilityArt.gd")


# Desktop and direct loads can remain synchronous. Single-thread Web exports
# yield at coarse scene phases and time-slice the largest incremental grid loop.
func build_from_blueprint(bp: FloorBlueprint, player_ref: Node3D, from_stairs: bool = false, staged: bool = false) -> void:
	blueprint = bp
	theme_data = FloorThemes.get_theme(bp.theme_id)
	spawn_position = bp.cell_to_world(bp.spawn_cell, 0.08)

	_plan_stairs(from_stairs)
	_build_environment()
	if staged: await get_tree().process_frame
	await _build_architecture_and_navigation(staged)
	if staged: await get_tree().process_frame
	_build_physical_stairs()
	_build_doors()
	if bp.theme_id == "SUBMERGED":
		submerged_field = SUBMERGED_FLOOR.new()
		submerged_field.name = "Inundation"
		submerged_field.configure(bp, player_ref)
		add_child(submerged_field)
		submerged_field.build(arrival_stair, stairwell, _exit_stair_plan.get("lane", []))
	if staged: await get_tree().process_frame
	await _build_furniture(staged)
	if staged: await get_tree().process_frame
	for room:Dictionary in bp.rooms:
		if room.has("armoury"):
			var depot := preload("res://src/rendering/ArchiveArmoury.gd").new()
			depot.construct(room.armoury)
			nav_region.add_child(depot)
			break
	var stair_wall_cells: Array[Vector2i] = []
	for plan: Dictionary in [_exit_stair_plan, _arrival_stair_plan]:
		if not plan.is_empty() and plan["exterior"]:
			stair_wall_cells.append(plan["wall"])
	_dream_overhead = DREAM_THEME_ART.populate(self, blueprint, stair_wall_cells, player_ref)
	if staged: await get_tree().process_frame
	FACILITY_ART.dress_walls(self, blueprint, stair_wall_cells)
	_dream_overhead.append_array(MECHANICAL_SERVICES.populate(self, blueprint, nav_region, stair_wall_cells))
	if surreal_blackout:
		var wear: Array[Dictionary] = []
		for room in bp.rooms:
			wear.append({"walls":DREAM_THEME_ART._wall_positions(bp,room["rect"],stair_wall_cells)})
		var protected: Array[Vector3] = []
		var lab := get_node_or_null("DreamEcology_SURREAL/AnomalousOptics")
		if lab:
			for station in lab.stations:
				protected.append(station.global_position)
		surreal_blackout.add_spalls(bp,wear,protected)
		_dream_overhead.append_array(surreal_blackout.failures)
	# Bake with permanent furniture, not the removable security doors.
	# This engine operation stays synchronous on the Web no-threads template,
	# but no longer shares its frame with the rest of floor construction.
	if staged: await get_tree().process_frame
	nav_region.bake_navigation_mesh(false)
	if staged: await get_tree().process_frame
	await _build_interactables_and_cctv(staged)
	_build_pickups()
	if staged: await get_tree().process_frame
	_build_enemies(player_ref)
	_build_fog_of_war_shrouds()

	# Reveal starting spawn room immediately
	reveal_room(blueprint.get_room_at(blueprint.spawn_cell.x, blueprint.spawn_cell.y))


func _plan_stairs(from_stairs: bool) -> void:
	var exit_room := blueprint.get_room_at(blueprint.exit_cell.x, blueprint.exit_cell.y)
	_exit_stair_plan = PHYSICAL_STAIRS.find_opening(blueprint, exit_room, blueprint.exit_cell)
	for i in blueprint.interactables:
		if i.get("kind") == "exit_stairwell":
			var props: Dictionary = i.get("data", {})
			_exit_key_id = str(props.get("locked_key_id", ""))
			break
	if from_stairs or blueprint.theme_id == "SUBMERGED":
		var spawn_room := blueprint.get_room_at(blueprint.spawn_cell.x, blueprint.spawn_cell.y)
		_arrival_stair_plan = PHYSICAL_STAIRS.find_opening(blueprint, spawn_room, blueprint.spawn_cell,
			_exit_stair_plan.get("wall", PHYSICAL_STAIRS.NO_CELL), false, PHYSICAL_STAIRS.footprint(blueprint, _exit_stair_plan))


func _build_physical_stairs() -> void:
	_boss_stair_authorized = false
	if not _exit_stair_plan.is_empty():
		stairwell = _attach_stair(_exit_stair_plan, false)
		stairwell.set_lock(func() -> bool:
			if blueprint.theme_id == "BOSS_FLOOR":
				return _boss_stair_authorized
			return _exit_key_id.is_empty() or GameState.has_key(_exit_key_id),
			"上行通道封闭。击败审计官后请从电梯撤离。" if not GameState.demo_floor_allowed(blueprint.floor_number + 1)
				else "击败审计官后，在撤离终端选择继续，然后到此处开门。" if blueprint.theme_id == "BOSS_FLOOR"
				else "需要本层门禁卡 B%02d。" % blueprint.floor_number)
		stairwell.upper_landing_reached.connect(func(next_floor: int):
			if GameState.demo_floor_allowed(next_floor):
				floor_transition_requested.emit(next_floor))
	else:
		push_error("No physical stair placement for floor %d seed %d" % [blueprint.floor_number, blueprint.global_seed])
	if not _arrival_stair_plan.is_empty():
		arrival_stair = _attach_stair(_arrival_stair_plan, true)
		spawn_position = arrival_stair.arrival_position()


func _attach_stair(plan: Dictionary, entering: bool) -> Node3D:
	var dir: Vector2i = plan["dir"]
	var exterior: bool = plan["exterior"]
	var tile: Vector2i = plan["wall"] if exterior else plan["inside"]
	var face := Vector3(dir.x,0,dir.y)
	var annex := PHYSICAL_STAIRS.new()
	annex.name = "ArrivalFireStairs" if entering else "ExitFireStairs"
	annex.position = blueprint.cell_to_world(tile) - face * blueprint.cell_size * 0.5
	annex.rotation.y = atan2(face.x,face.z)
	annex.configure(blueprint.floor_number - (1 if entering else 0),
		blueprint.floor_number if entering else blueprint.floor_number + 1,
		blueprint.cell_size if exterior else 0.0, entering, false,
		blueprint.ceiling_height if exterior else 0.0)
	add_child(annex)
	return annex


func authorize_boss_stairs() -> bool:
	if not GameState.demo_floor_allowed(blueprint.floor_number + 1):
		return false
	if blueprint.theme_id != "BOSS_FLOOR" or not GameState.bosses_defeated.has(blueprint.floor_number):
		return false
	_boss_stair_authorized = true
	return true


func _stair_cut_plan(cell: Vector2i) -> Dictionary:
	for plan in [_exit_stair_plan, _arrival_stair_plan]:
		if not plan.is_empty() and plan["exterior"] and plan["wall"] == cell:
			return plan
	return {}


func _retain_stair_flank_colliders(wall_parent: StaticBody3D, wp: Vector3, direction: Vector2i, cs: float, ch: float) -> void:
	# Keep invisible mass behind the vestibule for physics and the nav bake.
	# The annex owns ALL visible faces of this wall cell. The blueprint's old
	# full-depth side faces sat on exactly the same planes as the annex walls.
	var gap: float = PHYSICAL_STAIRS.CLEAR_WIDTH + PHYSICAL_STAIRS.WALL_THICKNESS * 2.0
	var side_width := (cs - gap) * 0.5
	if side_width <= 0.0:
		return
	var longitudinal_x := direction.x != 0
	var tangent := Vector3.BACK if longitudinal_x else Vector3.RIGHT
	var side_shape := BoxShape3D.new()
	side_shape.size = Vector3(cs, ch, side_width) if longitudinal_x else Vector3(side_width, ch, cs)
	var tile := blueprint.world_to_cell(wp)
	for side: float in [-1.0, 1.0]:
		var collision := CollisionShape3D.new()
		collision.name = "StairFlankBacking_%d_%d_%d" % [tile.x,tile.y,int(side>0.0)]
		collision.shape = side_shape
		collision.position = wp + Vector3.UP * ch * 0.5 + tangent * (gap * 0.5 + side_width * 0.5) * side
		wall_parent.add_child(collision)


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	var fog_col: Color = theme_data.get("fog_color", Color(0.16, 0.18, 0.21))
	env.background_color = fog_col * 0.7
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.77, 0.81, 0.90).lerp(fog_col.lightened(0.48), 0.38)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	_light_rig.configure(env, blueprint.theme_id)
	env.fog_enabled = true
	env.fog_light_color = fog_col
	env.fog_density = float(theme_data.get("fog_density", 0.018)) * 0.88
	env.glow_enabled = false
	if blueprint.theme_id == "SURREAL": SURREAL_BLACKOUT.apply_darkness(env)
	we.environment = env
	add_child(we)

	# Subtle global directional fill so cel shading bands stay razor crisp in Isometric mode too
	var dir_l := DirectionalLight3D.new()
	dir_l.light_color = Color(0.79, 0.85, 0.97)
	dir_l.light_energy = 0.0 if blueprint.theme_id == "SURREAL" else 0.24
	dir_l.rotation_degrees = Vector3(-55, 38, 0)
	dir_l.shadow_enabled = false
	add_child(dir_l)


func _build_architecture_and_navigation(staged: bool = false) -> void:
	var cs := blueprint.cell_size
	var ch := blueprint.ceiling_height
	var shadow_tint: Color = theme_data.get("shadow_tint", Color(0.32, 0.34, 0.40))

	var mat_floor := CelMaterialFactory.make_arch_material(
		str(theme_data.get("floor_tex", "office_carpet")),
		theme_data.get("floor_tint", Color(0.65, 0.63, 0.60)),
		shadow_tint, Vector2(0.35, 0.35), true, false, false
	)
	if blueprint.theme_id in ["POOL", "COMMERCIAL", "DATACENTER", "BOSS_FLOOR"]:
		mat_floor.set_shader_parameter("polish", 0.73 if blueprint.theme_id != "DATACENTER" else 0.46)
	elif theme_data.get("floor_tex") == "office_carpet":
		mat_floor.set_shader_parameter("carpet_nap", 1.0)
	var mat_wall := CelMaterialFactory.make_arch_material(
		str(theme_data.get("wall_tex", "plaster_wall")),
		theme_data.get("wall_tint", Color(0.84, 0.82, 0.78)),
		shadow_tint, Vector2(0.32, 0.32), true, false, true
	)
	var mat_ceil := CelMaterialFactory.make_arch_material(
		str(theme_data.get("ceiling_tex", "concrete_wall")),
		theme_data.get("ceiling_tint", Color(0.75, 0.75, 0.73)),
		shadow_tint, Vector2(0.30, 0.30), true, true, false
	)
	# Keep the architecture's real collision and navigation. Greenhouse
	# projection replaces only the wall and ceiling light/material response.
	if blueprint.theme_id == "GREENHOUSE" and ResourceLoader.exists(DREAM_THEME_ART.MEADOW_PATH):
		mat_wall = DREAM_THEME_ART.greenhouse_surface(blueprint, false)
		mat_ceil = DREAM_THEME_ART.greenhouse_surface(blueprint, true)
	elif blueprint.theme_id == "SURREAL":
		mat_wall = SURREAL_BLACKOUT.material_for(0)
		mat_ceil = SURREAL_BLACKOUT.material_for(1)
		mat_floor = SURREAL_BLACKOUT.material_for(2)
	elif DREAM_THEME_ART.SETPIECE.supports(blueprint.theme_id):
		mat_wall = DREAM_THEME_ART.SETPIECE.material_for(blueprint, false)
		mat_ceil = DREAM_THEME_ART.SETPIECE.material_for(blueprint, true)
	var mat_corridor := CelMaterialFactory.make_arch_material(
		"concrete_wall", Color(0.62, 0.62, 0.60), shadow_tint, Vector2(0.35, 0.35), true, false, false
	)
	var mat_anomaly := CelMaterialFactory.make_arch_material(
		"lobby_marble", Color(0.56, 0.48, 0.58), Color(0.22, 0.16, 0.28), Vector2(0.4, 0.4), true, false, false, Color(0.32, 0.22, 0.38), 0.25
	)

	if blueprint.theme_id == "SURREAL":
		mat_corridor = mat_floor
		mat_anomaly = mat_floor

	# NavigationRegion3D holds floor & wall static geometry for clean navmesh baking
	nav_region = NavigationRegion3D.new()
	nav_region.name = "FloorNavigation"
	add_child(nav_region)

	# Use MultiMeshInstance3D for floor tiles, walls, and ceilings (Apple Silicon fast instancing!)
	var floor_xforms: Array[Transform3D] = []
	var service_tiles: Array[Transform3D] = []
	var special_finish := {"wood":[], "grass":[], "dirt":[]}
	var corr_xforms: Array[Transform3D] = []
	var wall_xforms: Array[Transform3D] = []
	var ceil_xforms: Array[Transform3D] = []
	var water_xforms: Array[Transform3D] = []
	var water_edges: Array[Color] = []
	var anom_xforms: Array[Transform3D] = []

	var floor_body := StaticBody3D.new()
	floor_body.name = "FloorWalkableCol"
	floor_body.collision_layer = 1
	nav_region.add_child(floor_body)

	var wall_body := StaticBody3D.new()
	wall_body.name = "FloorWallCol"
	wall_body.collision_layer = 1
	nav_region.add_child(wall_body)

	var tile_box := BoxShape3D.new()
	tile_box.size = Vector3(cs, 0.2, cs)
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(cs, ch, cs)

	var batch_started := Time.get_ticks_usec()
	for y in range(blueprint.grid_h):
		if staged and Time.get_ticks_usec()-batch_started >= 5000:
			await get_tree().process_frame
			batch_started = Time.get_ticks_usec()
		for x in range(blueprint.grid_w):
			var c := blueprint.get_cell(x, y)
			if c == FloorBlueprint.CellType.VOID:
				continue
			var wp := blueprint.cell_to_world(Vector2i(x, y), 0.0)
			if c == FloorBlueprint.CellType.WALL:
				var cut := _stair_cut_plan(Vector2i(x,y))
				if not cut.is_empty():
					_retain_stair_flank_colliders(wall_body, wp, cut["dir"], cs, ch)
					continue
				wall_xforms.append(Transform3D(Basis.IDENTITY, wp + Vector3(0.0, ch * 0.5, 0.0)))
				var wcs := CollisionShape3D.new()
				wcs.shape = wall_box
				wcs.position = wp + Vector3(0.0, ch * 0.5, 0.0)
				wall_body.add_child(wcs)
			else:
				if not (Vector2i(x,y) in _exit_stair_plan.get("lane", [])):
					ceil_xforms.append(Transform3D(Basis.IDENTITY, wp + Vector3(0.0, ch + 0.1, 0.0)))
				var fcs := CollisionShape3D.new()
				fcs.shape = tile_box
				fcs.position = wp + Vector3(0.0, -0.1, 0.0)
				floor_body.add_child(fcs)

				if c == FloorBlueprint.CellType.CORRIDOR or c == FloorBlueprint.CellType.DOOR:
					corr_xforms.append(Transform3D(Basis.IDENTITY, wp + Vector3(0.0, -0.1, 0.0)))
				elif c == FloorBlueprint.CellType.WATER:
					floor_xforms.append(Transform3D(Basis.IDENTITY, wp + Vector3(0.0, -0.18, 0.0)))
					water_xforms.append(Transform3D(Basis.IDENTITY, wp + Vector3(0.0, 0.05, 0.0)))
					# Four boundary bits leave shared interior edges completely seamless.
					water_edges.append(Color(
						float(blueprint.get_cell(x - 1, y) != FloorBlueprint.CellType.WATER),
						float(blueprint.get_cell(x + 1, y) != FloorBlueprint.CellType.WATER),
						float(blueprint.get_cell(x, y - 1) != FloorBlueprint.CellType.WATER),
						float(blueprint.get_cell(x, y + 1) != FloorBlueprint.CellType.WATER)))
				elif c == FloorBlueprint.CellType.ANOMALY:
					anom_xforms.append(Transform3D(Basis.IDENTITY, wp + Vector3(0.0, -0.1, 0.0)))
				else:
					var tile := Transform3D(Basis.IDENTITY, wp + Vector3(0.0, -0.1, 0.0))
					var finish := WalkSurface.at_cell(blueprint, Vector2i(x,y), "")
					if finish == "tile" and _service_floor_at(x, y):
						service_tiles.append(tile)
					elif special_finish.has(finish):
						special_finish[finish].append(tile)
					else:
						floor_xforms.append(tile)

	var service_tile_mat := CelMaterialFactory.make_arch_material("pool_tile", Color(0.69, 0.72, 0.69), shadow_tint, Vector2(0.36, 0.36), true)
	_spawn_multimesh(nav_region, "MM_ServiceTiles", Vector3(cs, 0.2, cs), service_tiles, service_tile_mat)
	for kind in special_finish:
		var finish_tiles: Array[Transform3D] = []
		finish_tiles.assign(special_finish[kind])
		if finish_tiles.is_empty():
			continue
		var finish_mat := CelMaterialFactory.make_arch_material("", Color(0.92, 0.94, 0.93), shadow_tint, Vector2(0.57, 0.57), true)
		var tex: String = "boards" if kind == "wood" else kind
		finish_mat.set_shader_parameter("albedo_texture", load("res://assets/textures/player_surfaces/" + tex + ".png"))
		_spawn_multimesh(nav_region, "MM_WalkSurface_" + kind, Vector3(cs, 0.2, cs), finish_tiles, finish_mat)
	_spawn_multimesh(nav_region, "MM_Floor", Vector3(cs, 0.2, cs), floor_xforms, mat_floor)
	_spawn_multimesh(nav_region, "MM_Corridor", Vector3(cs, 0.2, cs), corr_xforms, mat_corridor)
	_spawn_multimesh(nav_region, "MM_AnomalyFloor", Vector3(cs, 0.2, cs), anom_xforms, mat_anomaly)
	_spawn_multimesh(nav_region, "MM_Walls", Vector3(cs, ch, cs), wall_xforms, mat_wall)
	_spawn_multimesh(self, "MM_Ceiling", Vector3(cs, 0.2, cs), ceil_xforms, mat_ceil)
	if not water_xforms.is_empty():
		var mat_water := CelMaterialFactory.make_water_material()
		mat_water.set_meta("shallow_blueprint", blueprint)
		mat_water.set_shader_parameter("cell_pitch", cs)
		water_materials.append(mat_water)
		var plane_mesh := PlaneMesh.new()
		plane_mesh.size = Vector2(cs, cs)
		_spawn_multimesh_custom(self, "MM_Water", plane_mesh, water_xforms, mat_water, water_edges)

	_build_practical_lights(ch)

	# Shifting corridor partitions if SHIFTING_CORRIDOR anomaly is active (non-blocking decorative flank barriers)
	if blueprint.active_anomalies.has("SHIFTING_CORRIDOR"):
		for i in range(mini(2, blueprint.rooms.size() - 1)):
			var r: Dictionary = blueprint.rooms[i + 1]
			var rect: Rect2i = r["rect"]
			var ppos := Vector3((rect.position.x + 1.5) * cs, -3.6, (rect.position.y + 1.5) * cs)
			var part := StaticBody3D.new()
			part.position = ppos
			var mi := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(1.6, ch - 0.3, 0.25)
			mi.mesh = b
			mi.material_override = mat_wall
			mi.position.y = (ch - 0.3) * 0.5
			part.add_child(mi)
			var csh := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = b.size
			csh.shape = bs
			csh.position.y = (ch - 0.3) * 0.5
			part.add_child(csh)
			add_child(part)
			shift_partitions.append(part)

	# Bake NavigationMesh cleanly matching Godot default NavigationMap voxel sizes (0.25/0.25 -> zero warnings)
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.50
	nav_mesh.agent_height = 1.75
	nav_mesh.agent_max_climb = 0.25
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_region.navigation_mesh = nav_mesh


func _build_practical_lights(ch: float) -> void:
	if blueprint.theme_id == "SURREAL":
		surreal_blackout = SURREAL_BLACKOUT.new()
		surreal_blackout.name = "SurrealBlackout"
		add_child(surreal_blackout)
		surreal_blackout.build_lamps(blueprint, _exit_stair_plan.get("lane",[]))
		return
	var tint: Color = theme_data.get("light_color", Color(0.95, 0.93, 0.86))
	var energy: float = theme_data.get("light_energy", 1.45)
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.21, 0.22, 0.23)
	shell.roughness = 0.84
	var diffuser := CelMaterialFactory.make_arch_material("", tint, tint.darkened(0.5), Vector2.ONE, false, true, false, tint, 0.82)
	var exit_tint := Color(0.70, 0.86, 0.78)
	var exit_diffuser := CelMaterialFactory.make_arch_material("", exit_tint, exit_tint.darkened(0.5), Vector2.ONE, false, true, false, exit_tint, 0.82)
	for room in blueprint.rooms:
		var center: Vector2i = room["center"]
		var is_exit: bool = room["is_exit"]
		var rect: Rect2i = room["rect"]
		var spread := clampf(float(maxi(rect.size.x, rect.size.y)) * blueprint.cell_size * 0.66, 7.0, 11.5)
		var room_tint := tint
		var room_energy := energy
		if room.room_type == "morgue":
			room_tint=Color("#acccc8")
		elif room.room_type=="interrogation_room":
			room_tint=Color("#dec097")
			room_energy*=.82
			spread*=.84
		elif room.room_type=="isolation_suite":
			room_tint=Color("#a8c9c2")
			room_energy*=.87
		var room_diffuser := diffuser
		if room_tint!=tint:
			room_diffuser=CelMaterialFactory.make_arch_material("",room_tint,room_tint.darkened(.5),Vector2.ONE,false,true,false,room_tint,.75)
		_place_practical(blueprint.cell_to_world(center, ch), exit_tint if is_exit else room_tint,
			room_energy * (1.35 if is_exit else 1.18), spread, bool(room["is_spawn"]) or is_exit,
			shell, exit_diffuser if is_exit else room_diffuser, 0.0)
		# Broad rooms used to have a single pool on the avatar and flat grey
		# perimeter walls. Add an offset bank over the far desks, not the spawn.
		if rect.size.y >= 5 and rect.size.x >= 4 and not is_exit:
			var bay := Vector2i(center.x - 1, rect.position.y)
			if blueprint.get_room_at(bay.x, bay.y) == room["id"] and not bay in _exit_stair_plan.get("lane", []):
				var bank := blueprint.cell_to_world(bay, ch)
				bank.z += 0.10
				_place_practical(bank, tint.lerp(Color("#bedad9"), 0.32),
					energy * 1.32, minf(spread, 6.6), false, shell, diffuser, 0.0)
				var wash := floor_lights.back() as SpotLight3D
				wash.rotation_degrees.x = -71.0
				wash.spot_angle = 62.0
				wash.spot_attenuation = 0.66
	# Illuminate corridors just enough to show the next junction, without marking loot or granting vision in the fog.
	# Deterministic spacing and a fixed cap keep many dynamic lights from collecting in one camera cluster.
	var used: Array[Vector2i] = []
	var corridor_tint := tint.lerp(Color(0.72, 0.84, 0.94), 0.42)
	var corridor_panel := CelMaterialFactory.make_arch_material("", corridor_tint, corridor_tint.darkened(0.6), Vector2.ONE, false, true, false, corridor_tint, 0.64)
	for z in range(1, blueprint.grid_h - 1):
		if used.size() >= 14:
			break
		for x in range(1, blueprint.grid_w - 1):
			if used.size() >= 14:
				break
			if blueprint.get_cell(x, z) != FloorBlueprint.CellType.CORRIDOR:
				continue
			var tile := Vector2i(x, z)
			var nearby := false
			for other in used:
				if other.distance_squared_to(tile) < 16:
					nearby = true
					break
			if nearby:
				continue
			used.append(tile)
			var long_x := blueprint.get_cell(x - 1, z) == FloorBlueprint.CellType.CORRIDOR or blueprint.get_cell(x + 1, z) == FloorBlueprint.CellType.CORRIDOR
			_place_practical(blueprint.cell_to_world(tile, ch), corridor_tint, energy * 0.66,
				6.1, false, shell, corridor_panel, 0.0 if long_x else PI * 0.5)


func _place_practical(at: Vector3, tint: Color, energy: float, light_range: float, shadows: bool, shell: Material, diffuser: Material, yaw: float) -> void:
	var fixture := Node3D.new()
	fixture.name = "CeilingPractical"
	fixture.position = at
	fixture.rotation.y = yaw
	add_child(fixture)
	var housing := MeshInstance3D.new()
	housing.name = "FixtureHousing"
	var housing_mesh := BoxMesh.new()
	housing_mesh.size = Vector3(1.56, 0.10, 0.39)
	housing.mesh = housing_mesh
	housing.material_override = shell
	housing.position.y = -0.055
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ceiling_housings.append(housing)
	fixture.add_child(housing)
	var cover := MeshInstance3D.new()
	cover.name = "FixtureDiffuser"
	var cover_mesh := BoxMesh.new()
	cover_mesh.size = Vector3(1.43, 0.034, 0.29)
	cover.mesh = cover_mesh
	cover.position.y = -0.118
	cover.material_override = diffuser
	cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fixture.add_child(cover)
	var light := SpotLight3D.new()
	light.name = "PracticalLight"
	light.position.y = -0.17
	light.rotation_degrees.x = -90.0
	light.spot_range = light_range
	light.spot_angle = 67.0
	light.spot_attenuation = 1.1
	light.spot_angle_attenuation = 1.0
	light.light_color = tint
	light.light_energy = energy
	light.shadow_blur = 1.35
	light.shadow_normal_bias = 0.38
	light.shadow_enabled = shadows and not OS.has_feature("web")
	light.set_meta("base_energy", energy)
	fixture.add_child(light)
	floor_lights.append(light)


func _build_doors() -> void:
	var mat_frame := CelMaterialFactory.make_arch_material("metal_plate", Color(0.28, 0.30, 0.33), Color(0.14, 0.15, 0.18), Vector2(0.5, 0.5), true)
	var covered := {}
	for dr in blueprint.doors:
		var key_id := str(dr["locked_key_id"])
		if key_id.is_empty():
			continue
		var plan := FIRE_GATE.aperture(blueprint,dr)
		var barrier := FIRE_GATE.new()
		barrier.name = "StairAccessFireDoor"
		add_child(barrier)
		var top := SUBMERGED_FLOOR.CORRIDOR_CEILING if blueprint.theme_id=="SUBMERGED" else blueprint.ceiling_height
		barrier.fit(blueprint,plan,nav_region,top)
		for cell in plan.cells:
			covered[cell] = true
		var inter := Interactable.new()
		inter.position = barrier.position - Vector3.UP*.15
		inter.kind = "locked_door"
		inter.prompt_text = "[E] 刷门禁卡解锁安全门"
		inter.data = {"key_id": key_id, "barrier": barrier}
		inter.triggered.connect(_on_locked_door_interact)
		add_child(inter)

	for dr in blueprint.doors:
		if covered.has(dr.cell):
			continue
		var wp := blueprint.cell_to_world(dr["cell"], 0.0)
		var horiz: bool = dr["horizontal"]
		var rot_y := 0.0 if horiz else PI * 0.5

		# Architectural doorframe lintel
		var frame := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(blueprint.cell_size, 0.35, 0.26)
		frame.mesh = fm
		frame.material_override = mat_frame
		frame.position = wp + Vector3(0.0, blueprint.ceiling_height - 0.4, 0.0)
		frame.rotation.y = rot_y
		add_child(frame)


func _on_locked_door_interact(inter: Interactable, actor: Node) -> void:
	var key_id := str(inter.data.get("key_id", ""))
	if GameState.has_key(key_id):
		AudioManager.play_door(inter.global_position - Vector3.UP * .94, true, "metal", -6.0)
		var barrier: FIRE_GATE = inter.data.get("barrier")
		if is_instance_valid(barrier):
			barrier.open_away_from(actor)
		inter.enabled = false
		GameState.emit_signal("message_logged", "门禁卡验证通过 — 上行通道安全门已开启")
	else:
		AudioManager.play_sfx("ui_click", -6.0, 0.55)
		GameState.emit_signal("dialogue_requested", "安全门禁", "需要本层门禁卡 (B%02d) 才能解锁。请先搜寻本层办公区域。" % blueprint.floor_number, 4.0)


func _build_furniture(staged: bool = false) -> void:
	var prop_paths := {
		"office_desk": "res://assets/models/polyhaven/office_desk/metal_office_desk_1k.gltf",
		"lounge_chair": "res://assets/models/polyhaven/lounge_chair/modern_arm_chair_01_1k.gltf",
		"desk_lamp": "res://assets/models/polyhaven/desk_lamp/desk_lamp_arm_01_1k.gltf",
		"laptop": "res://assets/models/polyhaven/laptop/classic_laptop_1k.gltf",
		"potted_plant": "res://assets/models/polyhaven/potted_plant/potted_plant_01_1k.gltf",
		"storage_rack": "res://assets/models/polyhaven/storage_rack/worn_metal_rack_1k.gltf",
		"filing_cabinet": "res://assets/models/props/filing_cabinet.glb",
		"server_rack": "res://assets/models/props/server_rack.glb",
		"printer_unit": "res://assets/models/props/printer_unit.glb",
	}
	var wall_tint: Color = theme_data.get("wall_tint", Color(0.68, 0.67, 0.64))
	var wall_shadow: Color = theme_data.get("shadow_tint", Color(0.28,0.30,0.35))
	var wall_tex: String = theme_data.get("wall_tex","concrete_wall")
	var mat_pillar := CelMaterialFactory.make_arch_material(wall_tex, wall_tint, wall_shadow, Vector2(.32,.32), true, false, true)
	var mat_pillar_trim := CelMaterialFactory.make_arch_material(wall_tex, wall_tint.darkened(.15), wall_shadow, Vector2(.32,.32), true, false, true)
	var facility_art := FACILITY_ART.new()
	var mat_wood := CelMaterialFactory.make_arch_material("wood_walnut", Color(0.62, 0.50, 0.38), Color(0.25, 0.20, 0.18), Vector2(0.5, 0.5), true)

	# Keep the original order within each phase; floorpieces must exist
	# before we try to position tabletop copies on their actual geometry.
	var ordered: Array[Dictionary] = []
	var raised: Array[Dictionary] = []
	for f in blueprint.furniture:
		if Vector3(f["pos"]).y > .25 and str(f["kind"]) in ["laptop","desk_lamp","desktop_prop"] 				and not (f["kind"] == "desk_lamp" and is_instance_valid(submerged_field)):
			raised.append(f)
		else:
			ordered.append(f)
	ordered.append_array(raised)
	var batch_started := Time.get_ticks_usec()
	for f in ordered:
		if staged and Time.get_ticks_usec() - batch_started >= 5000:
			await get_tree().process_frame
			batch_started = Time.get_ticks_usec()
		var kind: String = str(f["kind"])
		var pos: Vector3 = f["pos"]
		var rot_y: float = float(f["rot_y"])
		var sz: Vector2 = f["size"]
		if kind == "kitchen_unit":
			# Mirrors the baked counter footprint assembled by DreamThemeArt.
			_add_furniture_hull(pos, rot_y, sz, float(f.height))
			continue
		if FACILITY_ART.HEIGHT.has(kind):
			var fixture := facility_art.build_fixture(kind)
			fixture.position=pos
			fixture.rotation.y=rot_y
			fixture.set_meta("facility_kind",kind)
			add_child(fixture)
			_add_furniture_hull(pos,rot_y,sz,float(FACILITY_ART.HEIGHT[kind]))
			continue
		if kind == "laptop":
			var shares_terminal := false
			for terminal in blueprint.interactables:
				if terminal["kind"] == "office_terminal" and Vector3(terminal["pos"]).distance_to(pos) < 0.42:
					shares_terminal = true
					break
			if shares_terminal:
				continue

		var floats: bool = is_instance_valid(submerged_field) and submerged_field.can_float_kind(kind)
		var new_model := ""
		var fit := sz * 0.85
		var model_height := 1.1
		match kind:
			"filing_cabinet":
				new_model = "filing_cabinet"
				fit.y = minf(fit.y, 0.44)
				model_height = 1.34
			"lounge_chair":
				new_model = "chair" if blueprint.theme_id == "OFFICE" and posmod(int(f["room_id"]), 3) != 0 else "lounge_chair"
				model_height = 0.98 if new_model == "chair" else 0.92
			"conference_table":
				new_model = "conference_table"
				model_height = 0.80
			"server_rack":
				new_model = "server_rack"
				model_height = 1.93
			"printer_unit":
				new_model = "printer"
				model_height = 0.88
			"laptop":
				# Some desks still use the original laptop; the CRTs are placed deterministically.
				var cell := blueprint.world_to_cell(pos)
				if pos.y > 0.60 and posmod(cell.x + cell.y + blueprint.floor_number, 3) == 0:
					new_model = "monitor"
					model_height = 0.33
		if f.get("dress_plan", false):
			new_model = str(f.get("asset_id", new_model))
			fit = sz * 0.94
			model_height = float(f.get("height", model_height))
		var surface: Dictionary = {}
		var mounted: Dictionary = {}
		var wall_fixture := kind in ["restroom_sink","hand_dryer"]
		if wall_fixture:
			mounted = PLACEMENT.actual_wall(blueprint,pos,rot_y,fit.x*.46,_placement_wall_exclusions())
			if not mounted.is_empty():
				pos = Vector3(mounted.point) + Vector3(mounted.normal) * (fit.y*.5 + .014)
		if Vector3(f["pos"]).y > .25 and kind in ["laptop","desk_lamp","desktop_prop"] and not floats:
			surface = _placement_surface_at(pos, int(f["room_id"]))
			if surface.is_empty():
				continue # missing desk / no support: there is no orphan prop.
		if not new_model.is_empty():
			fit = preload("res://src/player/AvatarFurnitureAction.gd").fitted_seat_footprint(new_model,fit)
			var upgraded := OFFICE_PROPS.instantiate(new_model, fit, model_height)
			if upgraded != null:
				upgraded.name = "OpenAsset_" + new_model
				upgraded.position = pos
				upgraded.rotation.y = rot_y
				add_child(upgraded)
				if not surface.is_empty():
					PLACEMENT.lower_to(upgraded,float(surface.height))
					upgraded.set_meta("support_height",float(surface.height))
					preload("res://src/player/AvatarFurnitureAction.gd").mark_topper(upgraded, PLACEMENT.visual_bounds(upgraded))
				if wall_fixture:
					_finish_vanity_fixture(upgraded, kind, mounted, fit)
				if not floats:
					_register_placement_top(upgraded,kind,new_model,int(f["room_id"]))
				if floats:
					submerged_field.float_prop(upgraded)
				elif kind != "laptop" and f.get("solid", true):
					_add_furniture_hull(pos, rot_y, fit, model_height, new_model if not is_instance_valid(submerged_field) else "")
				continue

		if kind in ["pool_pillar","load_column"]:
			var body := StaticBody3D.new()
			body.position = pos + Vector3(0.0, blueprint.ceiling_height * 0.5, 0.0)
			body.collision_layer = 1
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(sz.x - .052, blueprint.ceiling_height, sz.y - .052)
			mi.mesh = bm
			mi.material_override = mat_pillar
			body.name = "LoadColumn" if kind=="load_column" else "PoolPillar"
			body.set_meta("support_column",true)
			for h: float in [.075,blueprint.ceiling_height-.067]:
				var collar := MeshInstance3D.new()
				var collar_mesh := BoxMesh.new()
				collar_mesh.size=Vector3(sz.x,.144,sz.y)
				collar.mesh=collar_mesh
				collar.material_override=mat_pillar_trim
				collar.position.y=h-blueprint.ceiling_height*.5
				body.add_child(collar)
			body.add_child(mi)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(sz.x,blueprint.ceiling_height,sz.y)
			cs.shape = bs
			body.add_child(cs)
			_placement_solids.append({"pos":pos,"yaw":rot_y,"width":sz})
			nav_region.add_child(body)
			continue
		elif kind == "conference_table":
			var body := StaticBody3D.new()
			body.position = pos + Vector3(0.0, 0.40, 0.0)
			body.collision_layer = 1
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(sz.x, 0.80, sz.y)
			mi.mesh = bm
			mi.material_override = mat_wood
			body.add_child(mi)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = bm.size
			cs.shape = bs
			body.add_child(cs)
			nav_region.add_child(body)
			continue

		var path: String = prop_paths.get(kind, "")
		if path != "" and ResourceLoader.exists(path):
			var ps: PackedScene = _get_cached_scene(path)
			if ps:
				var inst := ps.instantiate() as Node3D
				inst.position = pos
				inst.rotation.y = rot_y
				add_child(inst)
				CelMaterialFactory.apply_cel_to_imported_tree(inst, false, 0.003)
				var visible_box := PLACEMENT.visual_bounds(inst)
				if not surface.is_empty():
					PLACEMENT.lower_to(inst,float(surface.height))
					inst.set_meta("support_height",float(surface.height))
					preload("res://src/player/AvatarFurnitureAction.gd").mark_topper(inst, visible_box)
				if not floats:
					_register_placement_top(inst,kind,"",int(f["room_id"]))
				# Add clean collision hull for solid ground furniture (skip desk-top laptop/lamp)
				if floats:
					submerged_field.float_prop(inst)
				elif kind not in ["laptop", "desk_lamp"] and f.get("solid", true):
					var collision_height := visible_box.end.y if kind == "office_desk" and visible_box.has_surface() else float(f.get("height", 1.1))
					_add_furniture_hull(pos, rot_y, sz * 0.85, collision_height, kind if not is_instance_valid(submerged_field) else "")


func _add_furniture_hull(pos: Vector3, yaw: float, footprint: Vector2, height: float, profile: String = "") -> void:
	_placement_solids.append({"pos":pos,"yaw":yaw,"width":footprint})
	var body := StaticBody3D.new()
	body.name = "FurnitureCollision"
	body.position = pos + Vector3(0.0, height * 0.5, 0.0)
	body.rotation.y = yaw
	body.collision_layer = 1
	var collision := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(footprint.x, height, footprint.y)
	preload("res://src/player/AvatarFurnitureAction.gd").tag(body, bounds.size, profile)
	collision.shape = bounds
	body.add_child(collision)
	nav_region.add_child(body)


func _placement_wall_exclusions() -> Array[Vector2i]:
	var cutouts: Array[Vector2i] = []
	for plan in [_exit_stair_plan, _arrival_stair_plan]:
		if plan.get("exterior",false):
			cutouts.append(plan["wall"])
	return cutouts


func _finish_vanity_fixture(node: Node3D, kind: String, mounted: Dictionary, fit: Vector2) -> void:
	var support := "wall" if not mounted.is_empty() else "floor"
	node.set_meta("fixture_support",support)
	if not mounted.is_empty():
		node.set_meta("wall_support",mounted.point)
	if kind == "restroom_sink":
		PLACEMENT.lower_to(node, PLACEMENT.floor_top(blueprint,node.position))
		PLACEMENT.finish_vanity(node, not mounted.is_empty())
	elif mounted.is_empty():
		var h := node.position.y - PLACEMENT.floor_top(blueprint,node.position)
		PLACEMENT.box_prop(node,"DryerMountingPost",Vector3(0,-h*.5+.023,-fit.y*.44),
			Vector3(.116,h+.047,.083),Color("#73877f"),.42)
		PLACEMENT.box_prop(node,"DryerFloorPlate",Vector3(0,-h+.012,-fit.y*.28),
			Vector3(.28,.024,.31),Color("#4e6660"),.36)


func _register_placement_top(node: Node3D, kind: String, asset_id: String, room_id: int) -> void:
	if kind not in ["office_desk","conference_table"] or asset_id in ["hotel_bed","planter_box"]:
		return
	var mesh_box := PLACEMENT.visual_bounds(node)
	if not mesh_box.has_surface():
		return
	var top := node.position.y + mesh_box.end.y
	if top > 1.25 or top < .18:
		return
	_placement_tops.append({"frame":node.transform,"bounds":mesh_box,"height":top,"room":room_id})


func _placement_surface_at(at: Vector3, room_id: int, inset: float = .022) -> Dictionary:
	var chosen: Dictionary = {}
	for top in _placement_tops:
		if int(top.room) != room_id:
			continue
		var p := Transform3D(top.frame).affine_inverse() * at
		var r: AABB = top.bounds
		if p.x >= r.position.x+inset and p.x <= r.end.x-inset and p.z >= r.position.z+inset and p.z <= r.end.z-inset:
			if chosen.is_empty() or float(chosen.height) < float(top.height):
				chosen = top
	return chosen


func _placement_floor_clear(at: Vector3, margin: float) -> bool:
	var cell := blueprint.world_to_cell(at)
	if not blueprint.is_walkable(cell.x,cell.y):
		return false
	for solid in _placement_solids:
		var local := (at-Vector3(solid.pos)).rotated(Vector3.UP,-float(solid.yaw))
		var r := Vector2(solid.width)*.5 + Vector2.ONE*margin
		if absf(local.x) < r.x and absf(local.z) < r.y:
			return false
	return true


func _loot_support(at: Vector3, room_id: int) -> Dictionary:
	var table := _placement_surface_at(at,room_id,.15)
	if not table.is_empty():
		return {"pos":Vector3(at.x,float(table.height),at.z),"kind":"table"}
	if not _placement_floor_clear(at,.14):
		var cell := blueprint.world_to_cell(at)
		var nearest := Vector3.INF
		var least := INF
		# Search in increasing grid offsets without crossing into a neighboring
		# locked room; access-card progression remains the original solution.
		for j in range(-6,7):
			for i in range(-6,7):
				var p := at + Vector3(.235*i,0,.235*j)
				var c := blueprint.world_to_cell(p)
				if blueprint.get_room_at(c.x,c.y)!=room_id or not _placement_floor_clear(p,.14):
					continue
				var dist := Vector2(i,j).length_squared()
				if dist < least:
					least = dist
					nearest = p
		if nearest.is_finite():
			at = nearest
		elif blueprint.is_walkable(cell.x,cell.y) == false:
			at = blueprint.cell_to_world(blueprint.rooms[room_id]["center"]) if room_id >= 0 and room_id < blueprint.rooms.size() else at
	at.y = PLACEMENT.floor_top(blueprint,at)
	return {"pos":at,"kind":"floor"}


func _build_interactables_and_cctv(staged: bool = false) -> void:
	# Security CCTV Cameras for Building Awareness
	var batch_started := Time.get_ticks_usec()
	var cctv_scene := _get_cached_scene("res://assets/models/props/cctv_camera.glb")
	for cinfo in blueprint.cctv_nodes:
		if staged and Time.get_ticks_usec() - batch_started >= 5000:
			await get_tree().process_frame
			batch_started = Time.get_ticks_usec()
		var pivot := Node3D.new()
		pivot.position = cinfo["pos"]
		add_child(pivot)
		var detailed := OFFICE_PROPS.instantiate("security_camera", Vector2(0.32, 0.38), 0.23)
		if detailed:
			detailed.position = Vector3(0.0, -0.10, -0.09)
			detailed.rotation.y = PI
			pivot.add_child(detailed)
		elif cctv_scene:
			var cam := cctv_scene.instantiate() as Node3D
			pivot.add_child(cam)
			CelMaterialFactory.apply_cel_to_imported_tree(cam, false, 0.0025)
		cctv_pivots.append(pivot)


	for item in blueprint.interactables:
		if staged and Time.get_ticks_usec() - batch_started >= 5000:
			await get_tree().process_frame
			batch_started = Time.get_ticks_usec()
		var kind := str(item["kind"])
		if kind == "exit_stairwell":
			continue # Replaced by the physical fire door and landing trigger.
		var pos: Vector3 = item["pos"]
		var rot_y: float = float(item["rot_y"])
		var inter := Interactable.new()
		inter.position = pos
		inter.kind = kind
		inter.data = item["data"].duplicate(true)

		if kind in ["power_breaker", "boss_breaker", "office_terminal", "save_terminal"]:
			var station := _place_supported_terminal(item,kind,pos,rot_y)
			inter.set_meta("fixture_model",station)
			inter.position = Vector3(station.position.x,station.position.y+.31,station.position.z)
			if kind in ["power_breaker","boss_breaker"]:
				inter.position.y = pos.y

		match kind:
			"boss_exit_portal":
				inter.prompt_text = "[E] 审计厅电梯 / 撤离终端"
				inter.enabled = false # Unlocked once Boss is defeated!
				_boss_lift = DREAM_ELEVATOR.new()
				_boss_lift.name = "ExtractionElevator"
				_boss_lift.position = Vector3(pos.x, 0.0, pos.z - 0.88)
				_boss_lift.call("set_status", "LOCKED", false)
				add_child(_boss_lift)
				inter.triggered.connect(func(_i, _p): emit_signal("boss_victory_choice_requested", blueprint.floor_number))
				boss_portal_interact = inter
			"save_terminal":
				inter.prompt_text = "[E] 安全屋记录终端 (保存进度 & 恢复镇定)"
				inter.triggered.connect(func(_i, _p):
					GameState.modify_composure(45.0)
					GameState.heal(30.0)
					GameState.save_game()
					AudioManager.play_sfx("intercom_chime", -7.0, 1.15)
					GameState.emit_signal("dialogue_requested", "安全屋终端", "已备份当前楼层坐标与调查记录。生命值与镇定程度已部分恢复。", 4.5)
				)
			"power_breaker":
				inter.prompt_text = "[E] 拉下配电断路器 (恢复区域供电)"
				inter.one_shot = true
				inter.triggered.connect(func(_i, _p):
					var am := get_tree().get_first_node_in_group("anomaly_manager")
					if am and am.has_method("restore_power"):
						am.restore_power()
				)
			"boss_breaker":
				inter.prompt_text = "[E] 过载配电断路器 (削弱审计官护盾)"
				inter.triggered.connect(func(i_node, _p):
					if boss_node and is_instance_valid(boss_node) and boss_node.boss_shield_active:
						i_node.enabled = false
						AudioManager.play_sfx_3d("door_open", pos, -2.0, 0.7)
						boss_node.on_boss_breaker_tripped()
					else:
						GameState.emit_signal("message_logged", "当前护盾未激活，无需过载此断路器。")
				)
			"office_terminal":
				inter.prompt_text = "[E] 查阅办公电脑档案"
				inter.triggered.connect(_on_terminal_interact)
			"floor_plaque":
				inter.prompt_text = "[E] 查看楼层标识牌 (%s)" % str(item["data"].get("label", ""))
				_spawn_plaque_label(pos, rot_y, "%s  |  %s" % [blueprint.displayed_floor_label, theme_data.get("name_zh", "")])
				inter.triggered.connect(func(_i, _p):
					var shown := str(inter.data.get("label", ""))
					var real_f := int(inter.data.get("true_floor", blueprint.floor_number))
					if shown != "%02dF" % real_f:
						GameState.emit_signal("dialogue_requested", "楼层标识异常", "铭牌标示为 %s，但你的调查仪计步显示实际位于第 %02d 层。" % [shown, real_f], 5.0)
					else:
						GameState.emit_signal("dialogue_requested", "楼层标识", "%s — %s。" % [shown, theme_data.get("name_zh", "")], 3.5)
				)
		add_child(inter)


func _place_supported_terminal(item: Dictionary, kind: String, pos: Vector3, yaw: float) -> Node3D:
	var surface := _placement_surface_at(pos, int(item.get("room_id",-1)), .12)
	var asset: Node3D
	if kind == "office_terminal" and not surface.is_empty():
		asset = OFFICE_PROPS.instantiate("computer_monitor", Vector2(0.53,0.21),0.46)
	if asset == null:
		asset=LOOT_ART.station(kind)
	asset.name = "Detail_" + kind
	asset.position=pos
	asset.rotation.y=yaw
	add_child(asset)
	if kind in ["power_breaker","boss_breaker"]:
		var wall := PLACEMENT.actual_wall(blueprint,pos,yaw,.19,_placement_wall_exclusions())
		asset.position.y=pos.y-.90
		if not wall.is_empty():
			var bounds := PLACEMENT.visual_bounds(asset)
			asset.position = Vector3(wall.point) + Vector3(wall.normal) * (-bounds.position.z+.009)
			asset.position.y=pos.y-.90
			asset.set_meta("wall_support",wall.point)
		else:
			# A generator alcove may leave an opening at the original
			# breaker location. Use a compact floor-backed riser instead.
			var floor := PLACEMENT.floor_top(blueprint,pos)-asset.position.y
			var y_top := 1.11
			PLACEMENT.box_prop(asset,"BreakerPedestal",Vector3(0,(floor+y_top)*.5,-.075),
				Vector3(.32,y_top-floor,.12),Color("#4f6260"),.31)
			PLACEMENT.box_prop(asset,"BaseFoot",Vector3(0,floor+.028,-.054),Vector3(.41,.056,.34),Color("#3c504e"),.36)
			asset.set_meta("support_height",PLACEMENT.floor_top(blueprint,pos))
		return asset
	var h := PLACEMENT.floor_top(blueprint,pos)
	if not surface.is_empty():
		h=float(surface.height)
		if kind=="save_terminal" or asset.get_child(0) is MeshInstance3D:
			asset.scale=Vector3(.83,.60,.83)
	PLACEMENT.lower_to(asset,h)
	asset.set_meta("support_height",h)
	return asset


func _on_terminal_interact(inter: Interactable, _player: Node) -> void:
	var tier := GameState.get_awareness_tier()
	var lore_normal := [
		"内部备忘录 #409：自三月起，10层以上的电梯按钮已被物理拆除，但空调与供电仍在正常计费。",
		"维护日志：室内泳池层的水位昨晚上升了三厘米，水面出现无源波纹。请勿在水中奔跑。",
		"人事通知：所有新入职调查员必须随身佩戴工牌。若摄像头转向您，请保持镇定并放轻脚步。",
		"审计记录：我们已停止统计总楼层数。请继续向上移动，顶层办公室一直为您留着灯。",
	]
	var txt: String
	if tier >= 2:
		txt = "【系统覆盖】你好，%s (%s)。你现在正站在 %s 的终端前。请不要回头看摄像头。" % [
			GameState.investigator_name, GameState.badge_id, str(inter.data.get("room", "办公区"))
		]
		GameState.modify_composure(-6.0)
	else:
		txt = lore_normal[(blueprint.floor_number + int(inter.global_position.x)) % lore_normal.size()]
	AudioManager.play_sfx("ui_click", -7.0, 1.1)
	GameState.emit_signal("dialogue_requested", "办公终端", txt, 6.0)


func _build_pickups() -> void:
	for it in blueprint.items:
		_spawn_pickup(it)


func _spawn_pickup(it: Dictionary, throw_from: Vector3 = Vector3.INF) -> void:
	var pos: Vector3 = it["pos"]
	var cat: String = str(it["category"])
	var col := Color(0.86, 0.78, 0.42) # key gold
	match cat:
		"medical": col = Color(0.86, 0.36, 0.34)
		"stim": col = Color(0.45, 0.78, 0.62)
		"food": col = Color(0.82, 0.64, 0.40)
		"tool": col = Color(0.48, 0.68, 0.86)
		"ammo": col = Color(0.76, 0.56, 0.34)
		"research": col = Color(0.74, 0.48, 0.84)

	var holder := Node3D.new()
	holder.name = "PickupRest"
	var item_name := str(it["item_id"])
	var visual := LOOT_ART.pickup(item_name, cat)
	var intentionally_floating := bool(it.get("floating",false))
	if not intentionally_floating:
		var anchor := {"pos": pos, "kind": "display_rack"} if bool(it.get("display_support", false)) else _loot_support(pos,int(it.get("room_id",-1)))
		pos = anchor.pos
		holder.set_meta("mount",anchor.kind)
		if cat == "key":
			visual.rotation=Vector3(0,visual.rotation.y,0)
		elif item_name=="crowbar":
			visual.rotation.x=PI*.5
		visual.rotation.y += float(it.get("display_yaw", 0.0))
		PLACEMENT.lower_to(visual,0.0)
	else:
		holder.set_meta("mount","floating")
	holder.position=pos
	add_child(holder)
	holder.add_child(visual)

	var lb := Label3D.new()
	lb.text = str(it["name"])
	lb.position = Vector3(0, 0.38, 0)
	lb.font_size = 18
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.modulate = col.lightened(0.25)
	lb.visibility_range_end = 3.8
	lb.visibility_range_end_margin = 0.85
	holder.add_child(lb)

	var inter := Interactable.new()
	inter.position = pos + Vector3.UP * (.0 if intentionally_floating else .21)
	inter.kind = "pickup"
	inter.one_shot = true
	inter.prompt_text = "[E] 拾取 %s" % str(it["name"])
	inter.data = it.duplicate(true)
	inter.data["visual_holder"] = holder
	inter.triggered.connect(func(i_node, player):
		var id := str(i_node.data["item_id"])
		if GameState.is_gear(id) and GameState.get_item_count(id) > 0:
			i_node._used = false
			GameState.message_logged.emit("已经装备 " + str(i_node.data["name"]))
			return
		var displaced := GameState.add_item(
			id, str(i_node.data["name"]), int(i_node.data["count"]),
			str(i_node.data["category"]), str(i_node.data["desc"]), int(i_node.data.get("loaded",-1)))
		AudioManager.play_sfx("item_use", -6.0, 1.2)
		var vh: Node = i_node.data.get("visual_holder")
		if is_instance_valid(vh):
			vh.queue_free()
		if not displaced.is_empty():
			displaced["pos"] = pos
			displaced["room_id"] = i_node.data.get("room_id", -1)
			displaced["display_support"] = i_node.data.get("display_support", false)
			displaced["display_yaw"] = i_node.data.get("display_yaw", 0.0)
			_spawn_pickup.call_deferred(displaced, player.global_position + Vector3.UP * 1.1 if player is Node3D else Vector3.INF)
	)
	add_child(inter)
	if throw_from != Vector3.INF:
		# Return to the actual pickup support instead of throwing through a wall.
		inter.enabled = false
		var base := visual.position
		var in_plane := Vector3(throw_from.x-pos.x, 0, throw_from.z-pos.z).limit_length(0.62)
		var start := in_plane + Vector3.UP * maxf(base.y, throw_from.y - pos.y)
		var start_orientation := visual.rotation
		visual.position = start
		var tween := holder.create_tween()
		tween.tween_method(func(t: float):
			visual.position = start.lerp(base, t) + Vector3.UP * (sin(PI*t)*0.12)
			visual.rotation = start_orientation + Vector3(0.16,0.42,-0.13) * sin(PI*t),
			0.0, 1.0, 0.25)
		tween.tween_callback(func(): inter.enabled = true)


func _build_enemies(player_ref: Node3D) -> void:
	var has_water_anom := blueprint.active_anomalies.has("WATER_RIPPLES")
	for e_spec in blueprint.enemies:
		var enemy := EnemyBase.new()
		var kind := str(e_spec["kind"])
		var water_invis := has_water_anom and kind == "observer"
		enemy.setup(kind, e_spec["pos"], e_spec["patrol_points"], player_ref, water_invis)
		add_child(enemy)
		_runtime_enemies.append(enemy)
		if enemy.is_boss:
			boss_node = enemy
			boss_node.boss_defeated.connect(_on_boss_defeated)


func _on_boss_defeated(_boss: EnemyBase) -> void:
	if not GameState.bosses_defeated.has(blueprint.floor_number):
		GameState.bosses_defeated.append(blueprint.floor_number)
	AudioManager.play_sfx("intercom_chime", -4.0, 0.85)
	if is_instance_valid(boss_portal_interact):
		boss_portal_interact.enabled = true
	if is_instance_valid(_boss_lift):
		_boss_lift.call("set_status", "READY", true)
	GameState.emit_signal(
		"dialogue_requested",
		"异常核心已瓦解",
		"第十层审计官已被击败。请使用前方撤离终端返回大堂。" if GameState.is_web_demo() else "第十层审计官已被击败。前方终端已解锁。可选择乘电梯撤离，或解除防火门门禁后走楼梯继续上行。",
		7.0
	)


func _build_fog_of_war_shrouds() -> void:
	# Tactical Isometric Mode Fog-of-War: shrouds unexplored rooms in dark architectural veil
	# so top-down mode NEVER unfairly exposes unvisited rooms!
	var cs := blueprint.cell_size
	var shroud_mat := StandardMaterial3D.new()
	shroud_mat.albedo_color = Color(0.035, 0.045, 0.059)
	shroud_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shroud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for r in blueprint.rooms:
		var rid := int(r["id"])
		var rect: Rect2i = r["rect"]
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(rect.size.x * cs + 0.6, rect.size.y * cs + 0.6)
		mi.mesh = pm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = shroud_mat
		mi.position = Vector3(
			(rect.position.x + rect.size.x * 0.5) * cs,
			blueprint.ceiling_height + 0.35,
			(rect.position.y + rect.size.y * 0.5) * cs
		)
		mi.visible = false # Activated only in Isometric mode for unvisited rooms!
		add_child(mi)
		fog_shrouds[rid] = mi


func reveal_room(rid: int) -> void:
	if rid < 0 or visited_rooms.has(rid):
		return
	visited_rooms[rid] = true
	if fog_shrouds.has(rid):
		var mi: MeshInstance3D = fog_shrouds[rid]
		if is_instance_valid(mi):
			mi.visible = false


func update_fog_of_war(player_pos: Vector3, iso_mode: bool) -> void:
	_light_rig.follow(floor_lights, player_pos, iso_mode)
	if _practicals_cut_away != iso_mode:
		_practicals_cut_away = iso_mode
		for housing in _ceiling_housings:
			housing.visible = not iso_mode
		for overhead in _dream_overhead:
			overhead.visible = not iso_mode
	var cell := blueprint.world_to_cell(player_pos)
	var rid := blueprint.get_room_at(cell.x, cell.y)
	if rid >= 0:
		reveal_room(rid)
	# Proximity through a wall or locked doorway is not exploration.
	for room_id in fog_shrouds:
		var shroud: MeshInstance3D = fog_shrouds[room_id]
		shroud.visible = iso_mode and not visited_rooms.has(room_id)
	# Hide only presentation in an unvisited room; perception and attacks still run.
	for enemy in _runtime_enemies:
		if not is_instance_valid(enemy):
			continue
		var enemy_cell := blueprint.world_to_cell(enemy.global_position)
		var enemy_room := blueprint.get_room_at(enemy_cell.x, enemy_cell.y)
		enemy.visible = not iso_mode or enemy_room < 0 or visited_rooms.has(enemy_room)


func _service_floor_at(x: int, y: int) -> bool:
	var id := blueprint.get_room_at(x, y)
	return id >= 0 and id < blueprint.rooms.size() and str(blueprint.rooms[id]["room_type"]) in WalkSurface.SERVICE


func get_surface_at(pos: Vector3) -> String:
	if is_instance_valid(submerged_field):
		if submerged_field.wet_column(pos) and pos.y < submerged_field.LEVEL + .08:
			return "water"
		return "tile"
	return WalkSurface.at_cell(blueprint, blueprint.world_to_cell(pos), str(theme_data.get("footstep_surface", "concrete")))


func _spawn_stairwell_marker(pos: Vector3, col: Color, text: String) -> void:
	var steel := CelMaterialFactory.make_arch_material("metal_plate", Color(0.31, 0.34, 0.36), Color(0.14, 0.16, 0.17), Vector2(0.55, 0.55), true)
	var enamel := CelMaterialFactory.make_arch_material("", col.darkened(0.30), col * 0.4, Vector2.ONE, false, false, false, col, 0.48)
	for x: float in [-0.78, 0.78]:
		_exit_trim(pos + Vector3(x, 1.24, -0.64), Vector3(0.09, 2.48, 0.11), steel)
	_exit_trim(pos + Vector3(0, 2.47, -0.64), Vector3(1.65, 0.14, 0.12), steel)
	_exit_trim(pos + Vector3(0, 2.70, -0.65), Vector3(1.76, 0.31, 0.07), enamel)
	var lb := Label3D.new()
	lb.text = text
	lb.position = pos + Vector3(0.0, 2.70, -0.59)
	lb.font_size = 24
	lb.pixel_size = 0.0044
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.modulate = Color(0.86, 0.95, 0.86)
	add_child(lb)


func _exit_trim(pos: Vector3, dimensions: Vector3, mat: Material) -> void:
	var frame := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = dimensions
	frame.mesh = bm
	frame.material_override = mat
	frame.position = pos
	add_child(frame)


func _spawn_plaque_label(pos: Vector3, rot_y: float, text: String) -> void:
	var lb := Label3D.new()
	lb.text = text
	lb.position = pos + Vector3(0.15, 0.0, 0.0)
	lb.rotation.y = rot_y
	lb.font_size = 24
	lb.modulate = Color(0.92, 0.90, 0.84)
	lb.outline_size = 6
	add_child(lb)


func _spawn_multimesh(parent: Node, mname: String, box_size: Vector3, xforms: Array[Transform3D], mat: Material) -> void:
	if xforms.is_empty():
		return
	var bm := BoxMesh.new()
	bm.size = box_size
	_spawn_multimesh_custom(parent, mname, bm, xforms, mat)


func _spawn_multimesh_custom(parent: Node, mname: String, mesh_res: Mesh, xforms: Array[Transform3D], mat: Material, custom: Array[Color] = []) -> void:
	if xforms.is_empty():
		return
	var mmi := MultiMeshInstance3D.new()
	mmi.name = mname
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_res
	mm.use_custom_data = custom.size() == xforms.size()
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, custom[i])
	mmi.multimesh = mm
	mmi.material_override = mat
	parent.add_child(mmi)


func _get_cached_scene(path: String) -> PackedScene:
	if _prop_cache.has(path):
		return _prop_cache[path]
	if ResourceLoader.exists(path):
		var ps = load(path)
		if ps is PackedScene:
			_prop_cache[path] = ps
			return ps
	return null
