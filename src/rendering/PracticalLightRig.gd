extends RefCounted
## One per floor. Keep the existing two real shadow maps where the player can
## see them instead of tying them permanently to the spawn and stairwell.
const REFLECTIVE_FLOORS := ["STREET_LOBBY", "COMMERCIAL", "POOL", "DATACENTER", "BOSS_FLOOR"]
const RESELECT_DISTANCE_SQUARED := 0.55 * 0.55
const KEEP_MARGIN := 0.85
var _environment: Environment
var _reflective := false
var _last_position := Vector3.INF
var _last_iso := false


func configure(env: Environment, theme: String) -> void:
	_environment = env
	if theme == "SURREAL":
		return
	var lobby := theme == "STREET_LOBBY"
	env.ssao_radius = 0.58 if lobby else 0.49
	env.ssao_intensity = 1.64
	env.ssao_power = 1.38
	env.ssao_light_affect = 0.48
	env.ssao_sharpness = 0.89
	env.tonemap_exposure = 0.93 if lobby else 0.98
	env.ambient_light_energy = (0.37 if lobby else 0.36) if OS.has_feature("web") else (0.31 if lobby else 0.28)
	env.ambient_light_color = env.ambient_light_color.lerp(Color("#aec5cf"), 0.38)
	# Only trace opaque polished finishes on Forward+. Matte rooms, blackout
	# levels and tactical cutaways don't pay for this full-frame pass.
	_reflective = theme in REFLECTIVE_FLOORS and RenderingServer.get_current_rendering_method() == "forward_plus"
	env.ssr_enabled = _reflective
	if _reflective:
		env.ssr_max_steps = 32
		env.ssr_fade_in = 0.18
		env.ssr_fade_out = 1.65
		env.ssr_depth_tolerance = 0.18


func cutaway(iso: bool) -> void:
	if _last_iso != iso:
		_last_iso = iso
		_environment.ssr_enabled = _reflective and not iso


func follow(lights: Array[Light3D], at: Vector3, iso: bool) -> void:
	cutaway(iso)
	if OS.has_feature("web") or lights.is_empty() or at.distance_squared_to(_last_position) < RESELECT_DISTANCE_SQUARED:
		return
	_last_position = at
	var first: Light3D
	var second: Light3D
	var best := INF
	var runner_up := INF
	for light in lights:
		var delta := light.global_position - at
		var score := Vector2(delta.x, delta.z).length()
		if light.shadow_enabled:
			score -= KEEP_MARGIN
		if score < best:
			runner_up = best
			second = first
			first = light
			best = score
		elif score < runner_up:
			second = light
			runner_up = score
	for light in lights:
		var selected := light == first or light == second
		if selected != light.shadow_enabled:
			light.shadow_enabled = selected
