extends Node3D
## Original bloom-and-ink visual only: short bright petals, embers, then smoke.
## No collision bodies, damage, world settings, asset downloads or networking.
const PUFF_SHADER := preload("res://shaders/arcade_flare_puffs.gdshader")
const BLOOM_TINT := Color("#ff6632")
const HOT_AGE := .61
const TAIL_AGE := 5.6
const FIRE_COUNT := 8
const SMOKE_COUNT := 16
const SPARK_COUNT := 24
var age := 0.0
var flash: MultiMeshInstance3D
var smoke: MultiMeshInstance3D
var sparks: MultiMeshInstance3D
var bounce: OmniLight3D
var _fire_states: Array[Dictionary] = []
var _smoke_states: Array[Dictionary] = []
var _spark_states: Array[Dictionary] = []

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 417083 ^ hash(global_position)
	flash = _cloud_batch("WarmPetals", FIRE_COUNT, 0)
	smoke = _cloud_batch("TurbulentSmoke", SMOKE_COUNT, 1)
	smoke.hide()
	sparks = _spark_batch()
	for i in FIRE_COUNT:
		var a := float(i)*TAU/float(FIRE_COUNT)+rng.randf_range(-.20,.20)
		_fire_states.append({"dir":Vector3(cos(a),rng.randf_range(.31,.75),sin(a)),
			"start":rng.randf_range(0.0,.09) if i>0 else 0.0,"seed":rng.randf(),"size":rng.randf_range(.60,1.20),"phase":rng.randf_range(.19,.45)})
	for i in SMOKE_COUNT:
		var a := float(i)*2.399963+rng.randf_range(-.23,.23)
		_smoke_states.append({"dir":Vector3(cos(a),0,sin(a)),"start":rng.randf_range(.11,1.14),
			"span":rng.randf_range(2.45,4.45),"seed":rng.randf(),"size":rng.randf_range(.51,1.13),
			"spin":rng.randf_range(.65,1.18)})
	for i in SPARK_COUNT:
		var a := rng.randf_range(0.0,TAU)
		_spark_states.append({"dir":Vector3(cos(a),rng.randf_range(.35,.96),sin(a)).normalized(),
			"phase":rng.randf_range(.54,1.02),"size":rng.randf_range(.007,.023),"speed":rng.randf_range(.65,2.95)})
	bounce=OmniLight3D.new()
	bounce.name="FleetingOrangeBounce"
	bounce.position.y=.37
	bounce.light_color=BLOOM_TINT
	bounce.omni_range=4.0
	bounce.omni_attenuation=1.16
	bounce.shadow_enabled=true
	add_child(bounce)
	update_visuals(0.0)

func _process(delta: float) -> void:
	update_visuals(delta)

func update_visuals(delta: float) -> void:
	age+=delta
	flash.visible=age<HOT_AGE
	sparks.visible=age<1.04
	smoke.visible=age>.1 and age<TAIL_AGE
	bounce.light_energy=2.8*pow(maxf(0.0,1.0-age/.24),1.9)
	bounce.visible=bounce.light_energy>.001
	if flash.visible: _write_fire()
	if smoke.visible: _write_smoke()
	if sparks.visible: _write_sparks()
	if age>=TAIL_AGE: queue_free()

func _write_fire() -> void:
	for i in FIRE_COUNT:
		var p:=_fire_states[i]
		var u:=clampf((age-float(p.start))/maxf(.01,float(p.phase)),0.0,1.0)
		var active:=age>=float(p.start)
		var spread:=.19 + 1.04*(1.0-pow(1.0-u,2.6))
		var center:Vector3=Vector3(0,.17,0)+Vector3(p.dir)*spread
		if i==0: center=Vector3(0,.28+u*.73,0)
		var grow:=float(p.size)*(.16+.94*(1.-pow(1.-u,2.9)))
		if i==0: grow*=1.58
		var alpha:=pow(1.-u,1.85)*smoothstep(0.0,.13,u) if active else 0.0
		if i==0 and active: alpha=maxf(alpha,.71*pow(1.-u,3.6))
		_place(flash,i,center,Vector3(grow,grow*1.18,1),Color(u,float(p.seed),alpha,1))

