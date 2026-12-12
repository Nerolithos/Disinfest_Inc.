extends Control
## Native viewport overlay for the fictional game's scoped camera.
## Drawn below the standard HUD and never intercepts input.

const LENS_RADIUS := .425
const HAIR := Color("#dddac7")
const EDGE := Color("#c8c9b585")
const MIST := preload("res://shaders/RifleScopeMask.gdshader")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mask := ShaderMaterial.new()
	mask.shader = MIST
	mask.set_shader_parameter("lens_radius", LENS_RADIUS)
	shade.material = mask
	var ink := Reticle.new()
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ink)
	ink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ink.resized.connect(ink.queue_redraw)


class Reticle extends Control:
	func _draw() -> void:
		var mid := size * .5
		var radius := minf(size.x, size.y) * LENS_RADIUS
		if radius < 10.0:
			return
		draw_arc(mid, radius * .985, 0, TAU, 128, EDGE, 1.0, true)
		var gap := radius * .036
		var stem := radius * .31
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(mid + dir * gap, mid + dir * stem, Color("#131a1acf"), 2.6, true)
			draw_line(mid + dir * gap, mid + dir * stem, HAIR, 1.0, true)
		draw_circle(mid, 1.25, HAIR, true, -1.0, true)
