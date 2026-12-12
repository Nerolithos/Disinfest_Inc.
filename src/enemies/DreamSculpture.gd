extends Node3D
## Original procedural mesh sculptures. Materials describe ageing paper, veneer,
## ceramic and leaf tissue in the same low-chroma light.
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

func _leaf(k:String, root:Vector3, tip:Vector3, dip:float, width:float, twist:float, spots:=false) -> void:
	var right:Vector3=Vector3.UP.cross((tip-root).normalized()).normalized()
	if right.length_squared()<0.01:right=Vector3.RIGHT
	var points:=[];var widths:=[]
	var rows:=[]
	var normals:=[]
	for i in 13:
		var t:=float(i)/12.0
		var crest:=root.lerp(tip,t)+Vector3.UP*sin(PI*t)*dip+right*sin(t*PI*1.4)*twist
		var side:=right.rotated((tip-root).normalized(),t*twist*3.0)
		var w:=width*pow(maxf(.027,sin(PI*t)),0.78)
		var row:=[]
		for j in 5:
			var x:float=(float(j)-2.0)/2.0
			row.append(crest+side*w*x+Vector3.DOWN*(abs(x)*w*.28+sin(t*TAU*2.0+x*4.0)*w*.083))
		rows.append(row)
		points.append(crest+Vector3.UP*.009)
		widths.append(lerpf(.016,.0015,t)*minf(1,width*4.0))
		normals.append(Vector3.UP.rotated((tip-root).normalized(),t*twist*2.8))
	for i in 12:
		for j in 4:
			_quad(k,rows[i][j],rows[i][j+1],rows[i+1][j+1],rows[i+1][j],normals[i],normals[i],normals[i+1],normals[i+1],Vector2(j*.25,i/12.0),Vector2((j+1)*.25,(i+1)/12.0))
	_tube("lichen" if k=="leaf" or k=="lichen" else "bone",points,widths,5)
	if spots:
		for i in [3,5,7,9]:
			for side in [0,4]:
				var a:Vector3=rows[i][2]+Vector3.UP*.012
				var b:Vector3=rows[i+1][side]+Vector3.UP*.012
				_cord("lichen",[a,a.lerp(b,.61),b],.003,4)

func _frame(k:String,p:Vector3,nx:float,ny:float,nz:float,scallop:=0.013) -> void:
	# Rounded rectangular cross-sections rather than cuboid proxy anatomy.
	var pts:=[]
	for i in 25:
		var a:=TAU*i/24.0
		var u:=signf(cos(a))*pow(absf(cos(a)),.28)*nx
		var v:=signf(sin(a))*pow(absf(sin(a)),.28)*ny
		pts.append(p+Vector3(u,v,nz))
	_cord(k,pts,scallop,6)

func _paper(k:String, pos:Vector3, w:float, h:float, bow:float, drift:float) -> void:
	var rows:=[]
	for i in 13:
		var t:=float(i)/12.0
		var row:=[]
		for j in 7:
			var x:=float(j)/6.0-.5
			row.append(pos+Vector3(x*w*(1.0-0.23*t*t)+sin(t*3.5)*drift,-t*h,-sin(t*2.0)*bow+cos(x*4.1+t*2.0)*bow*.38+sin(x*13.0+t*8.0)*bow*.12))
		rows.append(row)
	for i in 12:
		for j in 6:
			var n:=Vector3(0,.28*sin(i*.15),-1).normalized()
			_quad(k,rows[i][j],rows[i][j+1],rows[i+1][j+1],rows[i+1][j],n,n,n,n,Vector2(j/6.0,i/12.0),Vector2((j+1)/6.0,(i+1)/12.0))

func _sew(k:String, at:Vector3, rx:float, ry:float, count:int, tilt:=0.0, p:=0.016) -> void:
	for i in count:
		var a:=TAU*i/float(count)
		var d:=Vector3(cos(a),sin(a),0).rotated(Vector3.FORWARD,tilt)
		var pt:=at+Vector3(cos(a)*rx,sin(a)*ry,0).rotated(Vector3.FORWARD,tilt)
		_cord(k,[pt-d*p,pt+d*p],maxf(.002,p*.18),5)

