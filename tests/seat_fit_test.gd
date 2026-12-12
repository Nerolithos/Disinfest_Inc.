extends SceneTree
## Real Main controller, actual shipped chair triangles and actual E.
## The smaller chair types are staged with production fit sizes in open lobby
## positions so the regression measures their contact, not randomized desk obstructions.
const ACTION := preload("res://src/player/AvatarFurnitureAction.gd")
var good := 0
var bad := 0
var main: Node3D
var player: CharacterBody3D
var skeleton: Skeleton3D
var proof := ""
var profiles: Dictionary = {}
var skin_samples: Dictionary = {"shoe_l":[],"shoe_r":[],"shorts":[],"hand_l":[],"knee_l":[],"knee_r":[]}
var body_skin: Skin

func _initialize() -> void: _run.call_deferred()

func _check(valid: bool, label: String) -> void:
	if valid: good+=1
	else: bad+=1; printerr("SEAT FIT: ",label)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seat-proof=/tmp/") and DisplayServer.get_name()!="headless":
			proof=arg.trim_prefix("--seat-proof=")
			DirAccess.make_dir_recursive_absolute(proof)
	main=load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	current_scene=main
	await process_frame
	player=main.get_node_or_null("Player")
	if not is_instance_valid(player):
		printerr("SEAT FIT: no actual player")
		quit(2)
		return
	main._on_start_new_game(22209,0)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	skeleton=player.get("_skeleton")
	_pick_skinned_vertices()
	var lobby: Node3D=main.get("_current_scene")
	var real_chair := get_nodes_in_group("avatar_seats")[0] as StaticBody3D
	await _case(lobby,real_chair,"lounge_chair")
	for spec in [["chair",Vector3(-4.6,.026,-.1),Vector2(.564,.611),.91,.24],
			["task_chair",Vector3(-.1,.026,4.15),Vector2(.611,.64),.96,-.17],
			["pool_bench",Vector3(4.45,.026,2.57),Vector2(1.316,.517),.54,.26]]:
		_check(lobby._place_open_prop(spec[0],spec[1],spec[4],spec[2],spec[3],true),
			"actual shipped prop loaded via production art and physics placement: "+spec[0])
		await _frames(2)
		var last := get_nodes_in_group("avatar_seats")[-1] as StaticBody3D
		await _case(lobby,last,spec[0])
	_check(profiles.size()==4,"all four seat silhouettes exercised")
	if profiles.size()==4:
		_check(profiles.lounge_chair.pitch < -.105 and profiles.pool_bench.pitch > .105
			and profiles.task_chair.pitch > profiles.chair.pitch + .024,"measured recline, upright and forward postures are different in the actual rig")
		_check(profiles.pool_bench.stance > profiles.chair.stance+.055
			and profiles.lounge_chair.reach > profiles.task_chair.reach+.095,"distinct grounded shoe spacing and stride")
	print("SEAT FITS %d/%d" % [good,good+bad])
	var audio:=root.get_node("AudioManager")
	for child in audio.get_children():
		if child.has_method("stop"):child.stop()
	main.queue_free()
	await process_frame
	audio.queue_free()
	await process_frame
	await create_timer(.25,true).timeout
	quit(0 if bad==0 else 1)

