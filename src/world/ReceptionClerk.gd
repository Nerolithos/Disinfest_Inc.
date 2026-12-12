extends Node3D
## VRoid receptionist: weighted Mandarin mouth shapes, a two-bone reach,
## and one timed transfer of the diegetic badge to the player/inventory.
signal badge_transferred

const AVATAR_PATH := "res://assets/characters/frontdesk-avatar.glb"
const FALLBACK_PATH := "res://assets/characters/receptionist.glb"
const CARD := preload("res://src/world/ReceptionBadge.gd")
const CEL := preload("res://src/player/StandardAvatarCel.gdshader")
const REACH_HOLD := 1.21
const OFFER_TIME := 1.62
const RELEASE_END := 2.22
const SHAPES := ["A","I","U","E","O"]
const CLOSE_POINTS := "，。！；：、？"
const MOUTH_GROUPS := {
	"A":"欢法办达暂卡闸南到大刷牌往快",
	"I":"迎职请您室位顶电梯抵使机禁间一及",
	"U":"入工收公用祝通楼过不无护服区东于愉",
	"E":"的时所层可侧门别了额",
	"O":"好否和我报头高作",
}

var avatar: Node3D
var rig: Skeleton3D
var face: MeshInstance3D
var badge: Node3D
var jaw_shapes: Dictionary = {}
var ch: Dictionary = {}
var _bone_indices: Dictionary = {}
var _rest: Dictionary = {}
var _age := 0.0
var _animation_origin := Vector3.ZERO
var _talk_time := -1.0
var _talk_end := 0.0
var _vowels: PackedStringArray
var _beats: PackedFloat32Array
var _beat := 0
var _gesture := -1.0
var _receiver: Node3D
var _offer_emitted := false
var _receiver_started := false
var _spoken_by_system := false
var _voice_started_at := 0.0
var _put_voice_on_hold := false
var _pinch := Vector3.ZERO

func configure() -> void:
	badge = CARD.make_card()
	add_child(badge)
	badge.hide()
	var path := AVATAR_PATH if ResourceLoader.exists(AVATAR_PATH, "PackedScene") else FALLBACK_PATH
	var model_scene := load(path) as PackedScene
	if model_scene == null:
		return
	avatar = model_scene.instantiate() as Node3D
	add_child(avatar)
	_animation_origin = avatar.position
	_collect(avatar)
	if rig:
		for i in range(rig.get_bone_count()):
			var n := String(rig.get_bone_name(i))
			if n.begins_with("J_Bip_") or n in ["J_Adj_L_FaceEye", "J_Adj_R_FaceEye"]:
				_bone_indices[n.trim_prefix("J_Bip_")] = i
				_rest[i] = rig.get_bone_rest(i)
	if _bone_indices.has("R_Hand"):
		_pose_body(0.0, 0.0)


func deliver_to(visitor: Node3D) -> bool:
	if _gesture >= 0.0:
		return false
	_receiver = visitor
	_gesture = 0.0
	_offer_emitted = false
	_receiver_started = false
	return true


func is_handing_badge() -> bool:
	return _gesture >= 0.0


func speak(line: String, secs: float) -> void:
	_talk_time = 0.0
	_talk_end = secs
	_beats = PackedFloat32Array([0.0])
	_vowels.clear()
	_beat = 0
	var size := 0.0
	for glyph in line:
		var cue := ""
		if CLOSE_POINTS.contains(glyph):
			size += 1.16 if glyph == "，" else 1.63
		else:
			size += .84 + float(glyph.unicode_at(0)%5)*.077
			for candidate in SHAPES:
				if str(MOUTH_GROUPS[candidate]).contains(glyph):
					cue = candidate
					break
			if cue.is_empty():
				cue = SHAPES[glyph.unicode_at(0)%SHAPES.size()]
		_vowels.append(cue)
		_beats.append(size)
	if size > 0.001:
		for i in _beats.size():
			_beats[i] *= secs / size
	_start_optional_voice(line)


