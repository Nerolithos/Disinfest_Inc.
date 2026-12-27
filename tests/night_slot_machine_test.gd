extends SceneTree

const Cabinet = preload("res://src/items/NightSlotMachine.gd")
var coins := 1
var debit_attempts := 0
var prizes: Array = []
var pass_count := 0
var fail_count := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	if condition:
		pass_count += 1
	else:
		fail_count += 1
		push_error(message)

func purchase() -> bool:
	debit_attempts += 1
	if coins <= 0:
		return false
	coins -= 1
	return true

func reward(key: String, landing: Vector3) -> void:
	prizes.append([key,landing])

func run() -> void:
	if "--capture-arcade" in OS.get_cmdline_user_args():
		await capture_render()
		return
	Engine.time_scale=8.0
	var record := {}
	var cabinet := Cabinet.new()
	cabinet.configure(118,purchase,reward,record)
	root.add_child(cabinet)
	check(cabinet.is_in_group("interactables"),"Existing player should automatically discover interactable")
	check(cabinet.get_child(0) is CollisionShape3D,"Cabinet must have actual physics geometry")
	check(cabinet.get_prompt().is_empty(),"Avoid overlay prompt; use cabinet face")
	var actor := Node3D.new()
	root.add_child(actor)
	actor.position=Vector3(0,0,-1)
	check(not cabinet.accepts_interaction_from(actor) and not cabinet.interact(actor),"Behind cabinet cannot steal the interaction")
	actor.position=Vector3(.2,0,1.4)
	check(cabinet.accepts_interaction_from(actor),"Standing at cabinet face permits interaction")
	check(cabinet.interact(),"First pull consumes game coin")
	check(coins==0 and cabinet.remaining_spins==2 and debit_attempts==1,"One coin buys precisely a three-spin credit")
	check(record.get("rng_state") is String,"Safely persists full-width replay state across JSON round trips")
	check(not cabinet.interact() and cabinet.remaining_spins==2 and debit_attempts==1,"E spam must not consume another credit")
	check(cabinet.get_node("CoinFeed").visible,"Paid pull shows the physical token")
	var selected: Array = record["pending_symbols"].duplicate()
	await cabinet.spin_finished
	check(cabinet.last_result==selected and not cabinet.spinning,"Physical reel finale agrees with precommitted outcomes")
	check(not record.has("pending_symbols"),"Settlement clears pending before publishing")
	check(not cabinet.get_node("CoinFeed").visible,"Token disappears into the slot before settlement")
	for i in 3:
		check(is_equal_approx(cabinet.get_node("Reel%d" % (i+1)).rotation.x,-float(selected[i])*Cabinet.SLICE),"Visible reel indexes exactly to settled face")
	var rest := -2.0*Cabinet.SLICE
	check(is_equal_approx(Cabinet.reel_angle(0.0,0.3,rest),0.3) and is_equal_approx(Cabinet.reel_angle(1.0,0.3,rest),rest),"Reel curve has exact endpoints")
	check(Cabinet.reel_angle(.89,0.3,rest)>rest and absf(Cabinet.reel_angle(.89,0.3,rest)-rest)<.1,"Pawl settles without indexing another symbol")
	check(cabinet.interact(),"Second pull covered by credit")
	check(not cabinet.get_node("CoinFeed").visible,"Included pulls do not show an imaginary second coin")
	check(cabinet.interact()==false and cabinet.remaining_spins==1,"Busy guard on second spin")
	await cabinet.spin_finished
	check(cabinet.interact(),"Third pull still covered by the one coin")
	await cabinet.spin_finished
	check(cabinet.remaining_spins==0 and debit_attempts==1 and not cabinet.interact(),"Fourth pull must require a new coin")
	check(debit_attempts==2,"Insufficient funds is checked by game-owned coin adapter")
	cabinet.queue_free()
	await process_frame
	var interrupted := {"remaining_spins":1,"rng_state":str(42713811),"pending_symbols":[2,2,2]}
	var restored := Cabinet.new()
	restored.configure(6,purchase,reward,interrupted)
	root.add_child(restored)
	var before := prizes.size()
	check(restored.spinning and restored.remaining_spins==1,"Saved pending spin resumes without purchasing")
	await restored.spin_finished
	check(prizes.size()==before+1 and prizes.back()[0]=="laser","Interrupted matching laser reels pay exactly once")
	check(restored.get_node("PrizeGate").rotation.x < -.65,"Prize gate opens before award signal")
	await create_timer(1.14).timeout
	check(is_zero_approx(restored.get_node("PrizeGate").rotation.x),"Prize gate returns to rest after dispensing")
	check(prizes.back()[1].is_equal_approx(Vector3(0,.43,.60)),"Prize drops in front of cabinet near chute")
	check(not interrupted.has("pending_symbols"),"Saving restored outcome cannot replay already settled award")
	check(Cabinet.reward_for([0,0,0])=="swarm" and Cabinet.reward_for([1,1,1])=="ammo" and Cabinet.reward_for([1,1,2])=="","Matching and mixed reels resolve precisely")
	var a := Cabinet.new()
	var b := Cabinet.new()
	a.configure(55103,purchase,reward)
	b.configure(55103,purchase,reward)
	var winners := {"swarm":0,"ammo":0,"laser":0}
	for i in 96:
		var rolled = a._roll_symbols()
		var outcome: String = Cabinet.reward_for(rolled)
		if winners.has(outcome):
			winners[outcome]+=1
		check(rolled==b._roll_symbols(),"Same seed must produce same reel outcomes")
	check(winners.values().all(func(value): return value > 0),"Seed sampler exercises every reward")
	a.free()
	b.free()
	print("Night slot machine: %d passed, %d failed" % [pass_count,fail_count])
	quit(1 if fail_count>0 else 0)

