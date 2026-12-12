extends RefCounted
## One grounded traversal or seated interaction; never ignores level collision
## during a vault. Sitting excludes ONLY its validated seat hull.
const RADIUS := 0.30
const STAND_HEIGHT := 1.52
const VAULT_HEIGHT := 1.00
const SIT_HEIGHT := 0.99
const CLEARANCE := RADIUS + 0.10
const SEAT_HULL := &"avatar_seat"
const CROSS_HULL := &"avatar_cross"
const TOPPER := &"avatar_vault_topper"
const CLIP := preload("res://assets/animations/quaternius_furniture_actions.gd")
const SIT_IN := 0.65
const SEAT_SETTLE := 0.23
const SIP_TIME := 2.0 * 1.29
const SIT_OUT := 0.67
const SIP_START := SIT_IN + SEAT_SETTLE
const SIP_END := SIP_START + SIP_TIME
const SEAT_DURATION := SIP_END + SIT_OUT

# Measured against the fitted CC0 meshes, not an assumed AABB midpoint.
# pan: local facing sign, actual surface / height, pelvis contact Z / depth.
# feet: lateral/forward metres from pelvis projection (then grounded separately).
# The pool's long stretched daybed cannot be used with an upright sit clip.
const SEATS := {
	"chair": {"pan":Vector3(1.0,.500,-.005),"lean":-.072,"roll":.013,"pelvis":.120,"tilt":-.25,
		"left_foot":Vector2(.111,.357),"right_foot":Vector2(-.103,.392),"toe":.075},
	"task_chair": {"pan":Vector3(1.0,.485,.042),"lean":.133,"roll":.023,"pelvis":.126,"tilt":-.24,
		"left_foot":Vector2(.123,.376),"right_foot":Vector2(-.119,.318),"toe":.13},
	"lounge_chair": {"pan":Vector3(1.0,.352,.123),"lean":-.553,"roll":-.023,"pelvis":.135,"tilt":-.27,
		"left_foot":Vector2(.148,.545),"right_foot":Vector2(-.158,.502),"toe":.115,
		"left_arm":Vector3(.404,.586,.21)},
	"pool_bench": {"pan":Vector3(1.0,.731,.033),"lean":.202,"roll":.037,"pelvis":.101,"tilt":-.23,
		"left_foot":Vector2(.169,.340),"right_foot":Vector2(-.158,.265),"toe":.215},
}
const TABLES := ["office_desk", "office_desk_alt", "conference_table", "coffee_table", "side_table"]

var data: Dictionary = {}
var age := 0.0
var mode := ""
var going_back := false
var _stand_requested := false
var vault_obstructed := false
var _probe := CapsuleShape3D.new()


func active() -> bool:
	return not mode.is_empty()


# Centre-to-rim distance has to fit the operator's actual thigh length.
# Trim only the fitted depth when a generated size exceeds
# the measured ergonomic range. Both the visible prop and its hull use this.
static func fitted_seat_footprint(id: String, footprint: Vector2) -> Vector2:
	var max_depth: float = {"chair":.545,"lounge_chair":.820}.get(id,INF)
	return Vector2(footprint.x,minf(footprint.y,max_depth))


static func tag(body: StaticBody3D, size: Vector3, id: String) -> void:
	if SEATS.has(id):
		var calibrated := fitted_seat_footprint(id,Vector2(size.x,size.z))
		if size.z<=calibrated.y+.005:
			body.set_meta(SEAT_HULL, {"size": size, "id": id, "profile": SEATS[id].pan})
			body.add_to_group("avatar_seats")
		body.set_meta(CROSS_HULL, {"size": size, "kind": "chair", "id": id})
	elif id in TABLES:
		body.set_meta(CROSS_HULL, {"size": size, "kind": "desk"})


static func mark_topper(node: Node3D, local_bounds: AABB) -> void:
	if local_bounds.has_surface():
		node.set_meta(TOPPER, local_bounds)
		node.add_to_group(TOPPER)


