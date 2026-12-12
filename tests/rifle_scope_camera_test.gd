extends SceneTree

const Rig = preload("res://src/player/CameraRig.gd")
var checks := 0
var failures := 0


class TestAvatar extends Node3D:
	var hide_head := false
	func set_first_person_visibility(first_person: bool) -> void:
		hide_head = first_person


func _initialize() -> void:
	run.call_deferred()


func expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", why)


func run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var avatar := TestAvatar.new()
	stage.add_child(avatar)
	var rig := Rig.new()
	stage.add_child(rig)
	rig.setup(avatar)
	var cam: Camera3D = rig.get_camera()
	var overlay := rig.get_node("ScopePresentation/ScopeOverlay") as Control
	for mode in [Rig.Mode.THIRD_PERSON, Rig.Mode.ISOMETRIC, Rig.Mode.FIRST_PERSON]:
		rig.set_mode(mode, true)
		rig.yaw = 0.7
		rig.iso_yaw = 1.0
		rig.pitch = -.14
		rig.set_mode(mode, true)
		var unscoped := cam.global_transform
		var fov := cam.fov
		var gs := root.get_node("GameState")
		rig.set_rifle_scope(true)
		expect(rig.is_rifle_scoped() and overlay.visible, "native mask shown in mode %s" % mode)
		expect(rig.current_mode == mode and gs.active_camera_mode == mode, "no persistent view switch")
		expect(rig.get_effective_mode() == Rig.Mode.FIRST_PERSON and avatar.hide_head, "scope uses first-person eye and skin visibility")
		expect(cam.fov < fov and cam.global_position.distance_to(Vector3.UP * 1.4) < .06, "zoom snaps to player eyes")
		var before := rig.get_aim_forward()
		rig.handle_mouse_motion(Vector2(48, 0))
		var moved := before.angle_to(rig.get_aim_forward())
		expect(absf(moved - 48.0 * rig.mouse_sensitivity * Rig.SCOPE_LOOK) < .003, "mouse applies reduced scoped sensitivity")
		var view_center := root.get_visible_rect().get_center()
		expect(cam.project_ray_normal(view_center).distance_to(rig.get_aim_forward()) < .0001, "ray follows current center at the new angle")
		rig.cycle_mode()
		expect(rig.is_rifle_scoped() and rig.current_mode == mode, "temporary scope cannot cycle the saved mode")
		var aligned := rig.get_aim_forward()
		rig.push_weapon_recoil(true)
		rig.update_camera(1.0 / 60.0, 0, false)
		expect(aligned.angle_to(rig.get_aim_forward()) > .03, "brief cosmetic view impulse")
		for i in 45:
			rig.update_camera(1.0 / 60.0, 0, false)
		expect(aligned.distance_to(rig.get_aim_forward()) < .0001, "cosmetic impulse settles without accumulating aim")
		expect(absf(rig.yaw - .7) < .0001 and absf(rig.iso_yaw - 1.0) < .0001 and absf(rig.pitch + .14) < .0001, "scope tracks its own look")
		rig.set_rifle_scope(false)
		expect(not rig.is_rifle_scoped() and not overlay.visible, "release hides scope directly")
		expect(cam.global_transform.is_equal_approx(unscoped) and absf(cam.fov - fov) < .0001 and rig.current_mode == mode, "release restores camera, orientation, lens and layout exactly")
		expect(avatar.hide_head == (mode == Rig.Mode.FIRST_PERSON), "original skin visibility restored")
	rig.set_rifle_scope(true)
	rig.set_mode(Rig.Mode.ISOMETRIC, true)
	expect(not rig.is_rifle_scoped() and rig.current_mode == Rig.Mode.ISOMETRIC and not overlay.visible, "floor/mode reset clears scope")
	if "--render-scope" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		var world := WorldEnvironment.new()
		world.environment = Environment.new()
		world.environment.background_mode = Environment.BG_COLOR
		world.environment.background_color = Color(.45, .49, .48)
		stage.add_child(world)
		rig.set_rifle_scope(true)
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		expect(frame.get_width() > 0 and frame.get_height() > 0, "scope renders on native viewport")
		var mid := frame.get_size()/2
		var clear := frame.get_pixel(mid.x + 14, mid.y + 14).get_luminance()
		var casing := frame.get_pixel(10, 10).get_luminance()
		expect(clear > casing + .20, "visible lens center remains clear, outer casing actually dims world")
		var r := mini(frame.get_width(), frame.get_height()) * .35
		var x_light := frame.get_pixel(mid.x + int(r), mid.y).get_luminance()
		var y_light := frame.get_pixel(mid.x, mid.y + int(r)).get_luminance()
		expect(absf(x_light - y_light) < .045, "wide viewport preserves circular vignette")
		print("SCOPE_RENDERED ", frame.get_size())
	stage.queue_free()
	await process_frame
	print("RIFLE_SCOPE_CAMERA ", checks, " checks / ", failures, " failures")
	quit(1 if failures else 0)
