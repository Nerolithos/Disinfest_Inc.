extends Node3D

const CreatureArt = preload("res://src/enemies/CreatureArt.gd")
const AuditArt = preload("res://src/enemies/AuditArt.gd")
## Concept-led mesh sculptures. This node owns animated pivots, cached mesh
## geometry, and instance-local material state for both model families.
## Shared reduced CC0 ocular geometry is seated in original sculpted sockets.
const SEALED_IRIS = preload("res://assets/characters/dream_entities/sealed_iris.glb")
const SKIN = preload("res://assets/characters/dream_entities/liminal_skin.gdshader")
const PALETTE := {
	"ink": ["242a2b","191e21",0.68], "felt": ["43464b","272c34",0.73],
	"lichen": ["6b7568","444f42",0.63], "leaf": ["647261","414d40",0.62],
	"wax": ["b1aa95","7a796f",0.23], "bone": ["978f85","595b59",0.31],
	"rust": ["886c67","574b4a",0.50], "linen": ["817d75","555956",0.65],
	"wood": ["69625a","464747",0.88], "brass": ["897f6b","5d5950",0.31],
	"chalk": ["c2b9a4","98968b",0.12], "glass": ["778484","505e61",0.37],
}
var parts: Array[Node3D] = []
var transforms: Array[Transform3D] = []
var styles: Dictionary = {}
var building := {}
var mounted_eyes: Array[Node3D] = []
var eye_angles: Array[Vector3] = []
var idle_variant: Node3D
var active_variant: Node3D
var kind := ""
var time_cursor := 0.0
var open_weight := 0.0
var gone := 0.0
static var cache: Dictionary = {}

func _style(name: String) -> ShaderMaterial:
	if not styles.has(name):
		var spec: Array = PALETTE[name]
		var m := ShaderMaterial.new(); m.shader=SKIN
		m.set_shader_parameter("pigment",Color(spec[0])); m.set_shader_parameter("seam",Color(spec[1])); m.set_shader_parameter("weave",spec[2])
		styles[name]=m
	return styles[name]

func _triangle(key:String,a:Vector3,b:Vector3,c:Vector3,an:Vector3,bn:Vector3,cn:Vector3,au:Vector2,bu:Vector2,cu:Vector2) -> void:
	if not building.has(key):
		var fresh := SurfaceTool.new(); fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
		building[key]=fresh
	var st: SurfaceTool=building[key]
	st.set_normal(an); st.set_uv(au); st.add_vertex(a)
	st.set_normal(cn); st.set_uv(cu); st.add_vertex(c)
	st.set_normal(bn); st.set_uv(bu); st.add_vertex(b)

func _quad(k:String,a:Vector3,b:Vector3,c:Vector3,d:Vector3,an:Vector3,bn:Vector3,cn:Vector3,dn:Vector3,uv0:Vector2,uv1:Vector2) -> void:
	var au:=uv0; var bu:=Vector2(uv1.x,uv0.y);var cu:=uv1;var du:=Vector2(uv0.x,uv1.y)
	_triangle(k,a,b,c,an,bn,cn,au,bu,cu)
	_triangle(k,a,c,d,an,cn,dn,au,cu,du)

func _tube(k:String, control:Array, control_r:Array, sides:=9, flatten:=1.0) -> void:
	var pts:Array[Vector3]=[]
	var thickness:Array[float]=[]
	for i in control.size()-1:
		var a:Vector3=control[maxi(0,i-1)];var b:Vector3=control[i]
		var c:Vector3=control[i+1];var d:Vector3=control[mini(i+2,control.size()-1)]
		var n:=3 if control.size()<=7 and control.size()>=4 else 1
		for j in n:
			var t:=float(j)/n
			# Cardinal interpolation conserves the elbow but rounds the joint.
			pts.append(b.cubic_interpolate(c,a,d,t).lerp(b.lerp(c,t),.30))
			thickness.append(lerpf(control_r[i],control_r[i+1],t))
	pts.append(control[-1]);thickness.append(control_r[-1])
	var grid := []
	var norms := []
	var reference := Vector3.RIGHT
	for i in pts.size():
		var t: Vector3=(pts[mini(pts.size()-1,i+1)]-pts[maxi(0,i-1)]).normalized()
		var u:=reference.slide(t)
		if u.length_squared()<0.001:u=Vector3.BACK.slide(t)
		if u.length_squared()<0.001:u=Vector3.UP.slide(t)
		u=u.normalized();reference=u
		var v:=t.cross(u).normalized()
		var row:=[];var rn:=[]
		for j in sides:
			var theta:=TAU*j/float(sides)
			var r:=float(thickness[i])
			row.append(Vector3(pts[i])+u*cos(theta)*r+v*sin(theta)*r*flatten)
			rn.append((u*cos(theta)+v*sin(theta)/flatten).normalized())
		grid.append(row);norms.append(rn)
	for i in pts.size()-1:
		for a in sides:
			var b: int=(a+1)%sides
			_quad(k,grid[i][a],grid[i][b],grid[i+1][b],grid[i+1][a],norms[i][a],norms[i][b],norms[i+1][b],norms[i+1][a],Vector2(float(a)/sides,float(i)/(pts.size()-1)),Vector2(float(a+1)/sides,float(i+1)/(pts.size()-1)))

