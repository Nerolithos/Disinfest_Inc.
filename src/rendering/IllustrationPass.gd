extends MeshInstance3D
## Opaque-scene illustration pass. Drawn before transparent surfaces, labels,
## optical VFX and every CanvasLayer; never captures or filters controls.
const INK := preload("res://shaders/night_ink.gdshader")
const FILE := "user://illustration.cfg"
const SLOT := "night"
const STYLE := "illustrated"

func _init() -> void:
	name = "NightIllustration"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ignore_occlusion_culling = true
	extra_cull_margin = 512.0
	var screen := QuadMesh.new()
	screen.size = Vector2(2.0, 2.0)
	mesh = screen
	position.z = -0.25
	var ink := ShaderMaterial.new()
	ink.shader = INK
	ink.render_priority = -126
	material_override = ink
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		visible = cfg.get_value(SLOT, STYLE, true) != false

func change_style(on: bool) -> void:
	if visible == on:
		return
	visible = on
	var cfg := ConfigFile.new()
	cfg.set_value(SLOT, STYLE, on)
	if cfg.save(FILE) != OK:
		push_warning("无法保存画面设置，本次游戏仍然生效。")