func _collect(node: Node) -> void:
	if node is Skeleton3D and rig == null:
		rig = node
	elif node is MeshInstance3D and node.mesh != null:
		var mesh: MeshInstance3D = node
		for i in range(mesh.get_blend_shape_count()):
			var name_hint := String(mesh.mesh.get_blend_shape_name(i))
			if name_hint.begins_with("Fcl_MTH_") and name_hint.trim_prefix("Fcl_MTH_") in SHAPES:
				face = mesh
				jaw_shapes[name_hint.trim_prefix("Fcl_MTH_")] = i
			if name_hint in ["Fcl_EYE_Close","Fcl_BRW_Fun","Fcl_MTH_Up"]:
				ch[name_hint] = i
		for s in range(mesh.mesh.get_surface_count()):
			var source := mesh.get_active_material(s) as BaseMaterial3D
			if source == null:
				continue
			var material := ShaderMaterial.new()
			material.shader = CEL
			material.set_shader_parameter("albedo_texture", source.albedo_texture)
			material.set_shader_parameter("albedo_color", source.albedo_color)
			material.set_shader_parameter("alpha_cutoff", clampf(source.alpha_scissor_threshold, .22, .65))
			material.set_shader_parameter("shadow_tint", Color(0.44, 0.43, 0.48))
			material.set_shader_parameter("is_face_material", "face" in String(mesh.name).to_lower())
			material.set_shader_parameter("paper_grain", .008)
			mesh.set_surface_override_material(s, material)
	for child in node.get_children():
		_collect(child)


func _process(delta: float) -> void:
	_age += delta
	if _talk_time >= 0.0:
		_talk_time += delta
		if _talk_time >= _talk_end:
			_talk_time = -1.0
	_update_face(delta)
	var offer := 0.0
	if _gesture >= 0.0:
		_gesture += delta
		offer = smoothstep(.43,REACH_HOLD,_gesture) * (1.0-smoothstep(OFFER_TIME+.06,RELEASE_END,_gesture))
		# Godot queues configure/process separately; guard the one inventory event
		# even if a frame is skipped or the same interaction key is pressed again.
		if not _receiver_started and _gesture >= REACH_HOLD:
			_receiver_started = true
			if is_instance_valid(_receiver) and _receiver.has_method("animate_reception_accept"):
				_receiver.call("animate_reception_accept", global_position)
	_pose_body(offer, _gesture)
	_place_card()
	if _gesture >= OFFER_TIME and not _offer_emitted:
		_offer_emitted = true
		badge_transferred.emit()
	if _gesture >= RELEASE_END:
		_gesture = -1.0
		_receiver = null
	if _spoken_by_system and not DisplayServer.tts_is_speaking() and _age - _voice_started_at > .60:
		_spoken_by_system = false


func _update_face(delta: float) -> void:
	if not is_instance_valid(face):
		return
	var to_shape := ""
	var opening := 0.0
	if _talk_time >= 0.0 and not _vowels.is_empty():
		while _beat + 1 < _vowels.size() and _beats[_beat + 1] < _talk_time:
			_beat += 1
		var p := inverse_lerp(_beats[_beat],_beats[_beat+1],_talk_time)
		to_shape = _vowels[_beat]
		if not to_shape.is_empty():
			# Brief mouth closures separate syllables; punctuation consumes a full rest.
			opening = sin(PI * clampf(p,.0,1.0)) * (.63 + .075 * float(_beat%3))
	for key: String in jaw_shapes:
		var i: int = jaw_shapes[key]
		var w := opening if key == to_shape else 0.0
		face.set_blend_shape_value(i, lerpf(face.get_blend_shape_value(i), w, 1.0-exp(-delta*27.0)))
	var glance := fposmod(_age + .9, 4.32)
	var lids := smoothstep(4.04,4.09,glance) * (1.0 - smoothstep(4.13,4.23,glance))
	_set_expression("Fcl_EYE_Close", lids)
	_set_expression("Fcl_BRW_Fun", .18 if _talk_time >= .0 else .04)
	_set_expression("Fcl_MTH_Up", .14 * (1.0-maxf(opening,0.0)))


func _set_expression(key: String, value: float) -> void:
	if ch.has(key):
		face.set_blend_shape_value(int(ch[key]), value)


