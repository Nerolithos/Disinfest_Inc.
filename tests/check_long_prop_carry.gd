extends "res://tests/check_prop_carriage.gd"
## Real scene, same prop instance from back to hand and back. This suite
## reuses the original VRoid skinned torso triangle regression helper.
var _proof_dir := ""
var _sampled := 0
var _clipped := 0
var _worst_grip := 0.0
var _worst_transfer_wrist := 0.0
var _worst_back_gap := 0.0
var _docked := 0
const CarryCycle := preload("res://src/player/LongPropCarry.gd")

func _run() -> void:
	_check_contact_order()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots=") and DisplayServer.get_name() != "headless":
			_proof_dir = argument.trim_prefix("--shots=")
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main.call("_on_start_new_game", 771199, 5)
	var p := main.get_node("Player") as CharacterBody3D
	for i in 12: await physics_frame
	p.set_physics_process(false)
	var motion := p.get_node("AvatarMotion")
	motion.set_process(false)
	var sk := p.get("_skeleton") as Skeleton3D
	var body := p.find_child("Body", true, false) as MeshInstance3D
	var cam := main.get_node("CameraRig") as CameraRig
	var state := root.get_node("GameState")
	var shots := Camera3D.new()
	main.add_child(shots)
	shots.fov = 43
	if not _proof_dir.is_empty():
		var hud := main.get_node_or_null("GameUI") as CanvasLayer
		if hud != null: hud.visible = false
	var old_id := -1
	for id in ["scoped_rifle", "shotgun"]:
		state.add_item(id, id, 1, "ranged")
		p.call("select_hotbar_slot",0)
		p.call("update_equipped_visuals")
		var prop := p.call("get_long_prop_visual") as Node3D
		_check(prop != null and prop.visible and prop.get_instance_id() != old_id, id + " inventory spawns the selected visible model")
		if prop == null:
			continue
		old_id = prop.get_instance_id()
		_pose_bones.clear()
		_skin_inverse.clear()
		_torso_vertices.clear()
		_faces.clear()
		_rear_boxes.clear()
		_bind(body, sk, prop)
		_rear_boxes.clear()
		for node in prop.find_children("*","MeshInstance3D",true,false):
			var mesh := node as MeshInstance3D
			_rear_boxes.append((prop.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()).grow(0.001))
		_check(_rear_boxes.size() > 3, "real mesh sections")
		for mode in [CameraRig.Mode.THIRD_PERSON,CameraRig.Mode.ISOMETRIC,CameraRig.Mode.FIRST_PERSON]:
			cam.set_mode(mode,true)
			for animation in ["Idle","Run"]:
				motion.call("set_animation",animation,1.0)
				motion.call("set_world_aim",cam.get_aim_forward(),cam.get_camera().global_position)
				var old_prop := prop
				var chest_id := sk.find_bone("J_Bip_C_UpperChest")
				for i in 6:
					motion.call("_apply",1.0/60.0,false)
				var chest := sk.get_bone_global_pose(chest_id)
				var worn_local := chest.affine_inverse() * (sk.global_transform.affine_inverse() * prop.global_transform)
				_check(worn_local.origin.z < -0.10 and not bool(p.call("long_prop_visual_ready")),"worn, no premature ready")
				_docked_geometry(sk, prop, worn_local)
				if mode == CameraRig.Mode.THIRD_PERSON:
					for extra in ["Walk", "Crouch_Idle", "Dash_Slide"]:
						motion.call("set_animation",extra,1.0)
						for frame in [6,12,18]:
							for n in 6:
								if extra == "Dash_Slide":motion.call("set_dash_phase",float(frame-5+n)/24.0)
								motion.call("_apply",1.0/60.0,false)
							chest=sk.get_bone_global_pose(chest_id)
							worn_local=chest.affine_inverse()*(sk.global_transform.affine_inverse()*prop.global_transform)
							_docked_geometry(sk,prop,worn_local)
							_sample(sk,prop,id+" docked "+extra)
					motion.call("set_animation",animation,1.0)
					for n in 14:motion.call("_apply",1.0/60.0,false)
				if mode == CameraRig.Mode.THIRD_PERSON and animation == "Idle":
					await _shot(id + "-back", shots, sk, Vector3(0.55,0.17,1.74))
				p.call("select_hotbar_slot", 5)
				var hand_i := sk.find_bone("J_Bip_R_Hand")
				var support_i := sk.find_bone("J_Bip_L_Hand")
				for i in 54:
					motion.call("_apply",1.0/60.0,false)
					var cycle = motion.get("_long_cycle")
					if i % 3 == 0:
						_sample(sk,prop,"%s %d %s %.2f"%[id,mode,animation,cycle.phase])
					if cycle.phase > .245:
						var displayed := sk.global_transform.affine_inverse() * prop.global_transform
						var wrist := sk.get_bone_global_pose(hand_i)
						var palm := wrist * Grip.LONG_RIGHT_PALM_CENTER
						_worst_grip = maxf(_worst_grip, (displayed * Grip.LONG_HANDLE_CONTACT).distance_to(palm))
						if cycle.phase > 0.30 and cycle.phase < 0.91:
							var elbow := sk.get_bone_global_pose(sk.find_bone("J_Bip_R_LowerArm")).origin
							var forearm := (wrist.origin - elbow).normalized()
							_worst_transfer_wrist = maxf(_worst_transfer_wrist, rad_to_deg(forearm.angle_to(-wrist.basis.x.normalized())))
					if mode == CameraRig.Mode.THIRD_PERSON and animation == "Idle" and i in [11,22,30,35,51]:
						await _shot("%s-draw-%02d" % [id,i],shots,sk,Vector3(1.46,0.16,-0.81))
				_check(p.call("long_prop_visual_ready") and p.call("get_long_prop_visual") == old_prop and prop.visible,"same node reaches hand")
				var support_goal: Vector3 = prop.to_global(motion.get("_long_support"))
				var support_palm := sk.to_global(sk.get_bone_global_pose(support_i) * Grip.LEFT_PALM_CENTER)
				_check(support_goal.distance_to(support_palm) < .012,"support reaches actual prop")
				if mode == CameraRig.Mode.FIRST_PERSON and animation == "Idle" and not _proof_dir.is_empty():
					cam.get_camera().make_current()
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(_proof_dir.path_join(id + "-first-person.png"))
				p.call("select_hotbar_slot", 0)
				for i in 48:
					motion.call("_apply",1.0/60.0,false)
					p.call("update_equipped_visuals")
					if mode == CameraRig.Mode.THIRD_PERSON and animation == "Idle" and i in [9,21,32]:
						await _shot("%s-stow-%02d" % [id,i],shots,sk,Vector3(1.46,0.16,-0.81))
					if i % 5 == 0:
						_sample(sk,prop,"%s %d put away %s"%[id,mode,animation])
				_check(p.call("get_long_prop_visual") == old_prop and prop.visible and not bool(p.call("long_prop_visual_ready")),"same node worn again, releases hands")
	# A second press reverses the same transition, even in a live hotbar.
	p.call("select_hotbar_slot",5)
	for i in 23: motion.call("_apply",1.0/60.0,false)
	p.call("select_hotbar_slot",0)
	var reversing := p.call("get_long_prop_visual") as Node3D
	var before_reverse := reversing.transform
	for i in 8: motion.call("_apply",1.0/60.0,false)
	var moved := reversing.global_transform
	p.call("select_hotbar_slot",5)
	_check(reversing.global_transform.is_equal_approx(moved) and reversing.transform.is_equal_approx(before_reverse),
		"rapid reselection reverses in place without spawning a display clone")
	var cycle = motion.get("_long_cycle")
	var saved_ammo := int(state.shotgun_in_mag)
	var saved_item := String(p.call("get_equipped_item_id"))
	p.call("_sync_long_prop_visual", saved_item, "", true)
	_check(cycle.phase == 0.0 and not bool(p.call("long_prop_visual_ready")) and reversing.visible,
		"submersion visual branch stows the item immediately")
	_check(saved_item == p.call("get_equipped_item_id") and saved_ammo == state.shotgun_in_mag,
		"visual stow does not modify selected slot or ammunition")
	_check(_clipped == 0, "the worn and moving prop do not cross the skinned torso")
	_check(_worst_grip <= 0.016,"right palm tracks the animated contact point once grabbed")
	_check(_worst_transfer_wrist < 85.0,"right palm does not fold behind the forearm during hand transfer")
	print("Transfer wrist peak angle: %.1f deg (both models, three view modes, idle and run)" % _worst_transfer_wrist)
	_check(_docked>35 and _worst_back_gap<0.032,"both broad sides ride within 32 mm of real clothing")
	print("LONG PROP CARRY %d moving/idle poses, %d intersected, %d flat-backed fits, worst cloth clearance %.2f mm, right contact max %.2f mm, %d failures" %
		[_sampled,_clipped,_docked,_worst_back_gap*1000.0,_worst_grip*1000.0,_failures])
	var manager := root.get_node("AudioManager")
	for voice in manager.get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	main.queue_free()
	await process_frame
	for i in 10:
		OS.delay_msec(10)
		await process_frame
	quit(int(_failures > 0))