func _case(lobby: Node3D, seat: StaticBody3D, id: String) -> void:
	var meta: Dictionary=seat.get_meta(ACTION.SEAT_HULL)
	_check(meta.id==id,"metadata selects the matching measured pan "+id)
	var side:=seat.global_basis.x.normalized()
	var forward:=seat.global_basis.z.normalized()
	var base:=seat.global_position-Vector3.UP*float(meta.size.y)*.5
	var body_offset:=forward*(float(meta.size.z)*.5+.47)
	var foot_in:=base+body_offset
	player.global_position=foot_in+Vector3.UP*.073
	player.velocity=Vector3.ZERO
	var camera: Node3D=main.get_node("CameraRig")
	camera.set("yaw",atan2(forward.x,forward.z))
	camera.set("iso_yaw",camera.get("yaw"))
	await _frames(16)
	_key(KEY_E,true);await _frames(3);_key(KEY_E,false)
	var action=player.get("_furniture")
	_check(action.mode=="seat" and action.data.seat==seat,"real E enters chosen fitted chair "+id)
	if action.mode!="seat":return
	var plan: Dictionary=action.data.duplicate()
	var triangles:=PackedVector3Array()
	for n in lobby.get_children():
		if n==seat or not n is Node3D:continue
		var target: Node3D=n
		if target.global_position.distance_squared_to(base)<.0003 and target.has_node("Model"):
			_collect(target,target,triangles)
			break
	_check(not triangles.is_empty(),"audited actual imported chair vertices "+id)
	var pan_rel:=Vector3(0,0,float(meta.profile.z)*float(meta.size.z))
	var seat_surface:=_touch_height(Vector3(pan_rel.x,1.25,pan_rel.z),Vector3(pan_rel.x,.21,pan_rel.z),triangles)
	_check(is_finite(seat_surface) and absf(seat_surface-float(meta.profile.y)*float(meta.size.y))<.019,
		"profile meets the real upholstered/wood surface "+id+" ray="+str(seat_surface))
	for sample in range(6):
		await _frames(4)
		if id!="lounge_chair":
			_lap_check(id+" entering "+str(sample),false)
	await _frames(18)
	_check(action.mode=="seat","reached supported stationary pose "+id)
	if action.mode!="seat":return
	var pelvis:=_bone("J_Bip_C_Hips")
	var chest:=_bone("J_Bip_C_Chest")
	var axle:=chest-pelvis
	var hip_height:=pelvis.y-base.y
	var actual_pan_y:=seat_surface
	var foot_l:=_bone("J_Bip_L_Foot")
	var foot_r:=_bone("J_Bip_R_Foot")
	var l_target: Vector3=plan.left_foot
	var r_target: Vector3=plan.right_foot
	var fit_xz:=maxf(Vector2(foot_l.x-l_target.x,foot_l.z-l_target.z).length(),Vector2(foot_r.x-r_target.x,foot_r.z-r_target.z).length())
	_check(absf(hip_height-actual_pan_y-float(ACTION.SEATS[id].pelvis))<.034,"pelvis supported on the true seat, not box midpoint "+id+" offset="+str(hip_height-actual_pan_y))
	_check(fit_xz<.053,"both ankles meet their own measured foot plan "+id+" error="+str(fit_xz))
	var sole_l := _sole_clearance("shoe_l",l_target.y-.001)
	var sole_r := _sole_clearance("shoe_r",r_target.y-.001)
	_check(absf(sole_l)<.023 and absf(sole_r)<.023,
		"actual deformed shoe soles meet the floor "+id+": "+str(Vector2(sole_l,sole_r)))
	var samples := _contact_samples("shorts",base,seat,triangles,pan_rel,Vector2(.151,.121),seat_surface,.09)
	var shortest := _min_contact(samples)
	_check(shortest>-.014 and shortest<.022,"body, excluding secondary skirt chains, meets the physical pan "+id+": "+str(shortest))
	var patches := _pelvis_patches(samples,pan_rel)
	print("SEAT PATCHES ",id," [left/rear, right/rear, left/front, right/front] samples/near-contact/low decile ",patches)
	_check(patches[0][0]>=10 and patches[1][0]>=10 and patches[2][0]>=10 and patches[3][0]>=10,
		"both sides and both depths are represented by actual body vertices "+id)
	_check(patches[2][1]>=4 and patches[3][1]>=4,
		"left and right support areas, not a single lowest point "+id)
	_check(axle.length()>.1,"actual seated torso was evaluated "+id)
	var behind:=_local(pelvis-forward*.08,base,seat)
	var chest_local:=_local(chest,base,seat)
	_check(not _crosses(chest_local,_local(chest-forward*.105,base,seat),triangles)
		and not _crosses(_local(pelvis,base,seat),behind,triangles),"backrest stays behind the torso and pelvis "+id)
	var elbow:=_bone("J_Bip_L_LowerArm")
	var wrist:=_bone("J_Bip_L_Hand")
	var forearm_ok:=not _crosses(_local(elbow,base,seat),_local(wrist,base,seat),triangles)
	_check(forearm_ok,"non-drinking forearm remains above or inside the armrest "+id)
	if id=="lounge_chair":
		var rail: Vector3 = ACTION.SEATS[id].left_arm
		var rail_center := rail*Vector3(meta.size)
		var palm_clear := _min_contact(_contact_samples("hand_l",base,seat,triangles,rail_center,Vector2(.033,.10),rail_center.y,.055))
		_check(palm_clear>-.008 and palm_clear<.014,"left hand rests on the real rail instead of floating or clipping: "+str(palm_clear))
		print("SEAT ARMRAIL clearance=",palm_clear)
	var knee_left:=_local(_bone("J_Bip_L_LowerLeg"),base,seat)
	var knee_right:=_local(_bone("J_Bip_R_LowerLeg"),base,seat)
	var shin_left := _shin_clearance("knee_l",base,seat,triangles,meta.size,seat_surface)
	var shin_right := _shin_clearance("knee_r",base,seat,triangles,meta.size,seat_surface)
	print("SEAT SHINS ",id," knees ",knee_left," ",knee_right," gaps ",shin_left," ",shin_right)
	_check(shin_left>=-.006 and shin_right>=-.006,"deformed upper shins clear the real front lip "+id)
	print("SEAT POSE ",id," hip=",snappedf(hip_height-seat_surface,.001)," pitch=",snappedf(axle.normalized().dot(forward),.001),
		" ankle error=",snappedf(fit_xz,.001)," soles=",Vector2(sole_l,sole_r)," shorts clearance=",shortest)
	profiles[id]={"pitch":axle.normalized().dot(forward),"stance":absf((foot_l-foot_r).dot(side)),
		"reach":(((foot_l+foot_r)*.5)-pelvis).dot(forward)}
	if not proof.is_empty():
		await _photo(id+"-left",base,side,forward,1.0)
		await _photo(id+"-right",base,side,forward,-1.0)
	if id!="lounge_chair":
		_lap_check(id+" settled")
	await _frames(56)
	if id!="lounge_chair":
		_lap_check(id+" during sip")
		if id=="chair" and not proof.is_empty():
			_check(bool(player.get("_furniture_bottle").visible),"drinking proof includes the actual right-hand cup")
			await _photo("chair-lap-during-sip",base,side,forward,1.0,true)
	await _frames(125)
	_key(KEY_E,true);await _frames(3);_key(KEY_E,false)
	await _frames(17)
	if id!="lounge_chair":
		_lap_check(id+" rising",false)
	await _frames(84)
	_check(not action.active() and player.is_on_floor()
		and not player.get_collision_exceptions().has(seat),"normal get-up restores physical collision "+id)