func try_vault(pawn: CharacterBody3D, heading: Vector3, measured_speed: float) -> bool:
	vault_obstructed = false
	var here := pawn.global_position
	var direction := Vector3(heading.x, 0.0, heading.z).normalized()
	if direction.length_squared() < 0.8:
		return false
	var forward_probe := lerpf(0.86, 1.19, smoothstep(2.5, 6.35, measured_speed))
	var q := PhysicsRayQueryParameters3D.create(here + Vector3.UP * 0.42, here + Vector3.UP * 0.42 + direction * forward_probe, pawn.collision_mask, [pawn.get_rid()])
	var world := pawn.get_world_3d().direct_space_state
	var hit := world.intersect_ray(q)
	# Low coffee tables and benches can sit below the chest probe.
	if hit.is_empty():
		q.from.y -= 0.18
		q.to.y -= 0.18
		hit = world.intersect_ray(q)
	if hit.is_empty() or not (hit.collider is StaticBody3D):
		return false
	var obstacle := hit.collider as StaticBody3D
	if not obstacle.has_meta(CROSS_HULL):
		return false
	vault_obstructed = true
	if Vector3(hit.normal).dot(-direction) < 0.67:
		return false
	var info: Dictionary = obstacle.get_meta(CROSS_HULL)
	var dims: Vector3 = info.size
	var top := obstacle.global_position.y + dims.y * 0.5
	if top - here.y < 0.27 or top - here.y > 1.08:
		return false

	var local_dir := obstacle.global_basis.inverse() * direction
	var local_hit := obstacle.to_local(Vector3(hit.position)) + local_dir * 0.003
	var across := _exit_distance(local_hit, local_dir, dims * 0.5)
	var is_desk: bool = info.kind == "desk"
	if across < 0.37 or across > (2.24 if is_desk else 1.22):
		return false
	var x_edge := (Vector3(hit.position) - here).dot(direction)
	var from_edge := maxf(0.0, x_edge - CLEARANCE)
	var to_edge := x_edge + across + CLEARANCE
	var horizontal := here + direction * (to_edge + (0.24 if is_desk else 0.16))
	var landing := _floor_at(pawn, horizontal, here.y, obstacle)
	if not landing.is_finite() or absf(landing.y - here.y) > 0.17:
		return false
	var across_clear := top + 0.115
	var p := {
		"from": here, "to": landing, "direction": direction,
		"rise_at": from_edge, "fall_at": to_edge,
		"total": Vector3(landing.x-here.x, 0.0, landing.z-here.z).length(),
		"top": across_clear, "kind": "desk" if is_desk else "chair",
		"duration": (0.79 + across * 0.19) if is_desk else (0.65 + across * 0.15),
	}
	var side := direction.cross(Vector3.UP).normalized()
	var contact_xy := Vector3(hit.position) + direction * (0.085 if is_desk else 0.065) + side * 0.19
	var local_palm := obstacle.to_local(contact_xy)
	local_palm.x = clampf(local_palm.x, -dims.x * 0.5 + 0.07, dims.x * 0.5 - 0.07)
	local_palm.z = clampf(local_palm.z, -dims.z * 0.5 + 0.06, dims.z * 0.5 - 0.06)
	if is_desk:
		local_palm.y = dims.y * 0.50
	else:
		var chair_id := str(info.get("id", ""))
		if chair_id == "pool_bench":
			local_palm.y = dims.y * 0.43
		elif chair_id == "lounge_chair":
			# These two supports are the thin arm rims, not the air above
			# the center of the cushion.
			local_palm.x = (-1.0 if local_palm.x < 0.0 else 1.0) * dims.x * 0.40
			local_palm.y = dims.y * 0.14
		else:
			var toward_front: bool = local_dir.z > 0.47
			local_palm.z = -dims.z * 0.32 if toward_front else dims.z * 0.18
			local_palm.y = dims.y * (0.45 if toward_front else 0.025)
	p["palm"] = obstacle.to_global(local_palm) + Vector3.UP * 0.003
	# Validate the actual full trajectory, including ceiling and the original
	# obstacle, with the same reduced but still solid player capsule as playback.
	if is_desk and _topper_blocks(pawn, p):
		return false
	if not _space_free(pawn, landing, STAND_HEIGHT, null):
		return false
	var prev := here
	for sample_i in range(1, 29):
		var waypoint := vault_point(p, float(sample_i) / 28.0)
		if not _segment_clear(pawn, prev, waypoint, VAULT_HEIGHT, null):
			return false
		prev = waypoint
	_start(p, "vault")
	return true