func _check_contact_order() -> void:
	var cycle := CarryCycle.new()
	cycle.select("scoped_rifle", true, false)
	var chest := Transform3D.IDENTITY
	var front := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * CarryCycle.HELD_SCALE), Vector3(-0.23, 0.06, 0.3))
	var dock := cycle.transform_in(chest, front)
	cycle.phase = 0.10
	_check(cycle.right_weight() > 0.0 and cycle.right_grip() == 0.0 and cycle.left_weight() == 0.0,
		"reach precedes either finger closure; the right leads")
	cycle.phase = 0.222
	_check(cycle.right_weight() == 1.0 and cycle.right_grip() > 0.99 and cycle.transform_in(chest, front).is_equal_approx(dock),
		"dominant hand takes the docked prop before it moves")
	cycle.phase = 0.55
	_check(cycle.right_grip() == 1.0 and cycle.left_weight() == 0.0 and not cycle.transform_in(chest, front).is_equal_approx(dock),
		"one-handed clearance through the outside of the shoulder")
	cycle.phase = 0.75
	_check(cycle.left_weight() > 0.0 and cycle.left_grip() == 0.0 and cycle.left_hover() > 0.0,
		"support hand approaches from below with open fingers")
	cycle.phase = 0.93
	_check(cycle.left_weight() == 1.0 and cycle.left_grip() > 0.0 and cycle.left_grip() < 1.0 and not cycle.ready(),
		"support is seated and closes before firing readiness")
	cycle.phase = 1.0
	_check(cycle.right_grip() == 1.0 and cycle.left_grip() == 1.0 and cycle.ready(),
		"steady ready pose has both grips")
	cycle.select("scoped_rifle", false, false)
	cycle.tick(0.21)
	_check(cycle.right_grip() == 1.0 and cycle.left_grip() == 0.0 and cycle.left_weight() > 0.0,
		"on stow, support opens first without snapping back")
	cycle.tick(0.305)
	_check(cycle.right_weight() == 1.0 and cycle.right_grip() > 0.98 and cycle.transform_in(chest, front).is_equal_approx(dock),
		"dominant hand returns the prop to the dock before fingers release")
	cycle.tick(0.2)
	_check(cycle.right_weight() == 0.0 and cycle.right_grip() == 0.0 and not cycle.busy(), "stowed, both hands relaxed")

