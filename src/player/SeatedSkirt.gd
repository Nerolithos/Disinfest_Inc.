extends RefCounted
## Front and side panels on the supplied avatar. Rear panels retain
## their original weighted cushion contact. This is presentation:
## no capsule/seat collision changes and no edits to the imported GLB/VRM.
var _rig: Skeleton3D
var _hip := -1
var _tracks: Array[Dictionary] = []
var _applied := false


func bind(rig: Skeleton3D) -> void:
	_rig = rig
	_hip = _rig.find_bone("J_Bip_C_Hips")
	_tracks.clear()
	if _hip < 0:
		return
	var inv_hips := _rig.get_bone_global_rest(_hip).affine_inverse()
	for side in ["L", "R"]:
		var sign_side := 1.0 if side == "L" else -1.0
		var thigh := _rig.find_bone("J_Bip_" + side + "_UpperLeg")
		var knee := _rig.find_bone("J_Bip_" + side + "_LowerLeg")
		if mini(thigh, knee) < 0:
			continue
		for panel in ["Front", "Side"]:
			var bone := _rig.find_bone("J_Sec_" + side + "_Skirt" + panel + "_01")
			if bone < 0:
				continue
			_tracks.append({"bone": bone, "thigh": thigh, "knee": knee, "sign": sign_side,
				"panel": panel, "local_rest": _rig.get_bone_rest(bone),
				"hip_rest": inv_hips * _rig.get_bone_global_rest(bone)})


func apply(seat_weight: float, backrest_lean: float = 0.0) -> void:
	if _tracks.is_empty():
		return
	if seat_weight <= .001:
		if _applied:
			for track in _tracks:
				var bone: int = track.bone
				var base: Transform3D = track.local_rest
				_rig.set_bone_pose_position(bone, base.origin)
				_rig.set_bone_pose_rotation(bone, base.basis.orthonormalized().get_rotation_quaternion())
			_applied = false
		return
	_applied = true
	var hips := _rig.get_bone_global_pose(_hip)
	var inv_hips := hips.affine_inverse()
	var w := smoothstep(.0, .84, seat_weight)
	var recline := smoothstep(.14, .52, -backrest_lean)
	for track in _tracks:
		var bone: int = track.bone
		var thigh := _rig.get_bone_global_pose(int(track.thigh))
		var knee := _rig.get_bone_global_pose(int(track.knee)).origin
		var leg := (inv_hips.basis * (knee - thigh.origin)).normalized()
		var thigh_bend := clampf(atan2(leg.z, -leg.y), .0, 1.88)
		# Rotate the cloth from its own belt anchors rather than from the
		# upper-leg bones: their long offset kicks the front pleats upward.
		var front: bool = track.panel == "Front"
		var angle := thigh_bend * (.77-.046*recline)
		var roll := clampf(leg.x * .28, -.08, .08)
		var root_x := float(track.sign) * .083
		var anchor := Vector3(root_x, .022, .070)
		# Keep the outer panels outside the real upper leg, even on a
		# wider bench. Do not tuck the original layered pleats into skin.
		var outward := .009 + clampf(absf(leg.x) * .05, .0, .009)
		var settle := Vector3(float(track.sign) * (outward * .5 if front else outward),
			.024+.004*recline, .033)
		var fold := Basis(Vector3.RIGHT, -angle) * Basis(Vector3.BACK, roll)
		var drape := Transform3D(fold, anchor + settle - fold * anchor)
		var base: Transform3D = track.local_rest
		var garment: Transform3D = track.hip_rest
		var goal := thigh.affine_inverse() * hips * drape * garment
		_rig.set_bone_pose_position(bone, base.origin.lerp(goal.origin, w))
		_rig.set_bone_pose_rotation(bone, base.basis.orthonormalized().get_rotation_quaternion().slerp(
			goal.basis.orthonormalized().get_rotation_quaternion(), w))