func _feature(k:String, key:String, at:Vector3, rad:Vector2, sink:float) -> void:
	_form(k,at,Vector3(rad.x,rad.y,sink),8,18)
	if key!="":
		_form(key,at-Vector3(0.0,-rad.y*.11,sink*.86),Vector3(rad.x*.36,rad.y*.69,sink*.49),7,14)
	_sew("brass",at-Vector3(0,0,sink*.55),rad.x*.95,rad.y*.95,13,0,.012)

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

func _auditor()->void:
	# An archivist caught head-first in a loose sheaf of carbon copy sheets.
	if not cache.has(kind):
		_form("ink",Vector3(0,1.09,.12),Vector3(.35,.76,.24),11,24,7,.13)
		for s in [-1.0,1.0]:
			_tube("felt",[Vector3(s*.18,.61,.04),Vector3(s*.22,.27,.11),Vector3(s*.18,.06,-.006),Vector3(s*.23,.045,-.16)],[.15,.10,.073,.035],10)
		for i in 5:
			var a:=float(i)-2.0
			_paper(["felt","linen","wood","felt","linen"][i],Vector3(a*.13,1.73,-.16+.02*absf(a)),.39,1.31+.08*sin(a*2.1),.17,.044*a)
		for i in 7:
			var y:=1.58-i*.126
			_cord("bone",[Vector3(-.134+.018*sin(i),y,-.293),Vector3(-.109+.016*sin(i),y-.003,-.298)],.0048,5)
			_cord("brass",[Vector3(.138,y-.037,-.272),Vector3(.174,y-.039,-.277)],.0042,5)
		_tube("felt",[Vector3(.03,1.55,-.28),Vector3(.035,1.39,-.338),Vector3(.062,1.11,-.325),Vector3(.068,.77,-.308)],[.05,.04,.032,.020],8,.56)

	_section(self,"LedgerBody")
	if not cache.has(kind):
		_form("bone",Vector3(0,0,0),Vector3(.26,.345,.18),14,26,3,.091,-.035)
		_form("wax",Vector3(0,.03,-.092),Vector3(.237,.28,.134),12,22,4,.04,-.028)
		_feature("ink","",Vector3(-.097,.035,-.196),Vector2(.065,.107),.019)
		_feature("ink","rust",Vector3(.104,.052,-.190),Vector2(.071,.077),.023)
		_tube("ink",[Vector3(-.107,-.140,-.180),Vector3(-.038,-.133,-.208),Vector3(.018,-.150,-.211),Vector3(.089,-.128,-.188)],[.010,.011,.015,.005],5)
		_sew("felt",Vector3(0,-.017,-.188),.197,.232,23,.11,.015)
	_section(self,"CeramicReceipt",Vector3(-.03,1.78,-.06))
	for side in [-1.0,1.0]:
		if not cache.has(kind):
			var s:=float(side)
			_tube("felt",[Vector3(0,0,0),Vector3(s*.30,-.12,-.05),Vector3(s*.43,-.46,-.16),Vector3(s*.51,-.58,-.27),Vector3(s*.44,-.67,-.29)],[.17,.132,.084,.042,.012],11,.61)
			for i in 3:
				_cord("brass",[Vector3(s*.37+i*s*.015,-.42-i*.05,-.225),Vector3(s*.46+i*s*.015,-.40-i*.05,-.229)],.006)
		_section(self,"Cuff%s"%side,Vector3(.28*side,1.48,.008))