func _lap_check(label: String, settled: bool = true) -> void:
	# Underside of the actual skinned hand, not the hand IK target or wrist.
	var dynamic_surface: RefCounted = player.get("_standard_motion").get("_lap_contact")
	var points := PackedVector3Array()
	for i in range(0,skin_samples.hand_l.size(),2):
		points.append(skeleton.to_local(_deformed(skin_samples.hand_l[i])))
	if points.is_empty():
		_check(false,"no rendered left hand vertices: "+label)
		return
	var below: PackedFloat32Array = dynamic_surface.surface_heights(points,points[0].y)
	var least:=INF
	var overlap:=0
	for i in points.size():
		if not is_finite(below[i]): continue
		overlap+=1
		least=minf(least,points[i].y-below[i])
	_check((overlap>=8 and least>-.005 and least<.04) if settled else (overlap==0 or least>-.005),
		"left palm/fingers do not puncture the seated cloth "+label+": "+str([overlap,least]))
	print("LAP PALM ",label," coverage=",overlap," clearance=",least)

func _pick_skinned_vertices() -> void:
	# Same four-influence glTF skinning as the rendered body, sampled only
	# on shoe soles, posterior clothing, and the lounge-side hand.
	var body := skeleton.get_node("Body") as MeshInstance3D
	body_skin=body.skin
	var hand:=skeleton.find_bone("J_Bip_L_Hand")
	var hand_bones:Dictionary={}
	var hem_bones:Dictionary={}
	for i in skeleton.get_bone_count():
		if str(skeleton.get_bone_name(i)).to_lower().contains("skirt"): hem_bones[i]=true

		var walk:=i
		while walk>=0 and walk!=hand: walk=skeleton.get_bone_parent(walk)
		if walk==hand: hand_bones[i]=true
	var hips := skeleton.find_bone("J_Bip_C_Hips")
	var hip_rest := skeleton.get_bone_global_rest(hips).origin
	var l_knee:=skeleton.get_bone_global_rest(skeleton.find_bone("J_Bip_L_LowerLeg")).origin
	
	for surface in body.mesh.get_surface_count():
		var arr := body.mesh.surface_get_arrays(surface)
		var pos:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var indices:PackedInt32Array=arr[Mesh.ARRAY_BONES]
		var weights:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
		for i in pos.size():
			var v:=pos[i]
			var tag:=""
			if v.y<.065:
				tag="shoe_l" if v.x>0.0 else "shoe_r"
			elif v.y>l_knee.y-.14 and v.y<l_knee.y+.038 and absf(v.x)<.22:
				tag="knee_l" if v.x>0.0 else "knee_r"
			elif v.y>hip_rest.y-.22 and v.y<hip_rest.y+.02 and absf(v.x)<.19 and v.z<.07:
				var hem_weight:=0.0
				for j in range(4):
					var n:=indices[i*4+j]
					var bone:=body_skin.get_bind_bone(n)
					if bone<0: bone=skeleton.find_bone(body_skin.get_bind_name(n))
					if hem_bones.has(bone): hem_weight+=weights[i*4+j]
				if hem_weight < .15: tag="shorts"
			if tag.is_empty() and v.x>.36:
				var hand_weight:=0.0
				for j in range(4):
					var n:=indices[i*4+j]
					var bone:=body_skin.get_bind_bone(n)
					if bone<0: bone=skeleton.find_bone(body_skin.get_bind_name(n))
					if hand_bones.has(bone): hand_weight+=weights[i*4+j]
				if hand_weight>.72: tag="hand_l"
			if not tag.is_empty():
				skin_samples[tag].append([v,indices.slice(i*4,i*4+4),weights.slice(i*4,i*4+4)])

