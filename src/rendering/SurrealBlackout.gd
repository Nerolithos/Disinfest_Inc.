extends Node3D
## Floor-local theatrical failure. Cracks and hanging metal never take over collision.
const DECAY := preload("res://shaders/surreal_decay.gdshader")
const CONCRETE := preload("res://assets/textures/polyhaven/concrete_wall/albedo.jpg")
const EMBERS := 16
var lamps: Array[Dictionary] = []
var failures: Array[Node3D]=[]
var clock:=0.0

static func apply_darkness(env: Environment) -> void:
	env.background_color=Color("#06070a")
	env.ambient_light_color=Color("#77737c")
	env.ambient_light_energy=.008
	env.fog_light_color=Color("#131216")
	env.fog_density=.006

static func material_for(kind:int)->ShaderMaterial:
	var material:=ShaderMaterial.new()
	material.shader=DECAY
	material.set_shader_parameter("concrete",CONCRETE)
	material.set_shader_parameter("surface_kind",kind)
	return material

func build_lamps(bp:FloorBlueprint,stair_lane:Array=[])->void:
	var sites:Array[Vector2i]=[]
	for r in bp.rooms:
		var p:Vector2i=r["center"]
		if p not in stair_lane: sites.append(p)
	var budget:=sites.size()+7
	for y in range(1,bp.grid_h-1):
		for x in range(1,bp.grid_w-1):
			if sites.size()>=budget: break
			var p:=Vector2i(x,y)
			if bp.get_cell(x,y)!=FloorBlueprint.CellType.CORRIDOR or p in stair_lane: continue
			var free:=true
			for s in sites:
				if p.distance_squared_to(s)<15:
					free=false
					break
			if free: sites.append(p)
	var rng:=RandomNumberGenerator.new()
	rng.seed=bp.seed_hash^182902
	var shell:=_mat(Color("#777160"),.86)
	var socket:=_mat(Color("#2d2426"),.93)
	var ceramic:=_mat(Color("#a09c89"),.58)
	for i in sites.size():
		var field:=Node3D.new()
		field.name="DeadFluorescent"
		field.position=bp.cell_to_world(sites[i],bp.ceiling_height-.02)
		field.rotation.y=PI*.5 if i%2==0 else 0.0
		add_child(field)
		failures.append(field)
		_box(field,Vector3(0,-.039,0),Vector3(1.35,.09,.34),shell)
		_box(field,Vector3(0,-.096,0),Vector3(1.20,.05,.26),socket)
		var hung:=_box(field,Vector3(-.32,-.133,.045),Vector3(.46,.026,.12),ceramic)
		hung.rotation=Vector3(.32,.09,-.09)
		_rod(field,Vector3(.34,-.093,0),Vector3(.46,-.27,.071),.008,socket)
		_rod(field,Vector3(.46,-.27,.071),Vector3(.56,-.315,.09),.007,socket)
		_box(field,Vector3(.50,-.14,0),Vector3(.10,.047,.17),shell)
		if i==0 or (sites.size()>=6 and i==sites.size()-2): _arc(field,rng,i)

func _arc(field:Node3D,rng:RandomNumberGenerator,id:int)->void:
	field.name="SparkingFluorescent"
	var local:=OmniLight3D.new()
	local.name="MomentaryArc"
	local.position=Vector3(.42,-.19,.052)
	local.light_color=Color("#e2ad79")
	local.light_energy=0.0
	local.omni_range=2.16
	local.omni_attenuation=1.38
	local.shadow_enabled=false
	field.add_child(local)
	var shower:=MultiMeshInstance3D.new()
	shower.name="FallingEmbers"
	shower.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	var mote:=SphereMesh.new()
	mote.radial_segments=5
	mote.rings=2
	mote.radius=.010
	mote.height=.020
	var glow:=StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo=true
	glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mote.material=glow
	mm.mesh=mote
	mm.instance_count=EMBERS
	shower.multimesh=mm
	shower.custom_aabb=AABB(Vector3(-1.6,-3.8,-1.6),Vector3(3.2,4.2,3.2))
	shower.hide()
	field.add_child(shower)
	var vels:Array[Vector3]=[]
	for i in EMBERS: vels.append(Vector3(rng.randf_range(-.85,.85),rng.randf_range(-.33,.2),rng.randf_range(-.8,.8)))
	lamps.append({"light":local,"shower":shower,"vels":vels,"next":3.7+float(id)*.93,"period":rng.randf_range(12.0,18.0),"age":10.0})

func _process(dt:float)->void:
	tick_faults(dt)

func tick_faults(dt:float)->void:
	clock+=dt
	for l in lamps:
		l.age+=dt
		if clock>=l.next:
			l.age=0.0
			l.next=clock+l.period
		var age:float=l.age
		var glow:OmniLight3D=l.light
		var shower:MultiMeshInstance3D=l.shower
		var lit:=age<.86
		glow.light_energy=(.45*maxf(0.,1.-age/.18)+.19*maxf(0.,1.-absf(age-.25)/.10)) if lit else 0.0
		shower.visible=lit
		if not lit: continue
		var speed:Array[Vector3]=l.vels
		for i in EMBERS:
			var t:=maxf(0.,age-float(i%3)*.026)
			var fade:=maxf(0.,1.-t/(.41+float(i%5)*.10))
			var p:=glow.position+speed[i]*t+Vector3.DOWN*(2.84*t*t)
			var scale:=Vector3(.61,1.88,.61)*maxf(.012,fade)
			shower.multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(scale),p))
			shower.multimesh.set_instance_color(i,Color(1.0,.61+.27*fade,.25+.37*fade).darkened(.85-.85*fade))

