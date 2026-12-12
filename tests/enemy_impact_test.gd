extends SceneTree
## Starts real F5 entry. Free-standing collision floor supplies fixed combat
## positions; left clicks enter MainGame’s real input callback (not OS focus),
## then the player animation timing, physics and damage path decide hits.
const Voice = preload("res://src/enemies/EnemyVocalization.gd")
var checks:=0
var failed:=0
var sounds:Array[Array]=[]

func _initialize() -> void: run_test.call_deferred()
func expect(pass_check:bool, why:String)->void:
	checks+=1
	if not pass_check:
		failed+=1;printerr("FAIL ",why)
func ticks(count:int)->void:
	for i in count:await physics_frame
func block(parent:Node3D,where:Vector3,size:Vector3)->StaticBody3D:
	var n:=StaticBody3D.new();n.position=where;n.collision_layer=1
	var c:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=size;c.shape=box;n.add_child(c);parent.add_child(n)
	return n
func make_enemy(parent:Node3D,kind:String,where:Vector3,target:Node3D):
	var e=load("res://src/enemies/EnemyBase.gd").new()
	e.setup(kind,where,[where],target)
	parent.add_child(e)
	e.move_speed=0.0
	e._attack_cooldown=100.0
	e._voice.cue_started.connect(func(event,group,variant,gain):
		if event==Voice.HURT:sounds.append([group,variant,gain]))
	return e
func click(main:Node)->void:
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=root.get_visible_rect().get_center()
		event.global_position=event.position
		event.pressed=pressed
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
		# Bypass desktop focus/warp contention across automated tests only.
		main._unhandled_input(event)
