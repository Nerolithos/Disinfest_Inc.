extends Node3D
## Visual elevator assembly only. Progression/collision are owned by the enclosing room.
## Local origin is the threshold at floor level, and the door faces local +Z.

const OFFICE_PROPS = preload("res://src/rendering/OfficePropLibrary.gd")
const METAL := preload("res://shaders/liminal_elevator_metal.gdshader")
const AMBER := Color(0.85, 0.70, 0.44)
const PALE_GREEN := Color(0.59, 0.77, 0.65)
const ERROR_RED := Color(0.80, 0.44, 0.32)

@export var lift_number: int = 2
var _idle_status := "00"
var _service_available := false
var _display: Label3D
var _description: Label3D
var _call_lamp: StandardMaterial3D
var _imported_arrows: Array[StandardMaterial3D] = []
var _spill: OmniLight3D
var _call_remaining := 0.0
var _call_elapsed := 0.0
var _last_phase := -1

func _ready() -> void:
	_build()
	_refresh_idle()
	set_process(false)

func set_status(message: String, available: bool = false) -> void:
	_idle_status = message
	_service_available = available
	if is_instance_valid(_display) and _call_remaining <= 0.0:
		_refresh_idle()

func call_lift() -> void:
	# A short arrival routine, not a gameplay transition. The door never unlocks.
	if not is_instance_valid(_display):
		return
	_call_elapsed = 0.0
	_call_remaining = 5.7
	_last_phase = -1
	set_process(true)
	_process(0.0)

func _process(delta: float) -> void:
	_call_elapsed += delta
	_call_remaining -= delta
	if _call_remaining <= 0.0:
		_refresh_idle()
		set_process(false)
		return
	var new_phase := 0
	if _call_elapsed >= 1.75:
		new_phase = 2
	elif _call_elapsed >= 0.65:
		new_phase = 1
	if new_phase != _last_phase:
		_last_phase = new_phase
		match new_phase:
			0: _set_indicator("↓ 03", "REQUEST ACKNOWLEDGED", AMBER)
			1: _set_indicator("↓ --", "DESTINATION UNLISTED", AMBER)
			2:
				if _service_available:
					_set_indicator("READY", "USE EXTRACTION TERMINAL", PALE_GREEN)
				else:
					_set_indicator("ERR", "TOP FLOOR UNREACHABLE", ERROR_RED)
	var breath := 0.5 + 0.5 * sin(_call_elapsed * 5.0)
	_call_lamp.emission_energy_multiplier = lerpf(0.35, 0.90, breath)
	_spill.light_energy = lerpf(0.12, 0.28, breath)

func _refresh_idle() -> void:
	_set_indicator(_idle_status, "EXTRACTION ONLINE" if _service_available else "LIMITED  SERVICE",
		PALE_GREEN if _service_available else AMBER)
	_call_lamp.emission_energy_multiplier = 0.35
	_spill.light_energy = 0.15

func _set_indicator(text: String, detail: String, color: Color) -> void:
	_display.text = text
	_display.modulate = color
	_description.text = detail
	_call_lamp.albedo_color = color * 0.6
	_call_lamp.emission = color
	_spill.light_color = color
	for i in range(_imported_arrows.size()):
		var lit := i == 0 and text.begins_with("↓")
		_imported_arrows[i].emission_enabled = lit
		_imported_arrows[i].emission = color
		_imported_arrows[i].emission_energy_multiplier = 0.43