func _topper_blocks(pawn: CharacterBody3D, plan: Dictionary) -> bool:
	var dir: Vector3 = plan.direction
	var here: Vector3 = plan.from
	var margin := RADIUS * 1.18
	for node in pawn.get_tree().get_nodes_in_group(TOPPER):
		var prop := node as Node3D
		if not is_instance_valid(prop) or prop.global_position.distance_squared_to(here) > 18.0:
			continue
		var bounds: AABB = prop.get_meta(TOPPER)
		bounds = prop.global_transform * bounds
		var along := (bounds.get_center() - here).dot(dir)
		if along < plan.rise_at - 0.24 or along > plan.fall_at + 0.16:
			continue
		var point := here + dir * along
		point.y = clampf(float(plan.top), bounds.position.y, bounds.end.y)
		if not bounds.grow(margin).has_point(point):
			continue
		# Lamps/screens can block the physical body. Thin objects below the
		# vault trajectory do not block a long otherwise-empty tabletop.
		if bounds.end.y >= float(plan.top) - 0.07:
			return true
	return false


func try_sit(pawn: CharacterBody3D) -> bool:
	var here := pawn.global_position
	var nearest := 1.22
	var chosen: Dictionary = {}
	for node in pawn.get_tree().get_nodes_in_group("avatar_seats"):
		var body := node as StaticBody3D
		if not is_instance_valid(body):
			continue
		if here.distance_squared_to(body.global_position) > 4.0:
			continue
		var meta: Dictionary = body.get_meta(SEAT_HULL)
		var dims: Vector3 = meta.size
		var profile: Vector3 = meta.profile
		var fit: Dictionary = SEATS[meta.id]
		var front := (body.global_basis.z * profile.x).normalized()
		var side := Vector3.UP.cross(front).normalized()
		var base_y := body.global_position.y - dims.y * 0.5
		var base := Vector3(body.global_position.x, base_y, body.global_position.z)
		var offset := Vector3(here.x-base.x, 0.0, here.z-base.z)
		# No sitting backwards through the backrest or through a shared wall.
		if offset.dot(front) < 0.17:
			continue
		var center := base + front * (dims.z * profile.z)
		var stage := base + front * (dims.z * 0.5 + CLEARANCE)
		var distance := stage.distance_to(here)
		if distance > nearest or absf(here.y - base_y) > 0.24:
			continue
		var feet := _floor_at(pawn, stage, here.y, body)
		if not feet.is_finite() or absf(feet.y - here.y) > 0.14:
			continue
		center.y = feet.y
		if not _segment_clear(pawn, here, feet, STAND_HEIGHT, null) or not _space_free(pawn, feet, STAND_HEIGHT, null):
			continue
		if not _segment_clear(pawn, feet, center, SIT_HEIGHT, body) or not _space_free(pawn, center, SIT_HEIGHT, body):
			continue
		var actual_height := base_y + dims.y * profile.y - feet.y
		if actual_height < 0.24 or actual_height > 0.65:
			continue
		var front_edge := dims.z * (0.5 - profile.z)
		var left := _seat_foot(pawn,body,center,side,front,fit.left_foot,front_edge)
		var right := _seat_foot(pawn,body,center,side,front,fit.right_foot,front_edge)
		if not left.is_finite() or not right.is_finite():
			continue
		var arm := Vector3.INF
		if fit.has("left_arm"):
			var guide: Vector3 = fit.left_arm
			arm = base + side*(guide.x*dims.x) + Vector3.UP*(guide.y*dims.y+.013) + front*(guide.z*dims.z)
		nearest = distance
		chosen = {"seat":body,"from":here,"stage":feet,"center":center,"dir":front,"seat_height":actual_height,
			"seat_id":meta.id,"lean":fit.lean,"roll":fit.roll,"pelvis":fit.pelvis,"tilt":fit.tilt,"toe":fit.toe,
			"left_foot":left,"right_foot":right,"left_arm":arm}
	if chosen.is_empty():
		return false
	pawn.add_collision_exception_with(chosen.seat)
	_start(chosen, "seat")
	return true