func _pose_body(offer: float, phase: float) -> void:
	if not is_instance_valid(rig) or not _bone_indices.has("R_Hand"):
		return
	var breath := .008*sin(_age*1.49)
	var speaking := _talk_time >= 0.0
	var greet := sin(maxf(_talk_time,0.0)*3.16)*.043 if speaking else .0
	avatar.position = _animation_origin + Vector3(0.0, -.026*offer, .075*offer)
	_angles("C_Spine", Vector3(.19*offer+breath, 0.0, 0.0))
	_angles("C_Chest", Vector3(.22*offer, .10*offer, -.049*offer))
	_angles("C_Neck",Vector3(-.11*offer+greet, 0.0, .016*offer))
	var side := 0.0
	if is_instance_valid(_receiver):
		side = clampf(to_local(_receiver.global_position).x, -.5, .5)
	_angles("C_Head", Vector3(-.14*offer-.35*greet, .20*side, -breath))
	var rest_right := Vector3(-.20, .94+breath,.105)
	var reach_right := Vector3(-.23 + .17*side, 1.29, .606)
	var wrist := rest_right.lerp(reach_right, offer)
	_solve_arm("R", wrist, Vector3(-.77,-1.0,-.16))
	_solve_arm("L", Vector3(.215,.97,.12+offer*.095), Vector3(.72,-1.0,-.20))
	# VRoid's right fingers grow along local -X. Give the pinching hand a
	# stable roll so the badge front remains readable rather than spinning.
	var fingers := Vector3(-.48,-.86,.20).lerp(Vector3(.44,-.06,.89), offer).normalized()
	var x := -fingers
	var z := x.cross(Vector3(.04,1.0,.09)).normalized()
	var y := z.cross(x).normalized()
	_orient("R_Hand", Basis(x,y,z))
	var release := smoothstep(1.46,OFFER_TIME,phase) if phase >= .0 else 0.0
	var curl := lerpf(.24,.42,offer)*(1.0-release*.85)
	for digit: String in ["Index","Middle","Ring","Little"]:
		var flex := curl*.32 if digit=="Index" else curl
		_angles("R_"+digit+"1",Vector3(0,0,flex))
		_angles("R_"+digit+"2",Vector3(0,0,flex*.73))
		_angles("R_"+digit+"3",Vector3(0,0,flex*.61))
	_angles("R_Thumb1",Vector3(.26*offer,.25*offer,.20*offer))
	_angles("R_Thumb2",Vector3(.10*offer,-.42*offer,.20*offer))
	var socket := rig.get_bone_global_pose(int(_bone_indices["R_Hand"]))
	var pad := socket * Vector3(-.085,.011,.013)
	if _bone_indices.has("R_Index3") and _bone_indices.has("R_Thumb3"):
		var index: int = _bone_indices["R_Index3"]
		var thumb: int = _bone_indices["R_Thumb3"]
		var index_pose := rig.get_bone_global_pose(index)
		var thumb_pose := rig.get_bone_global_pose(thumb)
		# Use the posed fingertips rather than a floating wrist offset. A short
		# reach past the last joint places the edge at the actual index pad.
		var tip := index_pose.origin - index_pose.basis.x.normalized() * .008
		var grip := tip.lerp(thumb_pose.origin, .34)
		pad = pad.lerp(grip, offer*.92)
	_pinch = rig.to_global(pad)


func _solve_arm(side: String, target: Vector3, pole: Vector3) -> void:
	var upper := side+"_UpperArm"
	var lower := side+"_LowerArm"
	var end := side+"_Hand"
	if not _bone_indices.has(end):
		return
	var upper_idx: int = _bone_indices[upper]
	var lower_idx: int = _bone_indices[lower]
	var tip_idx: int = _bone_indices[end]
	var root := rig.get_bone_global_pose(upper_idx).origin
	var upper_len := Vector3(_rest[lower_idx].origin).length()
	var lower_len := Vector3(_rest[tip_idx].origin).length()
	var ray := (target-root).normalized()
	var d := clampf(root.distance_to(target), absf(upper_len-lower_len)+.0005, upper_len+lower_len-.0005)
	var proj := (upper_len*upper_len-lower_len*lower_len+d*d)/(2.0*d)
	var h := sqrt(maxf(upper_len*upper_len-proj*proj,0.0))
	var elbow := root + ray*proj + (pole - pole.dot(ray)*ray).normalized()*h
	_aim(upper,lower,elbow-root)
	_aim(lower,end,root+ray*d - rig.get_bone_global_pose(lower_idx).origin)