func _cord(k:String,p:Array,r:float, sides:=6) -> void:
	var rs:=[];rs.resize(p.size());rs.fill(r)
	_tube(k,p,rs,sides)

func _form(k:String,origin:Vector3,r:Vector3, latitude:=10, longitude:=22, folds:=0, amplitude:=0.0, skew:=0.0) -> void:
	var grid:=[];var norms:=[]
	for i in latitude+1:
		var phi:=lerpf(0.004,PI-0.004,float(i)/latitude)
		var row:=[];var nq:=[]
		for j in longitude:
			var a:=TAU*j/float(longitude)
			var rip:=1.0+amplitude*cos(a*folds+sin(phi*2.4))*sin(phi)
			var v:=Vector3(cos(a)*sin(phi),cos(phi),sin(a)*sin(phi))
			var nor:=Vector3(v.x/r.x,v.y/r.y,v.z/r.z).normalized()
			var pt:=origin+Vector3(v.x*r.x*rip+sin(phi)*skew,v.y*r.y,v.z*r.z*rip)
			row.append(pt);nq.append(nor)
		grid.append(row);norms.append(nq)
	for i in latitude:
		for j in longitude:
			var sj: int=(j+1)%longitude
			_quad(k,grid[i][j],grid[i][sj],grid[i+1][sj],grid[i+1][j],norms[i][j],norms[i][sj],norms[i+1][sj],norms[i+1][j],Vector2(float(j)/longitude,float(i)/latitude),Vector2(float(j+1)/longitude,float(i+1)/latitude))

func _frame(k:String,p:Vector3,nx:float,ny:float,nz:float,scallop:=0.013) -> void:
	# Rounded rectangular cross-sections rather than cuboid proxy anatomy.
	var pts:=[]
	for i in 25:
		var a:=TAU*i/24.0
		var u:=signf(cos(a))*pow(absf(cos(a)),.28)*nx
		var v:=signf(sin(a))*pow(absf(sin(a)),.28)*ny
		pts.append(p+Vector3(u,v,nz))
	_cord(k,pts,scallop,6)

func _sew(k:String, at:Vector3, rx:float, ry:float, count:int, tilt:=0.0, p:=0.016) -> void:
	for i in count:
		var a:=TAU*i/float(count)
		var d:=Vector3(cos(a),sin(a),0).rotated(Vector3.FORWARD,tilt)
		var pt:=at+Vector3(cos(a)*rx,sin(a)*ry,0).rotated(Vector3.FORWARD,tilt)
		_cord(k,[pt-d*p,pt+d*p],maxf(.002,p*.18),5)

func _section(parent:Node3D,key:String,at:Vector3=Vector3.ZERO)->void:
	var pivot:=Node3D.new();pivot.name=key;pivot.position=at;parent.add_child(pivot)
	parts.append(pivot);transforms.append(pivot.transform)
	if not cache.has(kind):
		var mesh:=ArrayMesh.new()
		var keys:=building.keys()
		for pigment in keys:
			(building[pigment] as SurfaceTool).index()
			(building[pigment] as SurfaceTool).commit(mesh)
		var d: Dictionary=cache.get(kind+"~assembling",{})
		d[key]=[mesh,keys]
		cache[kind+"~assembling"]=d
	var result: Dictionary=cache.get(kind,cache.get(kind+"~assembling",{}))
	var entry:Array=result[key]
	var node:=MeshInstance3D.new()
	node.mesh=entry[0]
	for i in entry[1].size():node.set_surface_override_material(i,_style(entry[1][i]))
	pivot.add_child(node)
	building.clear()