static func _seat_foot(pawn: CharacterBody3D, body: StaticBody3D, center: Vector3, lateral: Vector3,
		front: Vector3, stance: Vector2, front_edge: float) -> Vector3:
	# Keep the heel in front of the actual seat pan, never below a skirt,
	# bench crossbar, or cover. Sample each shoe's ground, not just the pelvis.
	var heel := center + lateral*stance.x + front*maxf(stance.y,front_edge+.051)
	var support := _floor_at(pawn,heel,center.y,body)
	if not support.is_finite() or absf(support.y-center.y)>.075:
		return Vector3.INF
	# The standing capsule needs an offset; the visible sole does not.
	return support - Vector3.UP*.011


func _start(plan: Dictionary, next: String) -> void:
	data = plan
	mode = next
	age = 0.0
	going_back = false
	_stand_requested = false


func clear(pawn: CharacterBody3D) -> void:
	if active() and is_instance_valid(data.get("seat")):
		pawn.remove_collision_exception_with(data.seat)
	mode = ""
	data = {}
	_stand_requested = false


func request_stand() -> void:
	if mode == "seat":
		# Finish lowering the cup before playing the existing rise clip.
		_stand_requested = true


func try_emergency_exit(pawn: CharacterBody3D) -> void:
	if mode == "vault":
		going_back = true
	elif mode == "seat":
		# Before contacting the seat, the original entry is still valid;
		# once seated, use the same checked exit as the normal get-up.
		var end: Vector3 = data.stage
		if _segment_clear(pawn, pawn.global_position, end, SIT_HEIGHT, data.seat) and _space_free(pawn, end, STAND_HEIGHT, null):
			pawn.move_and_collide(end - pawn.global_position)
			clear(pawn)
		else:
			request_stand()


static func vault_point(plan: Dictionary, phase: float) -> Vector3:
	var v := clampf(phase, 0.0, 1.0)
	var a := 0.31 if plan.kind == "desk" else 0.37
	var b := 0.72 if plan.kind == "desk" else 0.66
	var travelled: float
	var height: float
	if v < a:
		var f := smoothstep(0.085, a, v)
		travelled = float(plan.rise_at) * smoothstep(0.0, a * 0.53, v)
		height = lerpf(float(plan.from.y), plan.top, f)
	elif v < b:
		var f := smoothstep(a, b, v)
		travelled = lerpf(plan.rise_at, plan.fall_at, f)
		height = float(plan.top) + sin(f * PI) * (0.05 if plan.kind == "desk" else 0.08)
	else:
		var f := smoothstep(b, 1.0, v)
		travelled = lerpf(plan.fall_at, plan.total, f)
		height = lerpf(plan.top, plan.to.y, f)
	var p: Vector3 = plan.from + Vector3(plan.direction) * travelled
	p.y = height
	return p


func advance(pawn: CharacterBody3D, dt: float) -> Dictionary:
	if mode == "vault":
		var dur := float(data.duration)
		var next_age := clampf(age + (dt if not going_back else -dt * 1.24), 0.0, dur)
		var phase := next_age / dur
		var target := vault_point(data, phase)
		var hit := pawn.move_and_collide(target - pawn.global_position, false, 0.002, false, 3)
		if hit != null and phase > 0.02 and phase < 0.98:
			if going_back:
				# An unforeseen dynamic actor closed both directions. Never
				# leave the capsule frozen or reposition it through that body.
				return {"done": true, "landed": false}
			going_back = true
			return _vault_pose(age / dur)
		age = next_age
		if next_age >= dur or (going_back and next_age <= 0.0):
			return {"done": true, "landed": next_age >= dur}
		return _vault_pose(phase)
	if mode == "seat":
		if not is_instance_valid(data.get("seat")):
			return {"done": true}
		var limit := SEAT_DURATION if _stand_requested else SIP_END
		var next_age := minf(age + dt, limit)
		var before := pawn.global_position
		var target: Vector3
		if next_age < SIT_IN:
			var first := Vector3(data.from).lerp(data.stage, smoothstep(0.0, 0.28, next_age))
			target = first.lerp(data.center, smoothstep(0.24, SIT_IN, next_age))
		elif next_age <= SIP_END:
			target = data.center
		else:
			var stand_time := next_age - SIP_END
			target = Vector3(data.center).lerp(data.stage, smoothstep(0.02, SIT_OUT * 0.88, stand_time))
		if before.distance_squared_to(target) > 0.000002:
			var blocked := pawn.move_and_collide(target - before, false, 0.002, false, 2)
			if blocked != null and pawn.global_position.distance_to(target) > 0.023:
				if age < SIT_IN:
					try_emergency_exit(pawn)
					return {"done": not active()} if not active() else _seat_pose(age)
				# An enemy may briefly block getting up. Remain where the
				# sweep stopped and retry, rather than standing inside it.
				return _seat_pose(age)
		age = next_age
		if age >= SEAT_DURATION:
			return {"done": true}
		return _seat_pose(age)
	return {"done": true}


