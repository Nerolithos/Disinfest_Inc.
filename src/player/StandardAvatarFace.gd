extends RefCounted
## Resolve gameplay expression intent before applying blink, gaze and breathing.
## Inspired by UniVRM's validator / eye applicator / morph merger separation.
const CHANNELS := ["BRW_Angry", "BRW_Sorrow",
	"EYE_Close", "EYE_Angry", "EYE_Fun", "MTH_Joy", "MTH_Sorrow", "MTH_O"]
const BLINK_INTERVALS := [3.42, 5.11, 2.97, 4.63, 3.86]
var _face: MeshInstance3D
var _targets: Dictionary = {}
var _current: Dictionary = {}
var _clock := 0.0
var _blink_at := 2.6
var _blink_number := 0
var _focus := 0.0
var _fatigue := 0.0
var _pain := 0.0
var _dead := 0.0
var _look := Vector2.ZERO


func bind(mesh: MeshInstance3D) -> void:
	var targets := {}
	for i in mesh.get_blend_shape_count():
		var key := String(mesh.mesh.get_blend_shape_name(i)).trim_prefix("Fcl_")
		if CHANNELS.has(key):
			targets[key] = i
	if targets.has("EYE_Close") and targets.size() > _targets.size():
		_face = mesh
		_targets = targets


func update(delta: float, state: String, stamina_fraction: float, breath: float, gaze: Vector2, yawn: float = 0.0, recovery: float = 0.0, greeting_smile: float = 0.0) -> void:
	if not is_instance_valid(_face):
		return
	_clock += delta
	var blink_t := _clock - _blink_at
	if blink_t > 0.19:
		_blink_at += float(BLINK_INTERVALS[_blink_number % BLINK_INTERVALS.size()])
		_blink_number += 1
		blink_t = -1.0
	var blink := 0.0
	if blink_t >= 0.0:
		blink = smoothstep(0.0, 0.058, blink_t) * (1.0 - smoothstep(0.077, 0.172, blink_t))

	# Highest-priority states divert lower-priority procedural inputs.
	_dead = _ease(_dead, 1.0 if state == "Death" else 0.0, delta, 8.0)
	_pain = _ease(_pain, 0.76 if state == "Hurt" else 0.0, delta, 23.0 if state == "Hurt" else 7.0)
	var focus_target := 0.72 if state.begins_with("Attack_") else 0.0
	match state:
		"Attack_Melee", "Attack_Punch", "Attack_Roundhouse", "Attack_Ranged", "Attack_Shotgun", "Dodge", "Dash_Slide": focus_target = 0.72
		"Interact": focus_target = 0.45
		"Crouch_Idle", "Crouch_Walk": focus_target = 0.23
		"Run": focus_target = 0.19
	_focus = _ease(_focus, focus_target, delta, 13.0)
	var tired := (1.0 - smoothstep(0.12, 0.56, stamina_fraction)) * 0.74
	if state == "Run":
		tired = maxf(tired, 0.35)
	_fatigue = _ease(_fatigue, tired, delta, 3.8)
	var intact := (1.0 - _dead) * (1.0 - _pain)
	var applied_focus := _focus * intact
	var applied_fatigue := _fatigue * intact * (1.0 - _focus)
	var forced_lids := _dead * 0.97 + (1.0 - _dead) * _pain * 0.5
	var yawn_applied := yawn * intact * (1.0 - _focus) if state == "Idle" else 0.0
	var lids := lerpf(forced_lids, 1.0, maxf(blink * intact, yawn_applied * 0.76))
	_look = _look.lerp(gaze * intact * (1.0 - lids), 1.0 - exp(-delta * 18.0))
	_put("EYE_Close", lids)
	_put("BRW_Angry", applied_focus * 0.46)
	_put("EYE_Angry", applied_focus * 0.20 * (1.0 - lids))
	_put("BRW_Sorrow", applied_fatigue * 0.25 + _pain * (1.0 - _dead) * 0.59)
	_put("MTH_Sorrow", _pain * (1.0 - _dead) * 0.52)
	var smile := greeting_smile * intact * (1.0 - _focus) if state == "Idle" else 0.0
	_put("MTH_Joy", smile * 0.25)
	_put("EYE_Fun", smile * (1.0 - lids) * 0.16)
	var exertion := recovery * intact * (0.08 + smoothstep(-0.38, 0.72, breath) * 0.40)
	if state == "Dash_Slide":
		exertion = maxf(exertion, applied_focus * 0.17)
	_put("MTH_O", maxf(exertion, maxf(yawn_applied * 0.82, applied_fatigue * (0.13 + clampf(breath, 0.0, 1.0) * 0.28))))


func _ease(value: float, target: float, delta: float, speed: float) -> float:
	return lerpf(value, target, 1.0 - exp(-delta * speed))


func _put(key: String, weight: float) -> void:
	if not _targets.has(key):
		return
	var w := clampf(weight, 0.0, 1.0)
	if absf(float(_current.get(key, -1.0)) - w) <= 0.0001:
		return
	_current[key] = w
	_face.set_blend_shape_value(int(_targets[key]), w)


func gaze_angles() -> Vector2:
	return _look
