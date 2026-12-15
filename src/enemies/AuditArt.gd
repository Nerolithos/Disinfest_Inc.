extends RefCounted
## Department of Records. Drawn from docs/art/enemies/audit-department.png.
## All positions are in metres; faces look down -Z. Skin overrides remain instance-local.
## A single SurfaceTool per pigment is shared within each articulated section.
const TINTS := {
	"carbon": ["41484a","1e2229",.9], "slate": ["606464","242c30",.79],
	"vellum": ["e5d7b8","a89374",.72], "tea": ["b89d75","78604a",.82],
	"seal": ["a84435","5c211c",.68], "ochre": ["ae925d","644b32",.21],
	"gilt": ["dbbc7a","8d643c",.19], "void": ["110f14","090810",.1],
	"nut": ["6f4332","3d2623",.86], "veneer": ["915c3b","583322",.94],
	"mist": ["a1ab97","555f59",.76], "shade": ["66766e","3e524a",.87],
	"frost": ["d6d4b9","848f78",.71]
}

static func _tints(d, names:Array) -> void:
	for key in names:
		var m: ShaderMaterial = d._style("ink").duplicate()
		var tint: Array = TINTS[key]
		m.set_shader_parameter("pigment", Color(tint[0]))
		m.set_shader_parameter("seam", Color(tint[1]))
		m.set_shader_parameter("weave", tint[2])
		d.styles[key] = m

# Dressmaker's rings, ordered from hem to shoulders. The fifth component offsets
# the centreline in depth; real corrugation and irregular hems survive side views.
static func _mantle(d, key:String, rings:Array, pleats:int, ripple:float, rag:float=0) -> void:
	var prev: Array[Vector3] = []
	var prev_n: Array[Vector3] = []
	var n := maxi(32,pleats*5)
	for i in rings.size():
		var p: Array = rings[i]
		var row: Array[Vector3] = []
		var norms: Array[Vector3] = []
		var t := float(i)/(rings.size()-1)
		for j in n:
			var a := TAU*j/n
			var f := a*pleats + 1.45*t + .33*cos(a*3.0+t)
			var r := 1.0 + ripple * (sin(f) + .18*sin(f*2.0))
			var y:float = p[0] + rag * pow(1.0-t,5.0) * (.6*sin(a*5.0) + .4*cos(f))
			row.append(Vector3(p[1]+p[2]*r*cos(a),y,p[4]+p[3]*r*sin(a)))
		var lo: Array = rings[maxi(i-1,0)]
		var hi: Array = rings[mini(i+1,rings.size()-1)]
		for j in n:
			var a := TAU*j/n
			var up := Vector3(hi[1]-lo[1]+(hi[2]-lo[2])*cos(a),hi[0]-lo[0],hi[4]-lo[4]+(hi[3]-lo[3])*sin(a))
			var across:Vector3 = row[(j+1)%n]-row[(j+n-1)%n]
			norms.append(up.cross(across).normalized())
		if i:
			for j in n:
				var k := (j+1)%n
				d._quad(key,prev[j],row[j],row[k],prev[k],prev_n[j],norms[j],norms[k],prev_n[k],Vector2(float(i-1)/(rings.size()-1),float(j)/n),Vector2(t,float(j+1)/n))
		prev = row
		prev_n = norms

static func _band(d,key:String,points:Array,widths:Array,axis:=Vector3.RIGHT) -> void:
	for i in points.size()-1:
		var n:Vector3 = axis.cross(points[i+1]-points[i]).normalized()
		var r := axis*float(widths[i])
		var s := axis*float(widths[i+1])
		d._quad(key,points[i]-r,points[i]+r,points[i+1]+s,points[i+1]-s,n,n,n,n,Vector2(0,float(i)/points.size()),Vector2(1,float(i+1)/points.size()))

static func _rim(d,k:String,c:Vector3,rx:float,ry:float,r:float,count:=32) -> void:
	var pts := []
	for i in count+1:
		var a := TAU*i/count
		pts.append(c+Vector3(cos(a)*rx,sin(a)*ry,0))
	d._cord(k,pts,r,7)

static func _seal(d,p:Vector3,r:float,key:="seal") -> void:
	_rim(d,key,p,r,r,r*.077,20)
	for i in 8:
		var a := i*TAU/8.0
		var b := Vector3(cos(a),sin(a),0)
		d._cord(key,[p+b*.18*r,p+b*.72*r],r*.078,5)