func _stalker()->void:
	if not cache.has(kind):
		_form("ink",Vector3(0,0,0),Vector3(.42,.23,.57),12,26,7,.11,.085)
		_form("felt",Vector3(0,.05,-.08),Vector3(.32,.195,.55),12,23,5,.165)
		for n in 11:
			var a:=TAU*n/11.0
			var v:=Vector3(cos(a)*.29,.061+cos(a*.5)*.02,-.21+sin(a)*.46)
			_cord("bone",[v,v+Vector3(cos(a)*.09,-.045,sin(a)*.09),v+Vector3(cos(a)*.19,-.07,sin(a)*.21)],.012)
		# Ceramic bite plates and folded joints are part of the original mesh.
		for side in [-1.0, 1.0]:
			_tube("ink", [Vector3(side*.18,-.045,-.49),Vector3(side*.21,-.105,-.61),Vector3(side*.14,-.15,-.73),Vector3(side*.058,-.123,-.75)],[.058,.049,.028,.006],12,.73)
			_tube("bone", [Vector3(side*.185,-.072,-.55),Vector3(side*.167,-.111,-.659),Vector3(side*.112,-.121,-.711)],[.026,.021,.006],9,.57)
			for i in 4:
				var x:float=side*(.071+.022*i)
				_cord("rust",[Vector3(x,-.037-i*.013,-.596),Vector3(x+side*.019,-.06-i*.016,-.627)],.006,6)
		for i in 5:
			var a:=PI*float(i)/4
			var at:=Vector3(cos(a)*.24,.025+sin(a)*.105,-.602+absf(cos(a))*.039)
			_form("ink",at+Vector3.BACK*.025,Vector3(.061,.042,.044),11,24,4,.13)
			_sew("rust",at+Vector3.BACK*.006,.062,.044,11,a*.2,.009)
	_section(self,"NightMothThorax",Vector3(0,.56,0))
	for i in 5:
		var a:=PI*float(i)/4
		var center:=Vector3(cos(a)*.24,.025+sin(a)*.105,-.602+absf(cos(a))*.039)
		var eye_size:=.044 if i%2==0 else .055
		_mount_eye(parts[-1],"OccludedIris%d"%i,center,Vector3(eye_size,eye_size*.70,eye_size*.79),Vector3(-.17-sin(a)*.29,-cos(a)*.37,0))
	for a in range(6):
		if not cache.has(kind):
			var s:float=-1.0 if a%2==0 else 1.0
			var k:=float(a/2.0)-1.25
			_tube("felt",[Vector3(0,0,0),Vector3(s*.34,.19,k*.12),Vector3(s*.56,.27,k*.23),Vector3(s*.68,-.24,k*.47),Vector3(s*.84,-.39,k*.53)],[.11,.09,.055,.030,.009],9)
			_tube("bone",[Vector3(s*.39,.19,k*.15),Vector3(s*.55,.28,k*.23),Vector3(s*.59,.13,k*.36)],[.035,.027,.007],7)
			_cord("rust",[Vector3(s*.58,-.06,k*.42),Vector3(s*.60,-.14,k*.45),Vector3(s*.68,-.23,k*.47)],.007,5)
			_form("ink",Vector3(s*.55,.242,k*.24),Vector3(.066,.059,.066),9,15,5,.15)
			for j in 3:
				var h:=float(j)
				_cord("bone",[Vector3(s*(.58+h*.024),-.02-h*.056,k*.37-.022),Vector3(s*(.63+h*.026),-.05-h*.056,k*.40+.018)],.0065,5)
		_section(self,"ListeningLeg%d"%a,Vector3(-.18 if a%2==0 else .18,.47,float(a/2.0)*.15-.2))