func _write_smoke() -> void:
	for i in SMOKE_COUNT:
		var q:=_smoke_states[i]
		var dt:=maxf(0.0,age-float(q.start))
		var u:=clampf(dt/float(q.span),0.0,1.0)
		var occupied:=age>=float(q.start)
		var off:=_smoke_motion(q, dt)
		var size:float=(.46+1.06*dt/(1.13+dt))*float(q.size)
		var alpha:=.43*smoothstep(0,.17,dt)*pow(1.0-u,1.32) if occupied else 0.0
		_place(smoke,i,off,Vector3(size,size*(1.13+.24*float(q.seed)),1),Color(u,float(q.seed),alpha,1))

static func _smoke_motion(q: Dictionary, dt: float) -> Vector3:
	var spread := .14+(1.0-exp(-dt*1.85))*(.68+.56*float(q.seed))
	var neck := .22+dt*(.26+.12*float(q.seed))+float(q.seed)*.40
	var dir := Vector3(q.dir).rotated(Vector3.UP,dt*float(q.spin)*.40)
	return dir*spread+Vector3(.16*dt+.11*sin(dt*3.4+float(q.seed)*7.0),neck,.083*dt)

func _write_sparks() -> void:
	for i in SPARK_COUNT:
		var v:=_spark_states[i]
		var phase:=clampf(age/float(v.phase),0.0,1.0)
		var ray:=Vector3(v.dir)
		var distance:=float(v.speed)*age/(1.0+age*1.85)
		var center:=Vector3(0,.17,0)+ray*distance+Vector3.DOWN*(.89*age*age)
		var size:=float(v.size)*maxf(.005,1.-phase)
		var along:=ray*maxf(.005,float(v.speed)) + Vector3.DOWN*age*.72
		var side:=along.normalized()
		var t:=Basis.looking_at(side, Vector3.RIGHT if absf(side.y)>.95 else Vector3.UP)
		var tint:=Color("#ffd490").lerp(BLOOM_TINT,phase).darkened(phase*.58)
		if center.y<.037 or phase>=1.0:
			size=.0001
		_place(sparks,i,center,Vector3(size,size,size*3.0),tint,t)

func _place(batch: MultiMeshInstance3D, i: int, p:Vector3, scale:Vector3, color:Color, direction := Basis.IDENTITY) -> void:
	batch.multimesh.set_instance_transform(i,Transform3D(direction.scaled_local(scale),p))
	if batch==sparks: batch.multimesh.set_instance_color(i,color)
	else: batch.multimesh.set_instance_custom_data(i,color)

func _cloud_batch(label: String, count: int, mode: int) -> MultiMeshInstance3D:
	var batch:=MultiMeshInstance3D.new()
	batch.name=label
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.custom_aabb=AABB(Vector3(-3.1,-1.0,-3.1),Vector3(6.2,5.0,6.2))
	var instances:=MultiMesh.new()
	instances.transform_format=MultiMesh.TRANSFORM_3D
	instances.use_custom_data=true
	var pane:=QuadMesh.new()
	pane.size=Vector2(1.7,1.7)
	instances.mesh=pane
	instances.instance_count=count
	batch.multimesh=instances
	var mat:=ShaderMaterial.new()
	mat.shader=PUFF_SHADER
	mat.set_shader_parameter("kind",mode)
	mat.render_priority=1 if mode==0 else 0
	batch.material_override=mat
	add_child(batch)
	return batch

func _spark_batch() -> MultiMeshInstance3D:
	var batch:=MultiMeshInstance3D.new()
	batch.name="OrangeEmbers"
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var instances:=MultiMesh.new()
	instances.transform_format=MultiMesh.TRANSFORM_3D
	instances.use_colors=true
	var shape:=SphereMesh.new()
	shape.radial_segments=5
	shape.rings=2
	shape.radius=.5
	shape.height=1.0
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	shape.material=mat
	instances.mesh=shape
	instances.instance_count=SPARK_COUNT
	batch.multimesh=instances
	batch.custom_aabb=AABB(Vector3(-3,-1,-3),Vector3(6,4,6))
	add_child(batch)
	return batch