static func _fingers(d,p:Vector3,s:float,axis:Vector3,length:float,brass:bool) -> void:
	var u := axis.normalized()
	var v := Vector3(-u.y,u.x,0)*s
	var color := "ochre" if brass else "vellum"
	d._tube(color,[p-u*.055,p,p+u*length*.3],[length*.11,length*.186,length*.137],12,.64)
	for i in 5:
		var h := (i-2.0)/2.0
		var root := p + u*length*(.23 if i else .036) + v*length*h*.131
		var span := length*(.93-.20*h*h)
		var a := root+u*span*.39+v*length*h*.13+Vector3.FORWARD*length*.084
		var b := a+u*span*.34+v*length*h*.07+Vector3.FORWARD*length*.12
		var tip := b+u*span*.32-v*length*.060+Vector3.FORWARD*length*.086
		d._tube(color,[root,a,b],[length*.05,length*.037,length*.029],8)
		if brass:
			d._form("gilt",a,Vector3.ONE*length*.048,5,9)
			d._form("carbon",b,Vector3.ONE*length*.041,5,9)
		d._tube("gilt" if brass else "seal",[b,b.lerp(tip,.35),tip],[length*.030,length*.038,length*.002],7,.51)

# Small hanging mask rather than a round head. Recessed apertures, wire sutures,
# asymmetrical fracture line and a black backing remain visible from the side.
static func _mask(d,big:bool) -> void:
	d._form("carbon",Vector3(0,.02,.052),Vector3(.163,.212,.14),16,28)
	_mantle(d,"vellum",[
		[-.180,-.010,.012,.011,-.129],[-.161,-.006,.061,.045,-.100],
		[-.112,-.002,.099,.072,-.090],[-.032,0,.136,.089,-.081],
		[.035,.004,.149,.101,-.072],[.103,.008,.138,.092,-.066],
		[.171,.010,.102,.064,-.063],[.202,.010,.044,.028,-.055],[.207,.010,.002,.002,-.052]
	],3,.012)
	for side in [-1.0,1.0]:
		var s := float(side)
		var tall := not big and s>0.0
		var center:=Vector3(.062*s,.022,-.161)
		d._form("void",center,Vector3(.019 if tall else .039,.063 if tall else .015,.010),10,18)
		if big:
			d._cord("seal",[center,Vector3(.062*s,-.030,-.163),Vector3(.072*s,-.082,-.148)],.0039,5)
		var ear := Vector3(.145*s,.008,-.067)
		_rim(d,"ochre",ear,.026,.032,.006,14)
		d._form("gilt",ear,Vector3(.011,.012,.009),6,10)
	d._cord("nut",[Vector3(.015,.197,-.086),Vector3(.038,.138,-.143),Vector3(.012,.10,-.163),Vector3(.029,.065,-.174),Vector3(.016,.039,-.176)],.0023,5)
	d._cord("nut",[Vector3(.014,.099,-.165),Vector3(-.023,.091,-.165),Vector3(-.038,.067,-.172)],.0019,5)
	d._cord("void",[Vector3(-.071,-.079,-.145),Vector3(-.038,-.073,-.158),Vector3(.010,-.076,-.165),Vector3(.060,-.081,-.150)],.005,6)
	if not big:
		for i in 6:
			var x := i*.017-.048
			var z := -.166+absf(x)*.17
			d._cord("carbon",[Vector3(x,-.061,z),Vector3(x+.004,-.092,z+.003)],.0032,6)