func _deformed(sample: Array) -> Vector3:
	var p:=Vector3.ZERO
	var v: Vector3=sample[0]
	for j in range(4):
		var w:float=sample[2][j]
		if w<.0005:continue
		var n:int=sample[1][j]
		var bone:=body_skin.get_bind_bone(n)
		if bone<0: bone=skeleton.find_bone(body_skin.get_bind_name(n))
		p+=skeleton.get_bone_global_pose(bone)*body_skin.get_bind_pose(n)*v*w
	return skeleton.to_global(p)

func _sole_clearance(part: String, floor_y: float) -> float:
	var bottom:=INF
	for sample in skin_samples[part]:
		bottom=minf(bottom,_deformed(sample).y)
	return bottom-floor_y

func _contact_samples(part: String,base: Vector3,seat: Node3D,triangles: PackedVector3Array,
		center: Vector3, radius: Vector2, surface_y: float, height_band: float) -> PackedVector3Array:
	# Clip to the pan/rail projected zone and height range, never the garment's
	# dangling knees or the elevated backrest outside the support strip.
	var min_x:=center.x-radius.x
	var max_x:=center.x+radius.x
	var min_z:=center.z-radius.y
	var max_z:=center.z+radius.y
	var high:=surface_y+height_band
	var low:=surface_y-height_band
	var patch:=PackedVector3Array()
	for i in range(0,triangles.size(),3):
		var a:=triangles[i]
		var b:=triangles[i+1]
		var c:=triangles[i+2]
		if maxf(a.x,maxf(b.x,c.x))<min_x or minf(a.x,minf(b.x,c.x))>max_x:continue
		if maxf(a.z,maxf(b.z,c.z))<min_z or minf(a.z,minf(b.z,c.z))>max_z:continue
		if maxf(a.y,maxf(b.y,c.y))<low or minf(a.y,minf(b.y,c.y))>high:continue
		patch.append(a);patch.append(b);patch.append(c)
	# Every sliced clothing/hand point is tested against the same absolute
	# support height interval, independent of frame rate or the point's Y.
	var samples:=PackedVector3Array()
	for sample in skin_samples[part]:
		var v:=_local(_deformed(sample),base,seat)
		if v.x<min_x or v.x>max_x or v.z<min_z or v.z>max_z or v.y>high+.040:continue
		var top:=_touch_height(Vector3(v.x,high,v.z),Vector3(v.x,low,v.z),patch)
		if is_finite(top):
			samples.append(Vector3(v.x,v.y-top,v.z))
	return samples

func _min_contact(samples: PackedVector3Array) -> float:
	var gap:=INF
	for point in samples:
		gap=minf(gap,point.y)
	return gap

