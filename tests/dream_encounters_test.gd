extends SceneTree
## Native offline fixture. Not a manual full campaign playthrough.
class OperatorDouble extends Node3D:
	var hp:=100.0
	var watched:=false
	var hits:=0
	func is_looking_at_point(_p:Vector3,_a:float,_d:float)->bool:return watched
	func take_damage(value:float,_k:Vector3,_calm:float)->void:
		hp-=value;hits+=1
var Shadow:Script
var bad:=0;var total:=0
func _initialize()->void:check.call_deferred()
func expect(ok:bool,what:String)->void:
	total+=1
	if not ok:bad+=1;printerr("FAIL ",what)
func ticks(count:int)->void:
	for i in count:await physics_frame
func solid(parent:Node,at:Vector3,dims:Vector3)->StaticBody3D:
	var b:=StaticBody3D.new();b.position=at;b.collision_layer=1
	var col:=CollisionShape3D.new();var shape:=BoxShape3D.new()
	shape.size=dims;col.shape=shape;b.add_child(col);parent.add_child(b)
	return b
func threat(parent:Node,kind:String,at:Vector3,player:Node3D)->Node3D:
	var e=Shadow.new()
	e.setup(kind,at,[at],player)
	parent.add_child(e)
	return e
func check()->void:
	Shadow=load("res://src/enemies/EnemyBase.gd")
	var gs:=root.get_node("GameState")
	var stage:=Node3D.new();root.add_child(stage)
	solid(stage,Vector3(0,-.5,0),Vector3(55,1,55))
	var p:=OperatorDouble.new();p.position=Vector3(0,.045,-9);stage.add_child(p)
	var hedge=threat(stage,"hedge_guest",Vector3(0,.02,0),p)
	await ticks(54)
	expect(hedge.state==Shadow.AIState.IDLE and not hedge._mimic_revealed,"rosette is dormant and folded before detection")
	expect(hedge._visual.idle_variant.visible and not hedge._visual.active_variant.visible,"leaf disguise uses its own real mesh sculpture")
	p.position=Vector3(0,.045,-2.7)
	await ticks(26)
	expect(not hedge._mimic_revealed and hedge._shadow_tell>.10,"approach rustles before reveal")
	await ticks(44)
	expect(hedge._mimic_revealed and hedge._visual.active_variant.visible,"opening actually swaps to unfolded body")
	await ticks(90)
	expect(p.hits>=1 and p.hits<=2,"telegraphed lunge can land; one hit per lunge")
	hedge.queue_free();await ticks(2)
	p.position=Vector3(0,.045,-6);p.watched=true
	var second=threat(stage,"hedge_guest",Vector3(0,.02,0),p)
	gs.flashlight_on=true
	await ticks(58)
	expect(second._mimic_revealed,"persistent aimed light exposes a hiding hedge at range")
	gs.flashlight_on=false;second.queue_free();await ticks(2)
	var eye=threat(stage,"observer",Vector3(0,.02,0),p)
	await ticks(11)
	expect(eye.state==Shadow.AIState.FROZEN,"observer freezes under gaze")
	p.watched=false
	await ticks(11)
	expect(eye.state!=Shadow.AIState.FROZEN,"observer moves again after gaze breaks")
	eye.queue_free();await ticks(2)
	var cabinet=threat(stage,"mimic",Vector3(0,.02,0),p)
	expect(cabinet._visual.parts.size()==6 and not cabinet._mimic_revealed,"mimic disguise contains sculpted fittings and folded body")
	cabinet.take_damage(22,Vector3.ZERO,true)
	expect(cabinet._mimic_revealed,"damage exposes the mimic")
	cabinet.queue_free();await ticks(2)
	var echo=threat(stage,"echo_guest",Vector3(0,.02,0),p)
	echo.hear_noise(Vector3(0,0,-10),5.0)
	expect(echo.state==Shadow.AIState.INVESTIGATE and echo._noise_impulse==1.0,"water echo homes in on reflected footsteps")
	echo.queue_free();await ticks(2)
	var rat=threat(stage,"ceiling_stalker",Vector3(0,.02,0),p)
	await ticks(35)
	expect(rat._visual.parts.size()==7,"acoustic hunter with six individually animated listening arms")
	rat.queue_free();await ticks(2)
	p.position=Vector3(0,.045,-4.8);p.hits=0
	var boss=threat(stage,"boss_chief_auditor",Vector3(0,.02,0),p)
	await ticks(5)
	boss._start_warning(2,.40,6.0)
	await ticks(19)
	expect(p.hits==0 and boss._telegraph_ring.visible,"ink stain precedes boss attack")
	await ticks(69)
	expect(p.hits==1,"moving ring hits once")
	var shelter:=solid(stage,Vector3(0,1,-2.45),Vector3(4,2,.25))
	p.hits=0;boss._start_warning(2,.35,6.0)
	await ticks(78)
	expect(p.hits==0,"wave cannot damage through a wall")
	shelter.queue_free()
	boss.take_damage(9999,Vector3.ZERO,true)
	expect(boss.boss_phase==2 and boss.boss_shield_active and boss.hp>0,"forcefield cannot be skipped by overkill")
	boss.take_damage(9999,Vector3.ZERO,true)
	expect(boss.hp>0 and boss.boss_breakers_remaining==3,"shield protects core until three breakers")
	for i in 3:boss.on_boss_breaker_tripped()
	expect(not boss.boss_shield_active and boss.state==Shadow.AIState.STAGGER,"three breakers expose/stagger chief")
	boss.take_damage(9999,Vector3.ZERO,true)
	expect(boss.state==Shadow.AIState.DEAD and boss.boss_phase==3,"exposed chief enters collapse and can be defeated")
	stage.queue_free();await process_frame
	for seed in [27,408,1624,7719,90101]:
		for theme in ["GREENHOUSE","POOL","OFFICE","MAINTENANCE","SAFE_FLOOR","BOSS_FLOOR"]:
			var floor_index:=10 if theme=="BOSS_FLOOR" else (5 if theme=="SAFE_FLOOR" else 8)
			var blueprint:=FloorGenerator.generate_floor(seed,floor_index,"1.0.0",theme)
			expect(blueprint.verification["bfs_ok"] and blueprint.verification["spawn_safe"],"%s %d connected, gates safe and quiet spawn"%[theme,seed])
			var target:= "hedge_guest" if theme=="GREENHOUSE" else "echo_guest"
			if theme in ["GREENHOUSE","POOL"]:
				expect(blueprint.enemies.any(func(a):return a["kind"]==target),"%s retains its local specialist"%theme)
			if theme=="SAFE_FLOOR":expect(blueprint.enemies.is_empty(),"safe floor no enemy")
			if theme=="BOSS_FLOOR":expect(blueprint.enemies.size()==1 and blueprint.enemies[0]["kind"]=="boss_chief_auditor","boss floor isolated")
			if theme not in ["SAFE_FLOOR","BOSS_FLOOR"]:
				var repeat:=FloorGenerator.generate_floor(seed,floor_index,"1.0.0",theme)
				expect(blueprint.enemies==repeat.enemies and blueprint.enemies.size()>=4,
					"repeatable and populated encounter group "+theme)
	print("DREAM_ENCOUNTERS ",total-bad,"/",total)
	quit(1 if bad else 0)