static func auditor(d) -> void:
	_tints(d,["carbon","slate","vellum","tea","seal","ochre","gilt","void","nut"])
	var cold:bool = not d.cache.has(d.kind)
	if cold:
		_mantle(d,"carbon",[
			[.65,.008,.22,.13,.06],[.89,-.02,.20,.147,.044],[1.16,-.02,.151,.109,0],
			[1.44,.016,.242,.17,-.013],[1.60,.028,.298,.161,-.012],
			[1.693,.032,.197,.112,-.014],[1.71,.030,.072,.047,-.009]
		],9,.039,.112)
		for s in [-1.0,1.0]:
			var knee := Vector3(s*.102,.44,.017*s-.02)
			var foot := Vector3(.143*s,.096,s*.091)
			d._tube("slate",[Vector3(s*.1,.92,.04),knee+Vector3.UP*.022,knee,knee+Vector3.DOWN*.047,foot,foot+Vector3.DOWN*.04],[.098,.060,.077,.056,.053,.066],16,.94)
			d._form("carbon",foot+Vector3(0,-.042,-.061),Vector3(.075,.065,.149),10,20)
			d._form("nut",foot+Vector3(0,-.075,-.063),Vector3(.079,.021,.155),8,18)
			d._cord("ochre",[foot+Vector3(-.043,.008,-.117),foot+Vector3(0,.020,-.116),foot+Vector3(.045,.010,-.117)],.006)
			_band(d,"slate",[Vector3(.12*s,1.28,-.087),Vector3(.086*s,1.09,-.115),Vector3(.132*s,.85,-.148),Vector3(.185*s,.527,-.123)],[.066,.095,.113,.012])
			_band(d,"vellum",[Vector3(.102*s,1.70,-.135),Vector3(.161*s,1.54,-.209),Vector3(.111*s,1.515,-.212),Vector3(.14*s,1.481,-.212),Vector3(.016*s,1.238,-.173)],[.051,.085,.048,.064,.007])
			d._cord("tea",[Vector3(.088*s,1.636,-.164),Vector3(.122*s,1.545,-.215),Vector3(.097*s,1.506,-.217),Vector3(.122*s,1.478,-.217),Vector3(.013*s,1.241,-.176)],.004)
		# Each ledger has a stiff binding, ruled columns and bent upper corners.
		for i in 12:
			var a := (i-5.5)*.26
			var u := Vector3(sin(a),cos(a),.07)
			var v := Vector3(cos(a),-sin(a),0)
			var c := Vector3(.015,1.578,.132+i*.005)
			var e := c+u*(.438+.043*cos(i*3.0))
			_band(d,"tea" if i%3==0 else "vellum",[c,e-u*.132,e,e+u*.021+Vector3.BACK*.039],[.053,.076,.079,.068],v)
			for j in 4:
				var p := e - u*(.025+j*.036) + Vector3.FORWARD*.005
				d._cord("seal" if j==0 else "tea",[p-v*.064,p+v*.056],.0028,4)
			d._cord("tea",[e-v*.057+Vector3.FORWARD*.006,e-v*.056-u*.172+Vector3.FORWARD*.006],.003,5)
		_band(d,"seal",[Vector3(.02,1.636,-.185),Vector3(.013,1.57,-.233),Vector3(.003,1.53,-.226),Vector3(-.022,1.326,-.214),Vector3(.00,1.251,-.19)],[.024,.044,.021,.044,.001])
		d._form("ochre",Vector3(-.158,1.394,-.174),Vector3(.067,.067,.017),9,22)
		_seal(d,Vector3(-.158,1.394,-.195),.054,"gilt")
		for i in 3:
			d._form("gilt",Vector3(.0,1.185-i*.095,-.137),Vector3(.018,.018,.009),6,12)
	d._section(d,"LedgerBody")
	if cold:
		_mask(d,false)
		d._tube("ochre",[Vector3(-.023,.15,-.133),Vector3(-.024,.21,-.079),Vector3(-.021,.257,-.017),Vector3(-.022,.213,.054)],[.011,.016,.011,.01],8)
	d._section(d,"CeramicReceipt",Vector3(.035,1.747,-.224))
	for side in [-1.0,1.0]:
		var s := float(side)
		if cold:
			var elbow := Vector3(s*.089,-.374,.083*s)
			var cuff := Vector3(s*.136,-.692,-.118-.087*s)
			d._tube("carbon",[Vector3(0,.056,.025),Vector3(.054*s,-.081,0),elbow*.84,elbow,elbow+Vector3.DOWN*.051,cuff*.90,cuff],[.121,.114,.074,.099,.067,.073,.089],15)
			d._cord("slate",[Vector3(s*.065,.018,-.073),Vector3(s*.113,-.101,-.091),elbow+Vector3(.046*s,.042,-.048),elbow+Vector3(.060*s,0,-.048),cuff+Vector3(.045*s,.115,-.060)],.009,7)
			d._tube("slate",[cuff+Vector3.UP*.139,cuff+Vector3.UP*.106,cuff,cuff+Vector3.DOWN*.014],[.076,.096,.106,.108],16)
			d._tube("vellum",[cuff,cuff+Vector3.DOWN*.044],[.082,.092],14)
			for j in 2:
				d._cord("ochre",[cuff+Vector3(-.077,.019+.103*j,-.065),cuff+Vector3(0,.019+.103*j,-.105),cuff+Vector3(.077,.019+.103*j,-.065)],.004,5)
			for i in 2:
				d._form("gilt",cuff+Vector3(s*.054,.044+i*.042,-.080),Vector3(.014,.014,.01),6,10)
			_fingers(d,cuff+Vector3.DOWN*.059,s,Vector3(-s*.18,-1,-.05),.31,true)
		d._section(d,"Cuff%s"%side,Vector3(.249*s,1.556,.008))

