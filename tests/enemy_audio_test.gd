extends SceneTree
## Uses Main.tscn, real player/controller/camera and EnemyBase. A free-standing
## platform isolates the relevant rays from generated furniture and avoids
## entering any stairs or writing a save. Supports headless and native render.
const Voice = preload("res://src/enemies/EnemyVocalization.gd")
const Bank = preload("res://src/enemies/EnemyVoiceBank.gd")
var errors := 0
var count := 0
var events: Array[Array] = []

func _initialize() -> void: call_deferred("_run")
func _expect(ok:bool, what:String) -> void:
	count+=1
	if not ok:
		errors+=1
		printerr("FAIL ",what)
func _steps(n:int) -> void:
	for i in n:await physics_frame
func _block(parent:Node3D,where:Vector3,size:Vector3)->StaticBody3D:
	var block:=StaticBody3D.new()
	block.position=where
	block.collision_layer=1
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new();box.size=size
	col.shape=box
	block.add_child(col);parent.add_child(block)
	return block
func _create(stage:Node3D,kind:String,pos:Vector3,actor:Node3D)->Node3D:
	var script:Script=load("res://src/enemies/EnemyBase.gd")
	var enemy=script.new()
	enemy.setup(kind,pos,[pos],actor)
	stage.add_child(enemy)
	enemy.move_speed=0.0
	enemy._voice.cue_started.connect(func(event,group,index,gain):events.append([event,group,index,gain]))
	return enemy
func _look(game:Node,view:int,yaw:float) -> void:
	var rig=game._camera_rig
	rig.yaw=yaw;rig.pitch=0.0
	game._player._visual_root.rotation.y=yaw
	rig.set_mode(view,true)
	rig._snap_view(true)
func _mentions(group:StringName,event:StringName)->int:
	return events.filter(func(e):return e[0]==event and e[1]==group).size()