func _shin_clearance(part: String,base: Vector3,seat: Node3D,triangles: PackedVector3Array,
		size: Vector3,pan_y: float) -> float:
	var slice:=PackedVector3Array()
	var min_z:=size.z*.20
	var max_z:=size.z*.52
	var lo_y:=pan_y-.088
	var hi_y:=pan_y+.14
	for i in range(0,triangles.size(),3):
		var a:=triangles[i]; var b:=triangles[i+1]; var c:=triangles[i+2]
		if maxf(a.z,maxf(b.z,c.z))<min_z:continue
		if minf(a.y,minf(b.y,c.y))>hi_y or maxf(a.y,maxf(b.y,c.y))<lo_y:continue
		slice.append(a);slice.append(b);slice.append(c)
	var least:=INF
	for sample in skin_samples[part]:
		var v:=_local(_deformed(sample),base,seat)
		if v.y<lo_y or v.y>hi_y or absf(v.x)>size.x*.52:continue
		var from:=Vector3(v.x,v.y,max_z)
		var to:=Vector3(v.x,v.y,min_z)
		var lip:=-INF
		for i in range(0,slice.size(),3):
			var hit=Geometry3D.segment_intersects_triangle(from,to,slice[i],slice[i+1],slice[i+2])
			if hit!=null:
				lip=maxf(lip,hit.z)
		if is_finite(lip):
			least=minf(least,v.z-lip)
	return least

func _pelvis_patches(samples: PackedVector3Array,center: Vector3) -> Array:
	var zones: Array = [[],[],[],[]]
	for point in samples:
		if absf(point.x-center.x)<.025: continue
		var which:=int(point.x<center.x)+2*int(point.z>=center.z)
		zones[which].append(point.y)
	var metrics: Array = []
	for z in zones:
		z.sort()
		var q10: float = INF if z.is_empty() else z[floori((z.size()-1)*.10)]
		var n_close:=0
		for v in z:
			if v>=-.015 and v<=.024:n_close+=1
		metrics.append([z.size(),n_close,snappedf(q10,.001)])
	return metrics

func _local(world: Vector3, base: Vector3, body: Node3D) -> Vector3:
	return body.global_basis.inverse()*(world-base)

func _collect(n: Node3D, prop: Node3D, triangles: PackedVector3Array) -> void:
	if n is MeshInstance3D and is_instance_valid(n.mesh):
		var transform_to_prop:=prop.global_transform.affine_inverse()*n.global_transform
		for v in n.mesh.get_faces():
			triangles.append(transform_to_prop*v)
	for child in n.get_children():
		if child is Node3D: _collect(child,prop,triangles)

func _touch_height(a: Vector3,b: Vector3,triangles: PackedVector3Array) -> float:
	var best := -INF
	for i in range(0,triangles.size(),3):
		var hit=Geometry3D.segment_intersects_triangle(a,b,triangles[i],triangles[i+1],triangles[i+2])
		if hit!=null:best=maxf(best,hit.y)
	return best

func _crosses(a: Vector3,b: Vector3,triangles: PackedVector3Array) -> bool:
	for i in range(0,triangles.size(),3):
		if Geometry3D.segment_intersects_triangle(a,b,triangles[i],triangles[i+1],triangles[i+2])!=null:
			return true
	return false

func _bone(name: String) -> Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(name)).origin)

func _frames(n: int) -> void:
	for f in range(n): await physics_frame

func _key(code: int, held: bool) -> void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=held
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _photo(label: String, base: Vector3, side: Vector3, heading: Vector3, turn: float, detail: bool = false) -> void:
	paused=true
	var lens := Camera3D.new()
	main.add_child(lens)
	lens.global_position=base+side*(2.36*turn)+heading*.96+Vector3.UP*.84
	lens.look_at(base+heading*.12+Vector3.UP*.60)
	lens.fov=50.0
	if detail:
		lens.global_position=base+side*(1.50*turn)+heading*1.46+Vector3.UP*1.58
		lens.look_at(base+heading*.24+Vector3.UP*.78)
		lens.fov=43.0
	lens.make_current()
	for v in range(5): await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(proof.path_join(label+".png"))==OK,"native frame "+label)
	(main.get_node("CameraRig")).get_camera().make_current()
	lens.queue_free()
	paused=false