# A rounded cabinet section with actual bevel rings; no BoxMesh proxy left.
static func _case(d,key:String,c:Vector3,w:float,h:float,depth:float) -> void:
	var pts := []
	var norms := []
	for i in 4:
		var a := PI*.5*i
		var o:= Vector3(signf(cos(a+.71))*(w-.022),signf(sin(a+.71))*(h-.022),0)
		for j in 5:
			var f := a+j*PI/8
			var n := Vector3(cos(f),sin(f),0)
			pts.append(c+o+n*.022)
			norms.append(n)
	for i in pts.size():
		var j := (i+1)%pts.size()
		var z := Vector3.BACK*depth
		d._quad(key,pts[i]-z,pts[j]-z,pts[j]+z,pts[i]+z,norms[i],norms[j],norms[j],norms[i],Vector2.ZERO,Vector2.ONE)
		for s in [-1.0,1.0]:
			var n:Vector3 = Vector3.BACK*s
			d._triangle(key,c+z*s,pts[i]+z*s,pts[j]+z*s,n,n,n,Vector2(.5,.5),Vector2(.5,.5)+Vector2(pts[i].x-c.x,pts[i].y-c.y),Vector2(.5,.5)+Vector2(pts[j].x-c.x,pts[j].y-c.y))

static func _drawer(d,y:float,z:float) -> void:
	_case(d,"veneer",Vector3(0,y,z+.107),.363,.144,.106)
	d._frame("ochre",Vector3(0,y,0),.349,.13,z,.007)
	d._frame("gilt",Vector3(0,y+.062,0),.104,.033,z-.017,.009)
	_case(d,"tea",Vector3(0,y+.062,z-.009),.099,.030,.007)
	for s in [-1.0,1.0]:
		d._form("ochre",Vector3(s*.119,y-.023,z-.021),Vector3(.026,.025,.021),8,14)
		for j in [-1.0,1.0]:
			d._form("gilt",Vector3(s*.320,y+.102*j,z-.008),Vector3(.012,.012,.008),6,10)
	d._tube("ochre",[Vector3(-.12,y-.022,z-.025),Vector3(-.083,y-.065,z-.082),Vector3(.079,y-.065,z-.082),Vector3(.119,y-.022,z-.025)],[.011,.016,.016,.011],10)

static func _cabinet(d,awake:bool) -> void:
	var c := 1.005 if awake else .726
	var h := .49 if awake else .678
	_case(d,"nut",Vector3(0,c,.055),.40,h,.245)
	for s in [-1.0,1.0]:
		var at := Vector3(.39*s,c,-.244)
		_case(d,"veneer",at,.028,h,.052)
		d._cord("ochre",[at+Vector3(0,-h,-.056),at+Vector3(0,h,-.056)],.011,7)
		_case(d,"nut",Vector3(0,c+s*h,0),.435,.037,.329)
		d._cord("ochre",[Vector3(-.43,c+s*h,-.334),Vector3(.43,c+s*h,-.334)],.007,6)
		for i in 3:
			d._cord("veneer",[Vector3(.408*s,c-h+.027,.272-i*.187),Vector3(.408*s,c+h-.028,.272-i*.187)],.012,7)
	if awake:
		_drawer(d,c+.311,-.441)
		_drawer(d,c-.31,-.387)
		var eye := Vector3(0,c,-.284)
		d._form("void",eye,Vector3(.364,.205,.124),16,36)
		d._form("ochre",eye+Vector3.FORWARD*.099,Vector3(.143,.120,.052),14,32)
		d._form("void",eye+Vector3.FORWARD*.147,Vector3(.033,.095,.012),12,20)
		d._form("vellum",eye+Vector3(.037,.048,-.151),Vector3.ONE*.017,8,13)
		for s in [-1.0,1.0]:
			d._tube("seal",[eye+Vector3(-.337,.007,-.046),eye+Vector3(-.158,s*.103,-.108),eye+Vector3(0,s*.14,-.127),eye+Vector3(.154,s*.1,-.108),eye+Vector3(.332,.004,-.058)],[.013,.023,.017,.026,.01],10,.67)
			for i in 12:
				var x := -.316+.057*i
				var p := Vector3(x,c+s*.175,-.359-s*.025)
				var length := .067+.045*absf(sin(i*3.6+s))+.047*absf(x)
				d._tube("vellum",[p,p+Vector3(.006,-s*.037,-.018),p+Vector3(-x*.087,-s*length,-.054)],[.027,.021,.001],8,.46)
	else:
		for i in 4:
			_drawer(d,c+(i-1.5)*.323,-.319)