func _prepare_imported_door(root: Node3D) -> void:
	var down_arrow: StandardMaterial3D = null
	var up_arrow: StandardMaterial3D = null
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		for surface in range(part.mesh.get_surface_count()):
			var source := part.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var mat := source.duplicate() as StandardMaterial3D
			var name_lower := source.resource_name.to_lower()
			if name_lower.contains("stainless"):
				# Authored wear and normals remain; lower metallic response avoids
				# near-black doors wherever no reflection probe has been placed.
				mat.metallic = 0.36
				mat.roughness = 0.40
				mat.albedo_color = Color(0.98, 0.94, 0.86)
				mat.emission_enabled = true
				mat.emission = Color(0.30, 0.34, 0.30)
				mat.emission_energy_multiplier = 0.12
			elif name_lower.contains("button rings"):
				_call_lamp = mat
			elif name_lower.contains("down arrow"):
				down_arrow = mat
				mat.emission_enabled = false
			elif name_lower.contains("up arrow"):
				up_arrow = mat
				mat.emission_enabled = false
			part.set_surface_override_material(surface, mat)
	if down_arrow:
		_imported_arrows.append(down_arrow)
	if up_arrow:
		_imported_arrows.append(up_arrow)

func _build() -> void:
	var charcoal := _mat(Color(0.12, 0.14, 0.14), 0.58, 0.43)
	var bronze := _metal(Color(0.47, 0.39, 0.29), 0.61, 0.40)
	var inset_metal := _metal(Color(0.33, 0.36, 0.33), 0.69, 0.38)
	var steel := _metal(Color(0.54, 0.55, 0.50), 0.61, 0.34)
	var satin := _metal(Color(0.43, 0.45, 0.40), 0.56, 0.32)
	var black_glass := _mat(Color(0.07, 0.09, 0.083), 0.17, 0.21)
	var pale := _mat(Color(0.67, 0.65, 0.54), 0.44, 0.35)

	_plate("DarkPortalRecess", Vector3(0, 1.53, -0.07), Vector3(2.49, 3.06, 0.14), charcoal)
	# Source/license tracked in ASSET_CREDITS. Imported galvanized door surface
	# provides the main geometry; our local frame, indicator and call panel finish it.
	var imported_door: Node3D = OFFICE_PROPS.instantiate("elevator", Vector2(2.08, 0.16), 2.80)
	if imported_door:
		imported_door.position = Vector3(0.0, 0.046, 0.062)
		add_child(imported_door)
		_prepare_imported_door(imported_door)
	for side in [-1.0, 1.0]:
		_plate("BronzeOuterPilaster", Vector3(side * 1.18, 1.53, 0.04), Vector3(0.19, 3.06, 0.16), bronze)
		_plate("SatinPilasterInset", Vector3(side * 1.15, 1.53, 0.133), Vector3(0.062, 3.01, 0.028), steel)
		_plate("NarrowDoorReveal", Vector3(side * 1.03, 1.41, 0.04), Vector3(0.04, 2.82, 0.07), charcoal)
		if not imported_door:
			_plate("ElevatorDoorLeaf", Vector3(side * 0.505, 1.43, 0.026), Vector3(0.999, 2.78, 0.065), steel if side > 0 else satin)
			_plate("VerticalDoorFold", Vector3(side * 0.980, 1.43, 0.069), Vector3(0.018, 2.73, 0.014), inset_metal)
			_plate("DoorToeGuard", Vector3(side * 0.505, 0.16, 0.066), Vector3(0.993, 0.21, 0.018), inset_metal)
			_plate("ToeGuardSeparator", Vector3(side * 0.505, 0.275, 0.080), Vector3(0.97, 0.011, 0.010), steel)
	if not imported_door:
		_plate("CenterMeetLine", Vector3(0, 1.43, 0.064), Vector3(0.015, 2.78, 0.008), charcoal)
	_plate("BronzeLintel", Vector3(0, 2.99, 0.04), Vector3(2.43, 0.33, 0.16), bronze)
	_plate("InsetHeaderLip", Vector3(0, 2.83, 0.113), Vector3(2.23, 0.065, 0.034), steel)
	_plate("Sill", Vector3(0, 0.026, 0.094), Vector3(2.45, 0.052, 0.29), steel)
	for i in range(4):
		_plate("SillTrack", Vector3(0, 0.053, 0.01 + float(i) * 0.043), Vector3(2.18, 0.004, 0.010), charcoal)

	_plate("IndicatorBezel", Vector3(0, 3.32, 0.055), Vector3(0.86, 0.33, 0.16), bronze)
	_plate("IndicatorGlass", Vector3(0, 3.32, 0.146), Vector3(0.76, 0.253, 0.027), black_glass)
	_display = _label("", Vector3(0, 3.35, 0.17), 58, 0.00335, AMBER)
	_description = _label("", Vector3(0, 3.235, 0.17), 18, 0.00265, Color(0.69, 0.72, 0.62))
	_label("LIFT  /  %02d" % lift_number, Vector3(-0.68, 2.98, 0.134), 25, 0.0026, Color(0.79, 0.77, 0.65))

	if _call_lamp == null:
		var call_x := 1.40
		_plate("CallPanelMount", Vector3(call_x, 1.34, 0.029), Vector3(0.25, 0.55, 0.070), charcoal)
		_plate("CallPanelFace", Vector3(call_x, 1.34, 0.075), Vector3(0.21, 0.50, 0.043), bronze)
		_plate("CallBadge", Vector3(call_x, 1.52, 0.099), Vector3(0.145, 0.08, 0.009), black_glass)
		_label("CALL", Vector3(call_x, 1.52, 0.114), 24, 0.00198, Color(0.77, 0.79, 0.69))
		_round("ButtonWell", Vector3(call_x, 1.36, 0.110), 0.061, 0.029, charcoal)
		_round("ButtonRim", Vector3(call_x, 1.36, 0.127), 0.053, 0.021, steel)
		_call_lamp = _mat(AMBER * 0.6, 0.0, 0.33)
		_call_lamp.emission_enabled = true
		_round("ButtonDiffuser", Vector3(call_x, 1.36, 0.142), 0.038, 0.010, _call_lamp)
		_label("▲", Vector3(call_x, 1.359, 0.150), 27, 0.00194, Color(0.11, 0.12, 0.09))
		for yy in [1.135, 1.552]:
			_round("CountersunkScrew", Vector3(call_x - 0.08, yy, 0.104), 0.010, 0.008, pale)
		for i in range(5):
			_plate("SpeakerSlit", Vector3(call_x + (float(i) - 2.0) * 0.015, 1.205, 0.10),
				Vector3(0.007, 0.033, 0.003), charcoal)

	_spill = OmniLight3D.new()
	_spill.name = "IndicatorSpill"
	_spill.position = Vector3(0, 3.22, 0.30)
	_spill.omni_range = 1.5
	_spill.omni_attenuation = 1.5
	_spill.shadow_enabled = false
	add_child(_spill)

func _plate(n: String, pos: Vector3, dims: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dims
	_part(n, pos, mesh, material)

func _round(n: String, pos: Vector3, radius: float, thickness: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = thickness
	mesh.radial_segments = 24
	mesh.rings = 1
	var part := _part(n, pos, mesh, material)
	part.rotation.x = PI * 0.5

func _part(n: String, pos: Vector3, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = n
	node.position = pos
	node.mesh = mesh
	node.material_override = material
	add_child(node)
	return node

func _label(text: String, pos: Vector3, size_px: int, pixel_scale: float, col: Color) -> Label3D:
	var lb := Label3D.new()
	lb.text = text
	lb.position = pos
	lb.font_size = size_px
	lb.pixel_size = pixel_scale
	lb.modulate = col
	lb.outline_size = 0
	lb.shaded = false
	add_child(lb)
	return lb

func _mat(col: Color, metalness: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metalness
	m.roughness = rough
	return m

func _metal(col: Color, metalness: float, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = METAL
	m.set_shader_parameter("alloy_color", col)
	m.set_shader_parameter("alloy_metallic", metalness)
	m.set_shader_parameter("alloy_roughness", rough)
	return m