func _mimic()->void:
	idle_variant=Node3D.new();add_child(idle_variant)
	active_variant=Node3D.new();add_child(active_variant)
	if not cache.has(kind):
		var rect:=BoxMesh.new();rect.size=Vector3(.83,1.40,.56)
		var st:=SurfaceTool.new();st.create_from(rect,0);building["wood"]=st
		for i in 4:
			var y:=-.535+float(i)*.35
			_frame("ink",Vector3(0,y,0),.405,.159,-.282,.013)
			_frame("brass",Vector3(0,y+.045,0),.134,.028,-.317,.017)
			_form("glass",Vector3(0,y-.05,-.293),Vector3(.103,.029,.019),5,12)
		_cord("brass",[Vector3(-.416,-.706,-.277),Vector3(-.42,-.05,-.284),Vector3(-.407,.687,-.283),Vector3(.41,.69,-.29)],.009)
	_section(idle_variant,"MahoganyFile",Vector3(0,.73,0))
	if not cache.has(kind):
		_form("ink",Vector3(0,1.03,.02),Vector3(.31,.69,.28),12,20,7,.16)
		_form("rust",Vector3(0,1.18,-.13),Vector3(.275,.395,.18),10,22,6,.13)
		_feature("ink","chalk",Vector3(0,1.45,-.313),Vector2(.151,.081),.046)
		_feature("felt","rust",Vector3(-.16,1.28,-.285),Vector2(.055,.085),.023)
		_feature("felt","rust",Vector3(.14,1.29,-.285),Vector2(.055,.077),.026)
		for i in 9:
			var x:=i*.054-.23
			_tube("felt",[Vector3(x,.87,-.14),Vector3(x,.74,-.28),Vector3(x*.86,.61,-.31)],[.038,.025,.007],7)
	_section(active_variant,"FoldedOrgan")
	for a in 4:
		if not cache.has(kind):
			var side:float=-1.0 if a%2==0 else 1.0
			var h:float=.35+float(a/2.0)*.26
			_paper("wood",Vector3(side*.05,h,-.14),.61,.31,.075,side*.09)
			_frame("brass",Vector3(side*.05,h-.133,0),.133,.033,-.23,.011)
			_tube("ink",[Vector3(0,0,.01),Vector3(side*.25,.14,-.18),Vector3(side*.42,-.13,-.33),Vector3(side*.67,-.32,-.29),Vector3(side*.79,-.18,-.43)],[.103,.082,.061,.030,.006],10,.84)
		_section(active_variant,"TornDrawer%d"%a,Vector3((-.22 if a%2==0 else .22),.56,0))

func _observer()->void:
	if not cache.has(kind):
		_form("bone",Vector3(0,1.32,.06),Vector3(.43,.98,.295),15,26,5,.15,-.057)
		_form("wax",Vector3(0,1.55,-.089),Vector3(.354,.71,.254),15,27,4,.09,-.034)
		_form("felt",Vector3(-.08,.42,.09),Vector3(.21,.42,.23),10,24,5,.19)
		for i in 7:
			var a:=TAU*i/7.0
			var t:=Vector3(cos(a)*.33,.32,sin(a)*.22)
			_tube("bone",[t+Vector3.UP*.62,t+Vector3.UP*.32,t,t*.85+Vector3(0,-.04,-.03)],[.075,.064,.040,.001],8)
		_feature("ink","",Vector3(-.112,1.74,-.326),Vector2(.077,.162),.043)
		_feature("ink","",Vector3(.105,1.76,-.315),Vector2(.064,.124),.040)
		_feature("ink","felt",Vector3(-.018,1.39,-.329),Vector2(.078,.039),.028)
		for sign_x in [-1.0,1.0]:
			var sx:=float(sign_x)
			_cord("bone",[Vector3(sx*.238,1.96,-.215),Vector3(sx*.202,1.88,-.293),Vector3(sx*.238,1.79,-.273),Vector3(sx*.200,1.61,-.273)],.010,6)
			_cord("rust",[Vector3(sx*.19,1.63,-.291),Vector3(sx*.207,1.55,-.274),Vector3(sx*.187,1.50,-.276)],.006,6)
			for tooth in 3:
				var q:=float(tooth)
				_cord("wax",[Vector3(sx*(.015+q*.015)-.018,1.401+q*.005,-.360),Vector3(sx*(.015+q*.015)-.018,1.384+q*.004,-.366)],.004,5)
		_cord("rust",[Vector3(-.132,1.619,-.350),Vector3(-.144,1.52,-.330),Vector3(-.164,1.359,-.314),Vector3(-.183,1.23,-.289)],.011)
		_cord("felt",[Vector3(.122,1.657,-.337),Vector3(.137,1.538,-.326),Vector3(.114,1.477,-.338)],.008)
	_section(self,"ErodedListeningStone")
	_mount_eye(parts[-1],"LeftPorcelainIris",Vector3(-.119,1.746,-.357),Vector3(.062,.090,.049),Vector3(-.035,.085,-.12))
	_mount_eye(parts[-1],"RightPorcelainIris",Vector3(.103,1.779,-.350),Vector3(.055,.075,.043),Vector3(.037,-.115,.085))
	for a in range(6):
		if not cache.has(kind):
			var s:float=-1.0 if a%2==0 else 1.0
			_tube("bone",[Vector3(0,0,0),Vector3(s*.22,.09,-.09),Vector3(s*.24,-.19,-.13),Vector3(s*.20,-.53,-.20),Vector3(s*.31,-.61,-.31)],[.10,.083,.050,.025,.004],8,.83)
		_section(self,"StillFinger%d"%a,Vector3(-.23 if a%2==0 else .23,1.08+xval(a),0.02*cos(a)))