func add_spalls(bp:FloorBlueprint,by_room:Array[Dictionary],protected:Array[Vector3]=[])->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=bp.seed_hash^30535
	var edge:=_mat(Color("#8b8170"),.91)
	var inner:=_mat(Color("#595143"),.95)
	var pit:=_mat(Color("#302922"),.96)
	var steel:=_mat(Color("#604638"),.69)
	steel.metallic=.44
	for m in [edge,inner,pit]: m.vertex_color_use_as_albedo=true
	for group in by_room:
		var walls:Array[Dictionary]=[]
		for candidate:Dictionary in group["walls"]:
			var a:Vector3=candidate["at"]
			var approved:=true
			for b in protected:
				if Vector2(a.x-b.x,a.z-b.z).length()<1.32: approved=false; break
			if approved: walls.append(candidate)
		if walls.size()<4: continue
		var n:=clampi(walls.size()/7,2,5)
		var stride:=maxi(1,walls.size()/n)
		var shift:=rng.randi_range(0,stride-1)
		for i in n: _spall(walls[(shift+i*stride)%walls.size()],rng,edge,inner,pit,steel)

func _spall(wall:Dictionary,rng:RandomNumberGenerator,edge:Material,inner:Material,pit:Material,steel:Material)->void:
	var section:=Node3D.new()
	section.name="ExposedRebarVoid%d"%get_child_count()
	section.position=Vector3(wall.at)+Vector3.UP*rng.randf_range(1.02,2.48)
	section.rotation.y=wall.yaw
	add_child(section)
	var width:=rng.randf_range(.56,.91)
	var height:=rng.randf_range(.29,.49)
	var face:=PackedVector3Array()
	var ridge:=PackedVector3Array()
	var back:=PackedVector3Array()
	for i in 15:
		var a:=float(i)*TAU/15.
		var jag:=rng.randf_range(.67,1.20)
		var p:=Vector3(cos(a)*width*jag,sin(a)*height*jag+cos(a)*.13,0)
		face.append(p+Vector3.BACK*rng.randf_range(-.045,-.031))
		ridge.append(p*.83+Vector3.BACK*rng.randf_range(.011,.04))
		back.append(p*.69+Vector3.BACK*rng.randf_range(-.031,-.023))
	_strip(section,face,ridge,edge,rng)
	_strip(section,ridge,back,inner,rng)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in back.size():
		st.set_color(Color.WHITE.darkened(rng.randf_range(.05,.57)))
		for p in [Vector3(0,0,-.029),back[i],back[(i+1)%back.size()]]: st.add_vertex(p)
	_finish(section,st,pit)
	for i in rng.randi_range(2,4):
		var y:=height*(-.38+.24*float(i))
		var a:=Vector3(-width*rng.randf_range(.39,.64),y,.038)
		var b:=Vector3(rng.randf_range(-.12,.17),y+rng.randf_range(-.07,.061),rng.randf_range(.05,.115))
		var c:=Vector3(width*rng.randf_range(.32,.68),y+rng.randf_range(-.05,.098),.034)
		_rod(section,a,b,.012,steel)
		_rod(section,b,c,.010,steel)
	if rng.randf()<.6: _rod(section,Vector3(-.18,-height*.35,.054),Vector3(.08,height*.35,.07),.012,steel)

func _strip(parent:Node3D,a:PackedVector3Array,b:PackedVector3Array,m:Material,rng:RandomNumberGenerator)->void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in a.size():
		var j:=(i+1)%a.size()
		for v in [a[i],a[j],b[i],a[j],b[j],b[i]]:
			st.set_color(Color.WHITE.darkened(rng.randf_range(.01,.40)))
			st.add_vertex(v)
	_finish(parent,st,m)

func _finish(parent:Node3D,st:SurfaceTool,m:Material)->void:
	st.generate_normals()
	_mesh(parent,st.commit(),m,Vector3.ZERO)

func _rod(parent:Node3D,a:Vector3,b:Vector3,r:float,m:Material)->MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=r
	mesh.bottom_radius=r*1.09
	mesh.height=a.distance_to(b)
	mesh.radial_segments=7
	mesh.rings=1
	var node:=_mesh(parent,mesh,m,(a+b)*.5)
	node.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	return node

func _box(parent:Node3D,p:Vector3,dim:Vector3,m:Material)->MeshInstance3D:
	var mesh:=BoxMesh.new()
	mesh.size=dim
	return _mesh(parent,mesh,m,p)

func _mesh(parent:Node3D,mesh:Mesh,m:Material,p:Vector3)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=m
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position=p
	parent.add_child(node)
	return node

func _mat(c:Color,roughness:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=roughness
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m