func _mount_eye(parent: Node3D, label: String, at: Vector3, size: Vector3, angles: Vector3) -> void:
	var socket := Node3D.new()
	socket.name = label
	socket.position = at
	socket.rotation = angles
	parent.add_child(socket)
	var lens := SEALED_IRIS.instantiate() as Node3D
	lens.scale = size
	socket.add_child(lens)
	mounted_eyes.append(socket)
	eye_angles.append(angles)

func build(v:String)->void:
	kind=v
	match kind:
		"auditor": AuditArt.auditor(self)
		"ceiling_stalker": CreatureArt.stalker(self)
		"mimic": AuditArt.mimic(self)
		"observer": AuditArt.observer(self)
		"hedge_guest": CreatureArt.hedge(self)
		"echo_guest": CreatureArt.echo(self)
		"boss_chief_auditor": AuditArt.boss(self)
		_: kind="auditor";AuditArt.auditor(self)
	if not cache.has(kind):
		cache[kind]=cache[kind+"~assembling"]
		cache.erase(kind+"~assembling")
	if idle_variant:active_variant.hide()

func animate(delta:float, action:String, tension:float, reveal:bool, power:float, launched:bool, shimmer:float, hit_amount:float, shielded:bool)->void:
	if action!="Frozen":time_cursor+=delta
	if idle_variant:
		if reveal:
			open_weight=minf(1.0,open_weight+delta*(4.2 if kind=="hedge_guest" else 6.5))
		idle_variant.visible=open_weight<.44
		active_variant.visible=open_weight>=.44
		idle_variant.rotation.z=sin(time_cursor*5.0)*tension*.054
		idle_variant.scale=Vector3(1.0+tension*.045,1.0-tension*.08,1.0+tension*.045)
		active_variant.scale=Vector3.ONE*lerpf(.51,1.0,open_weight)
	for i in parts.size():
		var part:=parts[i]
		var base:=transforms[i]
		var phi:=time_cursor*(8.2 if action=="Walk" else 2.05)+i*1.7
		var wave:=sin(phi)
		part.transform=base
		if action=="Frozen":continue
		match kind:
			"ceiling_stalker":
				part.rotation.x=0.04*wave if i==0 else .087*wave+.12*tension
				part.rotation.y+=0.05*wave
			"hedge_guest":
				if i>1:
					part.rotation.z=-((1.0-open_weight)*1.2+.19*wave)+tension*.21
			"mimic":
				if i>1:
					part.rotation.z=wave*.065+tension*.26
					part.rotation.x=.08*wave
			"observer":
				part.rotation.z=.013*wave if i==0 else .070*wave
				part.position.y+=sin(time_cursor*3.7)*(.028 if i==0 else .06)
			"echo_guest":
				part.rotation.x=wave*.11+tension*.20
				part.position.y+=sin(time_cursor*3.6)*.036
			"boss_chief_auditor":
				part.rotation.x=(.019 if i<2 else .10)*wave+tension*.035
				part.rotation.z=(.018 if i<2 else .088)*wave+tension*.077*signf(base.origin.x)
				if shielded and i==1:part.position.y+=.10+sin(time_cursor*3.5)*.04
			_:
				part.rotation.z=wave*(.035 if i==0 else .08)
				part.rotation.x=wave*.044+(tension*.13 if i>1 else 0.0)
		if action=="Walk" and kind in ["auditor","mimic","boss_chief_auditor"]:
			part.position.y+=sin(time_cursor*7.9)*.035
	if action=="Death":
		gone=minf(1.0,gone+delta*.65)
		scale=Vector3(1.0+.13*gone,maxf(.033,1-gone*1.17),1.0+.13*gone)
	else:
		var bob:=sin(time_cursor*2.35)*(.014 if kind=="observer" else .026)
		position.y=bob if kind!="ceiling_stalker" else lerpf(0.0,1.7,power)
		rotation.x=lerpf(0,-.14,tension) if not launched else .14
	for i in mounted_eyes.size():
		var pin := eye_angles[i]
		if action != "Frozen":
			pin.y += .065 * sin(time_cursor * 2.7 + i * .71)
			pin.x += .026 * sin(time_cursor * 3.2 + i * 1.1)
		mounted_eyes[i].rotation = pin
	for m:ShaderMaterial in styles.values():
		m.set_shader_parameter("pulse",tension)
		m.set_shader_parameter("flare",hit_amount)
		m.set_shader_parameter("shield",1.0 if shielded else 0.0)
		m.set_shader_parameter("shift",shimmer)