static func mimic(d) -> void:
	_tints(d,["nut","veneer","ochre","gilt","tea","vellum","seal","void","carbon"])
	d.idle_variant=Node3D.new()
	d.add_child(d.idle_variant)
	d.active_variant=Node3D.new()
	d.add_child(d.active_variant)
	var cold:bool = not d.cache.has(d.kind)
	if cold:
		_cabinet(d,false)
	d._section(d.idle_variant,"MahoganyFile")
	if cold:
		_cabinet(d,true)
	d._section(d.active_variant,"FoldedOrgan")
	for i in 4:
		var s := -1.0 if i%2==0 else 1.0
		var z := -1.0 if i<2 else 1.0
		if cold:
			var k := Vector3(s*.304,-.027,z*.215)
			var ankle := Vector3(s*.445,-.256,z*.298)
			var toe := Vector3(s*.496,-.555,z*.36)
			d._tube("carbon",[Vector3.ZERO,Vector3(s*.153,-.126,z*.098),k,ankle,toe],[.092,.055,.059,.036,.004],13)
			d._tube("nut",[k,k.lerp(ankle,.4),ankle],[.07,.047,.042],10)
			d._form("ochre",k,Vector3(.048,.063,.071),9,18)
			d._form("ochre",ankle,Vector3(.049,.048,.047),8,16)
			d._cord("gilt",[k+Vector3.FORWARD*.057,ankle+Vector3.FORWARD*.039,toe+Vector3.UP*.084],.007,7)
		d._section(d.active_variant,"TornDrawer%d"%i,Vector3(s*.248,.554,z*.172))