func run_test()->void:
	for family in Voice.IMPACTS:
		var a:Array=Voice.IMPACTS[family]
		expect(a.size()==2 and a[0]!=a[1] and a[0].data!=a[1].data, "material-specific variants: "+str(family))
		for clip:AudioStreamWAV in a:
			expect(not clip.stereo and clip.get_length()>.15 and clip.loop_mode==AudioStreamWAV.LOOP_DISABLED,
				"dry band-limited mono one-shot")
	var game:Node=(load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(game);current_scene=game
	game._on_start_new_game(730130,0)
	var actor:CharacterBody3D=game._player
	var rig=game._camera_rig
	var p:=Vector3(164,.08,141)
	var stage:=Node3D.new();game.add_child(stage)
	block(stage,p-Vector3.UP*.58,Vector3(54,1,54))
	actor.global_position=p
	actor.velocity=Vector3.ZERO
	actor._visual_root.rotation=Vector3.ZERO
	rig.yaw=0;rig.pitch=0
	rig.set_mode(CameraRig.Mode.THIRD_PERSON,true)
	actor.select_hotbar_slot(0)
	var foe=make_enemy(stage,"auditor",p+Vector3.FORWARD*1.84,actor)
	expect(is_instance_valid(foe._visual),"native specimen loaded, not just audio mocks")
	var wall:=block(stage,p+Vector3(0,1.4,-.89),Vector3(5,3.0,.16))
	var capture:AudioEffectCapture
	var audio_bus:=-1
	if DisplayServer.get_name()!="headless":
		AudioServer.add_bus();audio_bus=AudioServer.bus_count-1
		AudioServer.set_bus_name(audio_bus,"ImpactFixture")
		capture=AudioEffectCapture.new();capture.buffer_length=1.1
		AudioServer.add_bus_effect(audio_bus,capture)
		foe._voice.bus=&"ImpactFixture"
	await ticks(6)
	var old_hp:float=foe.hp
	rig.yaw=0.0;rig._snap_view(true)
	click(game)
	expect(actor.attack_cooldown>0.0,"main input callback started the covered attack")
	await ticks(75)
	expect(foe.hp==old_hp and sounds.is_empty(),"real left click blocked by physical wall: no damage or impact")
	wall.queue_free();await ticks(6)
	if capture:capture.clear_buffer()
	rig.yaw=0.0;rig._snap_view(true)
	click(game)
	expect(actor.attack_cooldown>0.0,"main input callback started the unoccluded attack")
	await ticks(20)
	expect(foe.hp<old_hp and sounds.size()==1 and sounds[0][0]==&"audit","actual crowbar left click injures and plays recorded impact")
	if capture:
		await ticks(12)
		var data:=capture.get_buffer(capture.get_frames_available())
		var peak:=0.0
		for frame in data:peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
		expect(data.size()>0 and peak>.004,"actual native mixer carries just the creature impact, not the swing or score")
		print("ENEMY_IMPACT_PCM frames=",data.size()," peak=",snappedf(peak,.0001))
	foe._voice.tick_impact(1)
	sounds.clear()
	foe.take_damage(0.0)
	foe.take_damage(-1.0)
	expect(sounds.is_empty(),"zero and negative damage make no impact")
	foe._voice.event(Voice.WARN,actor)
	var warning:AudioStream=foe._voice.stream
	foe.take_damage(4.0,Vector3.ZERO,true)
	foe.take_damage(5.0,Vector3.ZERO,true)
	expect(sounds.size()==1 and foe._voice._priority==2 and foe._voice.stream==warning,
		"rapid damage is rate limited without interrupting an existing attack warning")
	var prior:int=foe._voice._impact_variant
	foe._voice.tick_impact(1)
	foe.take_damage(1.0,Vector3.ZERO,true)
	expect(sounds.size()==2 and foe._voice._impact_variant!=prior,"subsequent independent hit chooses another real take")
	foe._voice.tick_impact(1)
	foe.take_damage(999,Vector3.ZERO,true)
	expect(sounds.size()==3 and foe.state==foe.AIState.DEAD and foe._voice._impact_left>0,
		"lethal hit preserves its spatial tail")
	foe.take_damage(11.0)
	expect(sounds.size()==3,"corpse rejects damage/impact")
	foe.queue_free();await ticks(6)
	if audio_bus>=0:AudioServer.remove_bus(audio_bus)
	sounds.clear()
	var boss=make_enemy(stage,"boss_chief_auditor",p+Vector3(3.6,0,0),actor)
	boss.take_damage(900.0,Vector3.ZERO,true)
	expect(boss.boss_shield_active and sounds.size()==1,"the hit that first reaches the shield threshold still did damage")
	boss._voice.tick_impact(1)
	boss.take_damage(9999.0,Vector3.ZERO,true)
	boss._voice.tick_impact(1)
	var shield_hp:float=boss.hp
	boss.take_damage(9999.0,Vector3.ZERO,true)
	expect(sounds.size()==2 and boss.hp==shield_hp,"immune HP floor makes no fake impact")
	boss.queue_free();await ticks(8)
	sounds.clear()
	for i in 5:
		var r:float=3.2+i*.6
		var creature=make_enemy(stage,"echo_guest",p+Vector3(r,0,-2.3),actor)
		creature.take_damage(7.0,Vector3.ZERO,true)
	expect(sounds.size()==3 and sounds[0][2]>sounds[1][2] and sounds[1][2]>sounds[2][2],"pack/AOE volume budget caps concurrent voices")
	game.queue_free();await process_frame
	var mixer:=root.get_node("AudioManager")
	for node in mixer.find_children("*","AudioStreamPlayer",true,false)+mixer.find_children("*","AudioStreamPlayer3D",true,false):
		node.stop();node.stream=null
	await process_frame
	if DisplayServer.get_name()=="headless":OS.delay_msec(50)
	mixer.queue_free();await process_frame
	if DisplayServer.get_name()!="headless":await create_timer(.23,true).timeout
	print("ENEMY_IMPACT ",checks-failed,"/",checks," ",DisplayServer.get_name())
	quit(0 if failed==0 else 1)