func capture_render() -> void:
	# The unrelated autoload soundtrack should not start on an isolated art pass.
	var bgm := root.get_node_or_null("AudioManager/OfficeScore/UnifiedBGM") as AudioStreamPlayer
	if bgm != null:
		bgm.stop()
		bgm.stream = null
	root.size=Vector2i(1040,840)
	var stage := Node3D.new()
	root.add_child(stage)
	var e := Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("#252e2a")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("#c3c1a6")
	e.ambient_light_energy=.46
	var world := WorldEnvironment.new()
	world.environment=e
	stage.add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees=Vector3(-54,-28,0)
	key.light_color=Color("#fff0cb")
	key.light_energy=1.38
	key.shadow_enabled=true
	stage.add_child(key)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(14,14)
	floor_mesh.mesh=plane
	var ground := StandardMaterial3D.new()
	ground.albedo_color=Color("#454b40")
	ground.roughness=.95
	floor_mesh.material_override=ground
	stage.add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.fov=40
	stage.add_child(camera)
	camera.position=Vector3(1.60,1.65,2.69)
	camera.look_at(Vector3(0,.91,.02))
	camera.current=true
	var cabinet := Cabinet.new()
	var animate := "--animate-arcade" in OS.get_cmdline_user_args()
	var seed_value := 5
	if animate:
		# Deterministically select a real first-pull reward for the showcase.
		for candidate in range(100):
			cabinet.configure(candidate,purchase,reward)
			if Cabinet.reward_for(cabinet._roll_symbols()) == "ammo":
				seed_value = candidate
				break
	cabinet.configure(seed_value,purchase,reward)
	stage.add_child(cabinet)
	if animate:
		await create_timer(.40).timeout
		cabinet.interact()
		await cabinet.spin_finished
		await create_timer(1.0).timeout
		quit(0)
		return
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var err=frame.save_png("/tmp/disinfest-night-cabinet.png")
	print("Night slot cabinet viewport render: ",err)
	stage.queue_free()
	await process_frame
	await RenderingServer.frame_post_draw
	quit(err)