static func observer(d) -> void:
	_tints(d,["frost","mist","shade","vellum","void","seal","tea"])
	var cold:bool = not d.cache.has(d.kind)
	if cold:
		_mantle(d,"mist",[
			[.30,-.118,.044,.034,.01],[.56,-.067,.17,.122,.044],[.91,.026,.234,.153,.056],
			[1.36,0,.292,.187,.072],[1.68,0,.24,.20,.067],[1.986,.004,.191,.16,.038],
			[2.151,.004,.141,.118,.03],[2.19,0,.009,.008,.024]
		],11,.121,.216)
		# Trailing torn veil panels fan out, each independently rippled and tapered.
		for i in 23:
			var a := TAU*i/23.0
			var dir := Vector3(cos(a),0,sin(a))
			var side := Vector3(-sin(a),0,cos(a))
			var low := .145+.53*(.5+.5*sin(3.94*i))
			var start := (1.53+.093*cos(i*2.35)) if dir.z<-.52 else (2.026+.083*sin(i))
			var rows := []
			for j in 19:
				var t := float(j)/18
				var y := lerpf(start,low,t)
				var rad := .15 + .214*sin(t*PI) + .054*sin(t*TAU*1.70+a)
				if dir.z<-.52:
					rad += .116*(1.0-t)
				if t<.18:
					rad -= .178*(.18-t)/.18
				var center := Vector3(-.081*t+.055*sin(6.6*t+a),y,.02)+dir*rad+side*.053*sin(11*t+a)
				var w := (.089+.022*sin(i))*(1.0-t*t*.98)*(.095+.905*smoothstep(0.0,.122,t))
				var curve := .021*sin(t*TAU*2+a)
				var ridge := center+dir*(curve+.015)
				rows.append([center-side*w,ridge,center+side*w])
				if j:
					for k in 2:
						var n := (dir+side*(.25 if k else -.25)+Vector3.UP*(.24*sin(t*10+a))).normalized()
						d._quad(["frost","mist","shade","mist","frost"][i%5],rows[j-1][k],rows[j-1][k+1],rows[j][k+1],rows[j][k],n,n,n,n,Vector2(k*.5,t-.05556),Vector2((k+1)*.5,t))
			if i%2==0:
				var edge := []
				for j in 17:
					edge.append(rows[j][0])
				d._cord("frost",edge,.0043,5)
		_mantle(d,"vellum",[
			[1.388,0,.011,.021,-.24],[1.48,0,.083,.085,-.215],
			[1.664,0,.136,.103,-.212],[1.85,0,.175,.129,-.208],
			[2.032,0,.169,.117,-.179],[2.132,0,.088,.075,-.132],[2.16,0,.01,.01,-.123]
		],3,.012)
		for s in [-1.0,1.0]:
			var at := Vector3(.088*s,1.821,-.317)
			d._form("void",at,Vector3(.043,.133,.026),15,22)
			d._tube("void",[at+Vector3.UP*.218,at+Vector3.UP*.088,at,at+Vector3.DOWN*.143],[.002,.03,.042,.004],10,.62)
			d._tube("seal",[Vector3(.088*s,1.746,-.326),Vector3(.083*s,1.665,-.311),Vector3(.075*s,1.599,-.297),Vector3(.048*s,1.461,-.293)],[.009,.005,.007,.001],7)
			# Broken cowl seam and the swept-away side of the veil.
			for i in 3:
				var off := Vector3(.021*s*i,-.031*i,.063*i)
				d._tube("frost" if i!=1 else "mist",[Vector3(0,2.172,-.121)+off,Vector3(.129*s,2.09,-.226)+off,Vector3(.2*s,1.90,-.233)+off,Vector3(.264*s,1.719,-.125)+off,Vector3(s*(.41+i*.044),1.55-i*.058,-.078)+off,Vector3(.418*s,1.424-.085*i,-.043)+off],[.034,.054,.039,.044,.023,.002],15,.51)
		d._form("void",Vector3(0,1.526,-.308),Vector3(.016,.024,.009),8,16)
	d._section(d,"ErodedListeningStone")
	for s in [-1.0,1.0]:
		d._mount_eye(d.parts[-1],"LeftPorcelainIris" if s<0 else "RightPorcelainIris",Vector3(.088*s,1.817,-.340),Vector3(.022,.025,.013),Vector3(0,-s*.076,-s*.045))
		# Do not darken the imported mesh globally: the spider shares it.
		var eye:Node3D = d.mounted_eyes[-1]
		for lens:MeshInstance3D in eye.find_children("*","MeshInstance3D",true,false):
			var base := lens.get_active_material(0) as BaseMaterial3D
			if base:
				var iris := base.duplicate() as BaseMaterial3D
				iris.albedo_color = Color("bcaa8c")
				iris.roughness = .86
				iris.metallic_specular = .14
				lens.set_surface_override_material(0,iris)
	for i in 6:
		var s := -1.0 if i%2==0 else 1.0
		var rank := floorf(i*.5)
		if cold:
			var elbow := Vector3(s*(.23+.035*rank),-.166,.043+.022*rank)
			var hand := Vector3(s*(.19-.104*rank),-.412+.06*sin(2.2*i),-.28-rank*.04)
			d._tube("vellum",[Vector3.ZERO,elbow*.90,elbow,elbow.lerp(hand,.12),hand],[.046,.024,.032,.03,.018],12,.87)
			d._tube("mist",[Vector3.ZERO,elbow*.26,elbow*.47],[.061,.057,.030],12,.76)
			_fingers(d,hand,s,Vector3(-.21*s,-1.0,-.08),.205,false)
		d._section(d,"StillFinger%d"%i,Vector3(s*.223,1.158+rank*.214,-.133))