func xval(a:int)->float:return float(a/2.0)*.12

func _hedge()->void:
	idle_variant=Node3D.new();add_child(idle_variant)
	active_variant=Node3D.new();add_child(active_variant)
	if not cache.has(kind):
		_form("wood",Vector3(0,.13,0),Vector3(.28,.13,.265),9,22,4,.11)
		for i in 12:
			var a:=float(i)*2.399963
			var size:=.39+float((i*7)%5)*.105
			_leaf("leaf" if i%3 else "lichen",Vector3(cos(a)*.033,.11,sin(a)*.033),Vector3(cos(a)*size,.26+float((i*11)%6)*.135,sin(a)*size),.38-float(i%4)*.045,.10+float(i%3)*.031,.09*sin(i*4.0),true)
	_section(idle_variant,"FoldedRosette")
	if not cache.has(kind):
		_form("wood",Vector3(0,.46,0),Vector3(.25,.41,.22),10,20,8,.21)
		_form("rust",Vector3(0,.71,-.06),Vector3(.262,.317,.22),12,20,5,.14)
		_form("ink",Vector3(0,.72,-.215),Vector3(.22,.241,.094),11,24)
		for i in 4:
			var a:=TAU*i/4.0
			_feature("rust","ink",Vector3(cos(a)*.098,.75+sin(a)*.102,-.294),Vector2(.049,.035),.028)
		_feature("ink","wax",Vector3(0,.73,-.294),Vector2(.053,.071),.038)
	_section(active_variant,"ListeningHeart")
	for i in range(8):
		var a:=float(i)*TAU/8
		if not cache.has(kind):
			_leaf("leaf" if i%3 else "lichen",Vector3.ZERO,Vector3(.50+.16*sin(i*2.6),.38+.25*cos(i*2.3),-.105),.29,.16,.17*sin(i*3.5),true)
			_tube("wood",[Vector3.ZERO,Vector3(.16,-.16,0),Vector3(.34,-.31,-.06),Vector3(.50,-.27,-.10)],[.072,.044,.029,.009],8)
		_section(active_variant,"TactileLeaf%d"%i,Vector3(cos(a)*.13,.37,sin(a)*.13))
		parts[-1].rotation.y=a
		transforms[-1]=parts[-1].transform

func _echo()->void:
	if not cache.has(kind):
		_form("glass",Vector3(0,.49,.10),Vector3(.32,.44,.54),13,28,5,.135)
		_form("ink",Vector3(0,.44,-.17),Vector3(.28,.32,.27),12,24,6,.12)
		_feature("ink","bone",Vector3(0,.59,-.436),Vector2(.151,.13),.033)
		for i in 5:
			var a:=float(i)*TAU/5
			_feature("felt","rust",Vector3(cos(a)*.16,.41+sin(a)*.16,-.40),Vector2(.040,.052),.025)
	_section(self,"WaterloggedFace")
	for i in range(7):
		if not cache.has(kind):
			var a:=float(i)*TAU/7
			var d:=Vector3(cos(a),0,sin(a))
			_leaf("glass" if i%3 else "bone",Vector3.ZERO,d*.66+Vector3.UP*.06,.15,.102,.11*cos(i),false)
			_tube("ink",[Vector3.ZERO,d*.19+Vector3.DOWN*.14,d*.41+Vector3.DOWN*.16,d*.62+Vector3.UP*.006],[.074,.058,.036,.006],8)
		_section(self,"WetFrond%d"%i,Vector3(0,.19,.15))