func _run() -> void:
	for key in Bank.SOUNDS:
		var v:Dictionary=Bank.SOUNDS[key]
		_expect(v[Voice.PRESENCE].size()==3 and v[Voice.WARN].size()==2,"three idle and two attack variants "+str(key))
		for sample:AudioStreamWAV in v[Voice.PRESENCE]+v[Voice.WARN]:
			_expect(not sample.stereo and sample.get_length()>.25 and sample.loop_mode==AudioStreamWAV.LOOP_DISABLED,"real one-shot spatial mono "+str(key))
	var main := (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene=main
	main._on_start_new_game(76493,0)
	var player:Node3D=main._player
	var platform:=Node3D.new();main.add_child(platform)
	var origin:=Vector3(160,.08,150)
	_block(platform,origin+Vector3.DOWN*.58,Vector3(34,1,34))
	player.global_position=origin
	player.velocity=Vector3.ZERO
	_look(main,CameraRig.Mode.THIRD_PERSON,0)
	var observer=_create(platform,"observer",origin+Vector3.BACK*7,player)
	_expect(is_instance_valid(observer._visual),"observer sculpture loaded with audio script")
	var capture:AudioEffectCapture
	var audio_test_bus:=-1
	if DisplayServer.get_name()!="headless":
		AudioServer.add_bus()
		audio_test_bus=AudioServer.bus_count-1
		AudioServer.set_bus_name(audio_test_bus,"CreatureFixture")
		AudioServer.set_bus_send(audio_test_bus,"Master")
		capture=AudioEffectCapture.new()
		capture.buffer_length=1.0
		AudioServer.add_bus_effect(audio_test_bus,capture)
		observer._voice.bus=&"CreatureFixture"
	await _steps(44)
	_expect(_mentions(&"observer",Voice.PRESENCE)==1,"real third-person aim pointing away triggers a laugh")
	_expect(observer._voice.global_position.distance_to(observer.global_position + Vector3.UP*1.50)<.02,
		"sound originates on the entity, not a global bus location")
	if DisplayServer.get_name()!="headless":
		_expect(observer._voice.playing and observer._voice.stream!=null,"Godot native mixer currently plays the contextual voice")
		var frames:=capture.get_buffer(capture.get_frames_available())
		var peak:float=0.0
		for frame in frames:peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
		_expect(frames.size()>0 and peak>.002,"native audio bus actually carries synthesized PCM, not a silent event")
		print("ENEMY_AUDIO_NATIVE frames=",frames.size()," peak=",snappedf(peak,.0001))
	_look(main,CameraRig.Mode.THIRD_PERSON,PI)
	await _steps(12)
	_expect(observer._voice._priority==-1 and observer.state==observer.AIState.FROZEN,"look back freezes observer and fades its laugh")
	events.clear()
	observer._voice._pause_left=0.0
	_look(main,CameraRig.Mode.THIRD_PERSON,PI/2)
	await _steps(43)
	_expect(_mentions(&"observer",Voice.PRESENCE)==0,"leaving the gaze cone sideways is not turning one's back")
	var wall:=_block(platform,origin+Vector3(0,1.5,3.4),Vector3(5,3.25,.22))
	_look(main,CameraRig.Mode.FIRST_PERSON,0)
	await _steps(46)
	_expect(_mentions(&"observer",Voice.PRESENCE)==0,"existing physical wall blocks a behind-the-back laugh")
	wall.queue_free();await _steps(4)
	_look(main,CameraRig.Mode.FIRST_PERSON,0)
	await _steps(46)
	_expect(_mentions(&"observer",Voice.PRESENCE)==1,"same first-person orientation laughs once restored line of sight")
	observer._voice.silence()
	observer._voice._pause_left=0.0
	main._camera_rig.iso_yaw=2.8
	_look(main,CameraRig.Mode.ISOMETRIC,PI)
	events.clear();await _steps(40)
	_expect(_mentions(&"observer",Voice.PRESENCE)==0,"overhead listens to avatar heading not orbital camera")
	_look(main,CameraRig.Mode.ISOMETRIC,0)
	await _steps(40)
	_expect(_mentions(&"observer",Voice.PRESENCE)==1,"overhead plays only when the avatar turns its back")
	observer.queue_free();await _steps(4)
	if audio_test_bus>=0:AudioServer.remove_bus(audio_test_bus)
	events.clear()
	var spider=_create(platform,"ceiling_stalker",origin+Vector3(4,0,-7),player)
	_expect(is_instance_valid(spider._visual),"spider sculpture loaded with audio script")
	spider._voice._pause_left=0.0
	await _steps(8)
	_expect(_mentions(&"spider",Voice.PRESENCE)==1,"mouth clicks originate on the spider")
	_expect(spider._voice.position.y>.62,"source tracks the monster's raised mouth")
	spider._start_warning(1,.55,4)
	_expect(_mentions(&"spider",Voice.WARN)==1 and spider._voice._priority==2,"combat cue takes precedence over ambient taps")
	_expect(spider._voice.stream==Bank.SOUNDS[&"spider"][&"warn"][events[-1][2]],"warning uses short assets distinct from ambience")
	spider._voice.silence()
	spider._voice._pause_left=0.0
	spider._voice.event(Voice.ALERT,player)
	_expect(events[-1][2]!=events[0][2],"variants do not immediately repeat within one family")
	spider.queue_free();await _steps(5)
	platform.queue_free()
	main.queue_free();await process_frame
	# Stop the inherited mixer as well; this test doesn't own score effects.
	var mixer:=root.get_node("AudioManager")
	for node in mixer.find_children("*","AudioStreamPlayer",true,false)+mixer.find_children("*","AudioStreamPlayer3D",true,false):
		node.stop()
		node.stream=null
	await process_frame
	if DisplayServer.get_name()=="headless":OS.delay_msec(40)
	mixer.queue_free()
	await process_frame
	if DisplayServer.get_name()!="headless":await create_timer(.2,true).timeout
	print("ENEMY_AUDIO ",count-errors,"/",count,"  ",DisplayServer.get_name())
	quit(0 if errors==0 else 1)