static func _crown(d) -> void:
	var c := Vector3(.0,.03,.065)
	_rim(d,"ochre",c,.452,.455,.018,54)
	_rim(d,"gilt",c+Vector3.FORWARD*.006,.401,.406,.007,52)
	for i in 32:
		var a := TAU*i/32.0
		var dir := Vector3(cos(a),sin(a),0)
		var side := Vector3(-dir.y,dir.x,0)
		var tip := .637+.067*cos(i*2.26)
		var broad := i%4==0
		_band(d,"ochre",[c+dir*.266,c+dir*.443,c+dir*tip,c+dir*(tip+.027)+side*.012],[.009,.033 if broad else .008,.058 if broad else .006,.029 if broad else .001],side)
		if i%2==0:
			d._cord("gilt",[c+dir*.375+Vector3.FORWARD*.018,c+dir*(tip-.017)+Vector3.FORWARD*.018],.007,6)
		d._form("gilt",c+dir*.452,Vector3.ONE*.021,6,9)

static func _scroll(d,s:float,rank:float,anchor:Vector3) -> void:
	var last := []
	var width := .142-rank*.008
	var length := 1.25+.20*rank
	for i in 25:
		var t := float(i)/24.0
		var x := .132*sin(t*6.75+rank)*t+.161*t
		var c := anchor+Vector3(s*x,-length*t,-.14-.098*sin(t*TAU*1.43))
		var side := Vector3(cos(1.26*sin(t*7.73)),0,s*sin(1.26*sin(t*7.73)))
		var n := Vector3(side.z,0,-side.x)
		var row := []
		for j in 5:
			var u := j*.50-1.0
			row.append(c+side*u*width+n*.016*sin(3.2*u+t*8))
		if i:
			for j in 4:
				d._quad("vellum",last[j],last[j+1],row[j+1],row[j],n,n,n,n,Vector2(j*.25,t-.041667),Vector2((j+1)*.25,t))
			for k in [0,4]:
				d._cord("tea",[last[k],row[k]],.0045,4)
		if i in [4,12,20]:
			var p := c+n*.021
			var r := width*.46
			var pts: Array = []
			for h in 17:
				var a := TAU*h/16.0
				var dir := side*cos(a)+Vector3.UP*sin(a)
				pts.append(p+dir*r)
				if h%2==0:
					d._cord("seal",[p+dir*r*.23,p+dir*r*.85],.005,5)
			d._cord("seal",pts,.006,5)
		last = row

