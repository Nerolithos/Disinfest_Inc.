extends RefCounted
## Time warp for one continuous run, heel skid and step-out.
const DURATION := 0.88
const LOW_BEGIN := 0.27
const LOW_END := 0.70
const RECOVERY := 0.72
const REACH := 0.69
const PEAK_SPEED := 9.55

static func drive(p: float, entry_speed: float) -> float:
	var burst := lerpf(entry_speed, PEAK_SPEED, smoothstep(0.0, 0.18, p))
	var decel := lerpf(burst, 1.73, smoothstep(0.23, RECOVERY, p))
	return decel * (1.0 - smoothstep(RECOVERY, 1.0, p))

static func ease_window(a: float, b: float, phase: float) -> float:
	var t := clampf((phase - a) / (b - a), 0.0, 1.0)
	# Quintic blend: velocity and acceleration both meet at overlap ends.
	return t * t * t * (10.0 + t * (-15.0 + 6.0 * t))

static func crouch_amount(p: float) -> float:
	return ease_window(0.12, 0.38, p) * (1.0 - ease_window(0.67, 0.99, p))
