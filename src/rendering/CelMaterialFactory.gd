class_name CelMaterialFactory
extends RefCounted
## Unified Japanese painterly cel-shading material factory.
## Applies our cel_architecture, cel_character, and cel_outline shaders consistently
## across Poly Haven textures, Blender GLBs, protagonist, NPCs, and eldritch enemies.

static var _shader_arch: Shader
static var _shader_char: Shader
static var _shader_outline: Shader
static var _shader_water: Shader
static var _tex_cache: Dictionary = {}


static func _ensure_shaders() -> void:
	if _shader_arch == null:
		_shader_arch = load("res://shaders/cel_architecture.gdshader")
	if _shader_char == null:
		_shader_char = load("res://shaders/cel_character.gdshader")
	if _shader_outline == null:
		_shader_outline = load("res://shaders/cel_outline.gdshader")
	if _shader_water == null:
		_shader_water = load("res://shaders/cel_water.gdshader")


static func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Texture2D:
			_tex_cache[path] = t
			return t
	return null


static func make_arch_material(
	tex_slot: String,
	tint: Color = Color.WHITE,
	shadow_tint: Color = Color(0.32, 0.34, 0.40),
	uv_scale: Vector2 = Vector2(1.0, 1.0),
	use_triplanar: bool = true,
	cutaway_roof: bool = false,
	cutaway_wall: bool = false,
	emission_col: Color = Color.BLACK,
	emission_energy: float = 0.0
) -> ShaderMaterial:
	_ensure_shaders()
	var mat := ShaderMaterial.new()
	mat.shader = _shader_arch
	mat.set_shader_parameter("albedo_color", tint)
	mat.set_shader_parameter("shadow_tint", shadow_tint)
	mat.set_shader_parameter("uv_scale", uv_scale)
	mat.set_shader_parameter("use_triplanar", use_triplanar)
	mat.set_shader_parameter("is_cutaway_roof", cutaway_roof)
	mat.set_shader_parameter("is_cutaway_wall", cutaway_wall)
	mat.set_shader_parameter("emission_color", emission_col)
	mat.set_shader_parameter("emission_energy", emission_energy)

	if tex_slot != "":
		var base := "res://assets/textures/polyhaven/%s" % tex_slot
		var alb := _load_tex(base + "/albedo.jpg")
		var nor := _load_tex(base + "/normal.jpg")
		var rgh := _load_tex(base + "/roughness.jpg")
		if alb:
			mat.set_shader_parameter("albedo_texture", alb)
		if nor:
			mat.set_shader_parameter("normal_texture", nor)
		if rgh:
			mat.set_shader_parameter("roughness_texture", rgh)
	return mat


static func make_water_material() -> ShaderMaterial:
	_ensure_shaders()
	var mat := ShaderMaterial.new()
	mat.shader = _shader_water
	return mat


static func make_outline_pass(width: float = 0.0055, col: Color = Color(0.11, 0.09, 0.10)) -> ShaderMaterial:
	_ensure_shaders()
	var om := ShaderMaterial.new()
	om.shader = _shader_outline
	om.set_shader_parameter("outline_width", width)
	om.set_shader_parameter("outline_color", col)
	return om


static func apply_cel_to_imported_tree(
	root: Node,
	is_character: bool = true,
	outline_width: float = 0.0045,
	shadow_tint: Color = Color(0.46, 0.39, 0.45)
) -> void:
	"""Recursively upgrades imported glTF StandardMaterial3D surfaces to our unified cel shader
	while preserving original albedo textures, colors, and emissions."""
	_ensure_shaders()
	var outline_pass := make_outline_pass(outline_width) if outline_width > 0.0 else null

	for child in root.get_children():
		if child is MeshInstance3D and child.mesh != null:
			var mi: MeshInstance3D = child
			var surf_count := mi.mesh.get_surface_count()
			for s in range(surf_count):
				var orig := mi.get_active_material(s)
				var mat_name := orig.resource_name.to_lower() if orig != null else ""
				# Skip transparent eye overlay or glass lens layers
				if "trans" in mat_name or "glass" in mat_name or "lens" in mat_name:
					continue
				var cel := ShaderMaterial.new()
				cel.shader = _shader_char if is_character else _shader_arch
				if orig is BaseMaterial3D:
					var bm: BaseMaterial3D = orig
					cel.set_shader_parameter("albedo_color", bm.albedo_color)
					if bm.albedo_texture != null:
						cel.set_shader_parameter("albedo_texture", bm.albedo_texture)
					if bm.emission_enabled:
						cel.set_shader_parameter("emission_color", bm.emission)
						cel.set_shader_parameter("emission_energy", bm.emission_energy_multiplier)
				if is_character:
					cel.set_shader_parameter("shadow_tint", shadow_tint)
					var is_face := ("body_bake" in mat_name or "eye" in mat_name or "head" in mi.name.to_lower())
					cel.set_shader_parameter("is_face_material", is_face)
					if "hair" in mat_name or "shoe" in mat_name:
						cel.set_shader_parameter("specular_strength", 0.28)
					elif "eye" in mat_name:
						cel.set_shader_parameter("specular_strength", 0.35)
						cel.set_shader_parameter("shadow_cut", -0.25)
					else:
						cel.set_shader_parameter("specular_strength", 0.12)
					# Attach crisp ink outline pass (skip eyes & glasses frame to keep face super clean)
					if outline_pass != null and not ("eye" in mat_name or "glasses" in mat_name or "glasses" in mi.name.to_lower()):
						cel.next_pass = outline_pass
				else:
					cel.set_shader_parameter("shadow_tint", Color(0.32, 0.34, 0.40))
					cel.set_shader_parameter("use_triplanar", false)
					if outline_pass != null:
						cel.next_pass = make_outline_pass(outline_width * 0.85, Color(0.10, 0.09, 0.11))
				mi.set_surface_override_material(s, cel)
		apply_cel_to_imported_tree(child, is_character, outline_width, shadow_tint)