func _boss()->void:
	if not cache.has(kind):
		_form("ink",Vector3(0,1.59,.08),Vector3(.77,1.46,.50),15,30,8,.12,.06)
		_form("felt",Vector3(0,1.95,-.08),Vector3(.65,1.20,.49),15,28,10,.12)
		for i in 10:
			var a:=TAU*i/10.0
			var d:=Vector3(cos(a),0,sin(a))
			_tube("felt",[d*.19+Vector3.UP*1.01,d*.43+Vector3.UP*.75,d*.67+Vector3.UP*.32,d*.93+Vector3.UP*.14,d*.91+Vector3.UP*.06],[.16,.119,.071,.04,.006],9)
			_cord("bone",[d*.38+Vector3.UP*.87,d*.44+Vector3.UP*.78,d*.51+Vector3.UP*.68],.016)
		_feature("ink","wax",Vector3(0,1.84,-.57),Vector2(.27,.37),.070)
		_sew("brass",Vector3(0,1.84,-.626),.335,.453,29,.06,.027)
		for i in range(4):
			var side:float=-1.0 if i%2==0 else 1.0
			_feature("bone","felt",Vector3(side*(.318+i*.021),2.30-i*.2,-.496),Vector2(.079,.107),.03)
	_section(self,"BuildingCore")
	if not cache.has(kind):
		_form("wax",Vector3(0,.08,0),Vector3(.39,.40,.249),14,26,5,.12,-.041)
		_feature("ink","rust",Vector3(-.138,.10,-.224),Vector2(.112,.149),.058)
		_feature("ink","",Vector3(.147,.13,-.224),Vector2(.084,.119),.058)
		_feature("ink","bone",Vector3(0,-.095,-.244),Vector2(.13,.067),.047)
		for i in 11:
			var a:=TAU*i/11.0
			var d:=Vector3(cos(a),0,sin(a)); var e:=d.cross(Vector3.UP)
			_tube("brass",[d*.24+Vector3.UP*.23,d*.48+Vector3.UP*.36,d*.59+Vector3.UP*(.59+.09*cos(i*2.0)),d*.52+e*.09+Vector3.UP*.69],[.056,.043,.023,.003],9,.89)
		_sew("rust",Vector3(0,.053,-.238),.299,.277,29,.12,.022)
	_section(self,"SealAndBrokenCrown",Vector3(.02,2.79,-.19))
	for i in 6:
		if not cache.has(kind):
			var side:float=-1.0 if i%2==0 else 1.0
			var sl:=float(i/2.0)
			_tube("linen",[Vector3(0,0,.03),Vector3(side*.30,.13,-.07),Vector3(side*.48,-.08,-.19),Vector3(side*.61,-.49,-.27),Vector3(side*.74,-.62,-.39)],[.17,.14,.101,.046,.007],11,.76)
			_paper("wax" if i<2 else "linen",Vector3(side*.10,.08,-.13),.29,1.33+sl*.15,.27,side*(.15+sl*.14))
			for h in 7:
				var y:=-.20-float(h)*.103
				var x:=side*.10+sin(float(h)*.28)*side*.10
				_cord("rust" if h==0 else "bone",[Vector3(x-.063,y,-.23),Vector3(x+.037,y,-.238),Vector3(x+.082,y,-.246)],.006)
		_section(self,"BedSheets%d"%i,Vector3(-.56 if i%2==0 else .56,2.40-float(i/2.0)*.26,.11))

func build(v:String)->void:
	kind=v
	match kind:
		"auditor": _auditor()
		"ceiling_stalker": _stalker()
		"mimic": _mimic()
		"observer": _observer()
		"hedge_guest": _hedge()
		"echo_guest": _echo()
		"boss_chief_auditor": _boss()
		_: kind="auditor";_auditor()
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
