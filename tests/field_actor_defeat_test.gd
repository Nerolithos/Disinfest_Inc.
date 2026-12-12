extends SceneTree
## Gameplay rules only: test normal character defeat paths in the game scene.
var checks:=0
var failures:=0
func _initialize()->void:
	run.call_deferred()
func verify(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error(message)
func run()->void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var game := current_scene
	game.call("_on_start_new_game",771199,10)
	var floor = game.get("_current_scene")
	var player:Node3D=game.get_node("Player")
	var state:=root.get_node("GameState")
	var charge:Node=player.get_node("FieldCharge")
	var boss:Node3D=floor.boss_node
	boss.set_physics_process(false)
	var base:=Vector3(0,38,0)
	player.global_position=base+Vector3(8,0,0)
	player.set_physics_process(false)
	boss.global_position=base+Vector3(1.0,0,0)
	var enemy:Node3D=boss.get_script().new()
	var enemy_start:=base+Vector3(-1.0,0,0)
	var points:Array[Vector3]=[]
	enemy.setup("auditor",enemy_start,points,player,false)
	floor.add_child(enemy)
	enemy.set_physics_process(false)
	for i in 4: await physics_frame
	var initial_boss_hp: float = boss.hp
	fire(charge, player, base)
	verify(boss.hp < initial_boss_hp and boss.hp > 0.0, "C4 severely damages but does not execute a fresh Auditor")
	verify(enemy.hp == 0.0 and enemy.collision_layer == 0, "Ordinary enemy reaches the shared defeated state")
	boss.take_damage(boss.max_hp + 1.0)
	verify(boss.boss_phase == 2 and boss.boss_shield_active, "Boss still obeys phase and shield rules")
	var shielded_hp: float = boss.hp
	fire(charge, player, base)
	verify(boss.hp < shielded_hp and boss.hp > 0.0 and boss.boss_shield_active, "C4 respects shield and never bypasses breaker objective")
	var grenade: Node = player.get_node("TimedGrenade")
	shielded_hp = boss.hp
	fire(grenade, player, base)
	verify(boss.hp < shielded_hp and boss.hp > 0.0 and boss.boss_shield_active, "Timed grenade uses identical protected Boss damage")
	verify(state.bosses_defeated.count(10) == 0 and not floor.boss_portal_interact.enabled, "Explosions do not unlock the exit early")
	for i in 3:
		boss.on_boss_breaker_tripped()
	var exposed_hp: float = boss.hp
	fire(grenade, player, base)
	verify(exposed_hp - boss.hp > 100.0 and boss.hp > 0.0, "Exposed Boss takes heavy grenade damage")
	fire(grenade, player, base)
	verify(boss.hp > 0.0 and boss.boss_phase == 3, "Crossing the HP threshold triggers phase three naturally")
	boss.take_damage(boss.max_hp)
	verify(state.bosses_defeated.count(10) == 1 and floor.boss_portal_interact.enabled, "A normal victory unlocks evacuation exactly once")
	player.is_invulnerable=true
	var full:float=state.hp
	player.take_damage(full)
	verify(not player.is_dead and state.hp==full,"Regular dodge immunity remains unchanged")
	verify(not player.is_dead and state.hp==full,"Player outside the effect stays at full health")
	verify(is_instance_valid(charge._afterimage) and is_instance_valid(grenade._afterimage), "Both devices use the same burst and smoke effect")
	var emitted:= [0]
	player.player_died.connect(func():emit_only_once(emitted))
	var wall:=StaticBody3D.new()
	wall.collision_layer=1
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.20,3,3)
	shape.shape=box
	wall.add_child(shape)
	floor.add_child(wall)
	wall.global_position=base+Vector3(.6,0,0)
	player.global_position=base+Vector3(1.1,0,0)
	for i in 3: await physics_frame
	fire(charge,player,base)
	verify(not player.is_dead and state.hp==full,"A solid level wall still protects an in-range player")
	wall.queue_free()
	for i in 3: await physics_frame
	fire(charge,player,base)
	verify(player.is_dead and is_zero_approx(state.hp) and emitted[0]==1,"Eligible player defeat uses the ordinary death signal once even during an invulnerable pose")
	boss.defeat()
	player.defeat()
	verify(state.bosses_defeated.count(10)==1 and emitted[0]==1,"Repeated defeat resolution has no duplicate reward or death")
	paused=false
	game.queue_free()
	await process_frame
	for a in root.get_node("AudioManager").get_children():
		if a.has_method("stop"): a.stop()
		if a is AudioStreamPlayer or a is AudioStreamPlayer3D: a.stream=null
	await create_timer(.25,true).timeout
	print("FIELD ACTOR DEFEAT %d/%d"%[checks-failures,checks])
	quit(0 if failures==0 else 1)

func emit_only_once(emitted:Array)->void:
	emitted[0]+=1

func fire(source:Node,player:Node3D,point:Vector3)->void:
	var visual:Node3D=source.model(source.timed)
	source.add_child(visual)
	visual.global_position=point
	source._model=visual
	source._activate(player)