func _angles(name_hint: String, euler: Vector3) -> void:
	var i := int(_bone_indices.get(name_hint,-1))
	if i >= 0:
		var rest: Transform3D = _rest[i]
		rig.set_bone_pose_rotation(i,rest.basis.orthonormalized().get_rotation_quaternion() * Quaternion.from_euler(euler))


func _aim(name_hint: String, tip_hint: String, direction: Vector3) -> void:
	var i: int = _bone_indices[name_hint]
	var tip: int = _bone_indices[tip_hint]
	var rest: Transform3D = _rest[i]
	var tip_rest: Transform3D = _rest[tip]
	var parent := rig.get_bone_parent(i)
	var inv := rig.get_bone_global_pose(parent).basis.inverse() if parent >= 0 else Basis.IDENTITY
	var r := (rest.basis * tip_rest.origin).normalized()
	var q := Quaternion(r, (inv * direction).normalized())
	rig.set_bone_pose_rotation(i,(q*rest.basis.orthonormalized().get_rotation_quaternion()).normalized())


func _orient(name_hint: String, world_frame: Basis) -> void:
	var i: int = _bone_indices[name_hint]
	var inv := rig.get_bone_global_pose(rig.get_bone_parent(i)).basis.inverse()
	rig.set_bone_pose_rotation(i,(inv * world_frame).orthonormalized().get_rotation_quaternion())


func _place_card() -> void:
	if not is_instance_valid(badge):
		return
	badge.visible = _gesture >= .49 and _gesture < OFFER_TIME
	if not badge.visible:
		return
	var near_hand := to_local(_pinch) if is_instance_valid(rig) and _bone_indices.has("R_Hand") else Vector3(-.26,1.35,.68)
	var slip := smoothstep(1.42,OFFER_TIME,_gesture)
	# At close range, the visitor's left-hand reaching gesture meets the card
	# in the foreground. The card never flies across the lobby if they step back.
	var toward_viewer := Vector3(.04,0,.07)
	if is_instance_valid(_receiver):
		var receiver_local := to_local(_receiver.global_position)
		toward_viewer.x = clampf((receiver_local.x - near_hand.x) * .26,-.085,.085)
	badge.position = near_hand + Vector3(.048,.011,.011) + toward_viewer*slip
	badge.rotation = Vector3(lerpf(.075,-.30,slip),-.17,.10*(1.0-slip))
	badge.scale = Vector3.ONE * (1.0-smoothstep(.93,1.0,slip)*.44)


func _start_optional_voice(line: String) -> void:
	if DisplayServer.get_name()=="headless" or not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	if not ProjectSettings.get_setting("audio/general/text_to_speech", false):
		return
	_finish_our_voice()
	if DisplayServer.tts_is_speaking() or DisplayServer.tts_is_paused():
		return
	var voices := DisplayServer.tts_get_voices_for_language("zh")
	if voices.is_empty():
		return
	var voice := voices[0]
	for candidate in voices:
		if candidate.to_lower().contains("ting"):
			voice=candidate
			break
	var level := 42
	var idx := AudioServer.get_bus_index("Master")
	if idx >= 0:
		if AudioServer.is_bus_mute(idx):
			return
		level = roundi(float(level)*db_to_linear(AudioServer.get_bus_volume_db(idx)))
	if level <= 0:
		return
	DisplayServer.tts_speak(line,voice,clampi(level,1,100),1.02,1.03,get_instance_id(),false)
	_spoken_by_system=true
	_voice_started_at=_age


func _finish_our_voice() -> void:
	if _spoken_by_system:
		DisplayServer.tts_stop()
		_spoken_by_system=false
		_put_voice_on_hold=false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and _spoken_by_system and DisplayServer.tts_is_speaking() and not DisplayServer.tts_is_paused():
		DisplayServer.tts_pause()
		_put_voice_on_hold = true
	elif what == NOTIFICATION_UNPAUSED and _put_voice_on_hold:
		_put_voice_on_hold = false
		if _spoken_by_system:
			DisplayServer.tts_resume()
	elif what == NOTIFICATION_EXIT_TREE:
		_finish_our_voice()