static func boss(d) -> void:
	_tints(d,["carbon","slate","vellum","tea","nut","seal","ochre","gilt","void"])
	var cold:bool = not d.cache.has(d.kind)
	if cold:
		_mantle(d,"carbon",[
			[.104,0,1.041,.636,.088],[.27,0,.939,.579,.078],[.66,.046,.681,.502,.088],
			[1.26,.025,.501,.378,.063],[1.65,0,.526,.431,.041],
			[2.22,0,.672,.471,.026],[2.42,0,.648,.4,.035],[2.57,0,.312,.242,.046],[2.61,0,.112,.117,0]
		],16,.107,.097)
		for i in 18:
			var a := TAU*i/18.0
			var u := Vector3(cos(a),0,sin(a))
			var v := Vector3(-u.z,0,u.x)
			var p := u*(1.19+.286*cos(i*4.4))
			d._tube("slate" if i%3==0 else "carbon",[u*.322+Vector3.UP*1.22,u*.595+v*.112+Vector3.UP*.58,u*.917+Vector3.UP*.19,p-v*.151+Vector3.UP*.059,p+v*.114+Vector3.UP*.084,p+v*.238+Vector3.UP*.174,p*.95+v*.232+Vector3.UP*.23],[.142,.115,.094,.044,.026,.014,.001],12,.76)
			d._cord("ochre",[u*.538+Vector3.UP*1.22,u*.783+v*.107+Vector3.UP*.61,u*1.011+Vector3.UP*.21],.009,6)
		for s in [-1.0,1.0]:
			for i in 3:
				var x:float = s*(.072+i*.118)
				var seam := [Vector3(s*.462,2.404,-.31),Vector3(x,1.97,-.469),Vector3(x,1.366,-.397),Vector3(x*1.25,.762,-.491),Vector3(x*2.264,.222,-.61)]
				d._cord("ochre",seam,.013 if i==1 else .008,7)
			for j in 3:
				var p := Vector3(s*(.152+.043*j),1.377-j*.293,-.523-j*.046)
				_seal(d,p,.055,"ochre")
			d._tube("seal",[Vector3(s*.456,1.89,-.45),Vector3(s*.371,1.268,-.447),Vector3(s*.463,.75,-.448),Vector3(s*.522,.44,-.48)],[.012,.018,.016,.052],10,.61)
		# Burnished chain swags and stitched fan medallions. The centre of each
		# swag sinks in front of the robe; ends run under the outer pleats.
		for row in 2:
			var chain := []
			for j in 25:
				var u := j/12.0-1.0
				var c := Vector3(.421*u,1.274-.172*row+.213*u*u,-.533-.03*row+.12*u*u)
				chain.append(c)
				if j%4==0:
					d._form("gilt",c,Vector3.ONE*.017,5,8)
			d._cord("ochre",chain,.008,6)
		for i in 4:
			var a := Vector3(.0,1.36-.169*i,-.541-i*.035)
			_rim(d,"ochre",a,.042,.087,.009,18)
			d._form("seal",a,Vector3(.019,.036,.014),7,12)
		var eye := Vector3(0,1.944,-.502)
		d._form("void",eye,Vector3(.497,.50,.112),16,42)
		d._form("tea",eye+Vector3.FORWARD*.077,Vector3(.348,.344,.085),14,38)
		d._form("vellum",eye+Vector3.FORWARD*.111,Vector3(.26,.260,.069),13,36)
		d._form("void",eye+Vector3.FORWARD*.179,Vector3(.035,.217,.02),11,23)
		_rim(d,"ochre",eye+Vector3.FORWARD*.071,.471,.471,.028,60)
		_rim(d,"gilt",eye+Vector3.FORWARD*.114,.398,.398,.012,56)
		for i in 48:
			var a := TAU*i/48
			var dir := Vector3(cos(a),sin(a),0)
			d._cord("gilt",[eye+dir*(.267 if i%4==0 else .332)+Vector3.FORWARD*.143,eye+dir*.388+Vector3.FORWARD*.143],.011 if i%4==0 else .005,6)
			if i%6==0:
				d._form("ochre",eye+dir*.48+Vector3.FORWARD*.077,Vector3.ONE*.041,7,14)
	d._section(d,"BuildingCore")
	if cold:
		_crown(d)
		_mask(d,true)
		for s in [-1.0,1.0]:
			d._tube("seal",[Vector3(s*.171,.03,-.063),Vector3(s*.19,-.054,-.126),Vector3(s*.247,-.26,-.161),Vector3(s*.272,-.464,-.235)],[.021,.018,.012,.006],9)
			for i in 4:
				var a:float = s*(i+.5)*.335
				var p:=Vector3(sin(a)*.213,cos(a)*.211,-.115)
				d._form("ochre",p,Vector3(.052,.053,.026),9,14)
				_seal(d,p+Vector3.FORWARD*.026,.042,"gilt")
	d._section(d,"SealAndBrokenCrown",Vector3(0,2.735,-.237))
	d.parts[-1].scale=Vector3(1.13,1.05,1.10)
	d.transforms[-1]=d.parts[-1].transform
	for i in 6:
		var s := -1.0 if i%2==0 else 1.0
		var rank := floorf(i*.5)
		if cold:
			var wrist := Vector3(s*(.751-.099*rank),.385-.334*rank,-.285-.267*rank)
			var elbow := Vector3(.398*s,.046-.138*rank,-.093-.151*rank)
			d._tube("carbon",[Vector3.ZERO,elbow*.47,elbow,elbow.lerp(wrist,.628),wrist],[.235,.199,.176,.227,.251],18,.78)
			d._tube("ochre",[wrist.lerp(elbow,.12),wrist.lerp(elbow,.064)],[.253,.254],19,.80)
			d._tube("slate",[wrist.lerp(elbow,.065),wrist],[.258,.254],19,.80)
			var center := elbow.lerp(wrist,.29)+Vector3.FORWARD*.226
			_seal(d,center,.066,"ochre")
			d._cord("ochre",[elbow+Vector3.FORWARD*.20,center+Vector3.DOWN*.089,wrist+Vector3.FORWARD*.235],.007,6)
			var axis:=Vector3(s*.81,.694-.701*rank,-.37).normalized()
			d._tube("vellum",[wrist-axis*.111,wrist,wrist+axis*.234],[.084,.069,.044],12)
			_fingers(d,wrist+axis*.224,s,axis,.263,false)
			_scroll(d,s,rank,wrist+Vector3(0,.143,-.019))
		d._section(d,"BedSheets%d"%i,Vector3(.493*s,2.327-.237*rank,.052))