func _vault_pose(p: float) -> Dictionary:
	return {"action": "Vault_Desk" if data.kind == "desk" else "Vault_Chair", "phase": p,
		"palm": data.palm, "heading": data.direction}


func _seat_pose(t: float) -> Dictionary:
	var stand := SIP_END
	var sip := clampf((t-SIP_START) / SIP_TIME, 0.0, 1.0)
	var sipping := t >= SIP_START and t < stand
	var name := "Seat_Down" if t < SIT_IN else ("Seat_Up" if t > stand else ("Seat_Sip" if sipping else "Seat_Idle"))
	var phase := t / SIT_IN if t < SIT_IN else ((t-stand) / SIT_OUT if t > stand else (sip if sipping else 0.50))
	return {"action":name,"phase":phase,"seat_height":data.seat_height,"heading":data.dir,
		"seat_id":data.seat_id,"lean":data.lean,"roll":data.roll,"pelvis":data.pelvis,"tilt":data.tilt,"toe":data.toe,
		"left_foot":data.left_foot,"right_foot":data.right_foot,"left_arm":data.left_arm,
		"seat_blend": smoothstep(0.26, SIT_IN, t) * (1.0 - smoothstep(stand, SEAT_DURATION - .014, t)),
		"bottle": sipping and preload("res://src/player/AvatarSipProp.gd").cup_visible(sip)}


static func sampled(clip: String, p: float) -> PackedFloat32Array:
	var rows: Array = CLIP.CLIPS[clip]
	var at := clampf(p, 0.0, 1.0) * (rows.size() - 1)
	var a := floori(at)
	var b := mini(a + 1, rows.size() - 1)
	var row := PackedFloat32Array()
	for i in rows[a].size():
		row.append(lerpf(rows[a][i], rows[b][i], at - a))
	return row


static func _exit_distance(at: Vector3, direction: Vector3, half: Vector3) -> float:
	var out := INF
	for i in [0, 2]:
		if absf(direction[i]) > 0.0001:
			var boundary := half[i] if direction[i] > 0.0 else -half[i]
			out = minf(out, (boundary - at[i]) / direction[i])
	return out


func _query(pawn: CharacterBody3D, at: Vector3, tall: float, ignored: StaticBody3D) -> PhysicsShapeQueryParameters3D:
	_probe.radius = RADIUS
	_probe.height = tall
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (tall * 0.5 + 0.026))
	q.collision_mask = pawn.collision_mask
	var excepts: Array[RID] = [pawn.get_rid()]
	if is_instance_valid(ignored):
		excepts.append(ignored.get_rid())
	q.exclude = excepts
	q.margin = 0.008
	return q


func _segment_clear(pawn: CharacterBody3D, at: Vector3, target: Vector3, tall: float, ignored: StaticBody3D) -> bool:
	var query := _query(pawn, at, tall, ignored)
	var world := pawn.get_world_3d().direct_space_state
	query.motion = target - at
	var r := world.cast_motion(query)
	if r.size() == 2 and r[0] < 0.999:
		return false
	return _space_free(pawn, target, tall, ignored)


func _space_free(pawn: CharacterBody3D, at: Vector3, tall: float, ignored: StaticBody3D) -> bool:
	return pawn.get_world_3d().direct_space_state.intersect_shape(_query(pawn, at, tall, ignored), 1).is_empty()


static func _floor_at(pawn: CharacterBody3D, target: Vector3, y: float, ignored: StaticBody3D) -> Vector3:
	target.y = y + 0.23
	var excepts: Array[RID] = [pawn.get_rid()]
	if is_instance_valid(ignored):
		excepts.append(ignored.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(target, target - Vector3.UP * 0.48, 1, excepts)
	var hit := pawn.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or Vector3(hit.normal).y < 0.78 or (hit.collider as Node).has_meta(CROSS_HULL):
		return Vector3.INF
	return Vector3(hit.position) + Vector3.UP * 0.012