func _docked_geometry(sk: Skeleton3D, prop: Node3D, worn_local: Transform3D) -> void:
	var slant := Vector3(0.54, -0.842, 0.0).normalized()
	_check(worn_local.basis.z.normalized().dot(slant)>.999, "worn prop keeps the original diagonal axis")
	_check(worn_local.basis.x.normalized().dot(Vector3.FORWARD)>.999, "broad side is flush after the 90-degree local roll")
	var inv := prop.global_transform.affine_inverse() * sk.global_transform
	var surface := _transform_skin(sk,inv)
	var closest := INF
	for index in _torso_vertices:
		var pt := surface[index]
		for bounds in _rear_boxes:
			if pt.y<bounds.position.y-.008 or pt.y>bounds.end.y+.008 or pt.z<bounds.position.z-.008 or pt.z>bounds.end.z+.008:
				continue
			var separation := (bounds.position.x-pt.x)*0.8
			if separation>=0.0:closest=minf(closest,separation)
	_docked+=1
	_worst_back_gap=maxf(_worst_back_gap,closest)

func _sample(sk: Skeleton3D, prop: Node3D, label: String) -> void:
	_first_hit = ""
	var overlapping := _overlap(sk,prop.global_transform.affine_inverse() * sk.global_transform)
	if overlapping > 0 and _clipped < 22:
		printerr("carry overlap %s %s %d"%[label,_first_hit,overlapping])
	_clipped += int(overlapping > 0)
	_sampled += 1

func _shot(label: String, camera: Camera3D, sk: Skeleton3D, offset: Vector3) -> void:
	if _proof_dir.is_empty(): return
	camera.make_current()
	var target := sk.to_global(Vector3(0.0,1.04,0.03))
	camera.global_position = target + offset
	camera.look_at(target)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_proof_dir.path_join(label + ".png"))
