extends RefCounted
## Idle variation as a one-shot on a base pose (Godot AnimationNodeOneShot's
## FIRE / FADE_OUT pattern). No locomotion or equipment state transitions here.
const Clips = preload("res://assets/animations/staystill_idle.gd")
const QUIET_INTERVALS := [8.4, 13.1, 10.6, 15.4]
const FADE_IN := 0.24
const FADE_OUT := 0.34
const CANCEL_OUT := 0.14

var quiet := 0.0
var period := 0
var elapsed := 0.0
var amount := 0.0
var name := ""
var mirror := false
var _cancelling := false

func advance(delta: float, stationary: bool, left_free: bool, right_free: bool, permits_stretch: bool) -> void:
	var free_hand := left_free or right_free
	var valid := stationary and (free_hand or permits_stretch)
	if not valid:
		quiet = 0.0
	if not name.is_empty():
		if not valid or (name == "Scratch" and not (left_free if mirror else right_free)) or (name == "Yawn" and not permits_stretch):
			_cancelling = true
		if _cancelling:
			amount = move_toward(amount, 0.0, delta / CANCEL_OUT)
		else:
			elapsed += delta
			var length := float(Clips.DATA[name]["duration"])
			amount = smoothstep(0.0, FADE_IN, elapsed) * (1.0 - smoothstep(length - FADE_OUT, length, elapsed))
		if amount <= 0.0 and (elapsed > 0.0 or _cancelling):
			name = ""
			quiet = 0.0
		return
	if not valid:
		return
	quiet += delta
	if quiet < QUIET_INTERVALS[period % QUIET_INTERVALS.size()]:
		return
	name = "Yawn" if permits_stretch and (period % 2 == 0 or not free_hand) else "Scratch"
	# The scratch take uses the right arm. Reflect it for an occupied right hand.
	mirror = name == "Scratch" and not right_free
	period += 1
	elapsed = 0.0
	_cancelling = false

func _track(offset: int) -> Vector3:
	if name.is_empty():
		return Vector3.ZERO
	var clip: Dictionary = Clips.DATA[name]
	var frames: Array = clip["frames"]
	var t := clampf(elapsed / float(clip["duration"]), 0.0, 1.0) * float(frames.size() - 1)
	var a := int(t)
	var b := mini(a + 1, frames.size() - 1)
	var blend := t - float(a)
	if mirror and offset < 12:
		offset = (offset + 6) % 12
	var v := Vector3(lerpf(frames[a][offset], frames[b][offset], blend),
		lerpf(frames[a][offset + 1], frames[b][offset + 1], blend),
		lerpf(frames[a][offset + 2], frames[b][offset + 2], blend))
	if mirror:
		if offset < 12:
			v.x *= -1.0
		else:
			v.y *= -1.0
			v.z *= -1.0
	return v

func arm(offset: int) -> Vector3:
	return _track(offset).normalized()

func head() -> Vector3:
	return _track(12)

func mouth() -> float:
	if name != "Yawn":
		return 0.0
	var p := elapsed / float(Clips.DATA[name]["duration"])
	return smoothstep(0.16, 0.40, p) * (1.0 - smoothstep(0.58, 0.84, p)) * amount
