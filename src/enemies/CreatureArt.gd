extends RefCounted
## Night ecology / plate I.  Local -Z is the face. Each _section is a
## separate animated pivot; geometry is cached, never the damage uniforms.
## Art direction and intended silhouettes: docs/art/enemies/night-ecology.png

static func _dye(s, key: String, base: String, shade: String) -> void:
	var mat: ShaderMaterial = s._style(key)
	mat.set_shader_parameter("pigment",Color(base))
	mat.set_shader_parameter("seam",Color(shade))

# Attach a skin to a grid of sculpted cross sections; normals follow the
# curvature rather than a constant plane. Duplicate column on closed rings.
static func _skin(s, key: String, rows: Array, loop := false) -> void:
	var end := rows.size()-1
	var last: int = rows[0].size()-1
	var normals := []
	for i in end+1:
		var strip := PackedVector3Array()
		for j in last+1:
			var du: Vector3 = rows[i][1 if loop and j==last else mini(j+1,last)]-rows[i][last-1 if loop and j==0 else maxi(0,j-1)]
			var dv: Vector3 = rows[mini(end,i+1)][j]-rows[maxi(0,i-1)][j]
			var n := du.cross(dv).normalized()
			strip.append(n if n.length_squared()>.5 else Vector3.UP)
		normals.append(strip)
	for i in end:
		for j in last:
			s._quad(key,rows[i][j],rows[i][j+1],rows[i+1][j+1],rows[i+1][j],
				normals[i][j],normals[i][j+1],normals[i+1][j+1],normals[i+1][j],
				Vector2(j/float(last),i/float(end)),Vector2((j+1)/float(last),(i+1)/float(end)))

# Ribbed cicada vanes, serrated leaves, folded corollas and pleated fins.
# Centerline: cubic Bezier. Width axis and arch are authored independently;
# stem, margin and venation follow the actual displaced points of each vane.
enum { ELYTRON, LEAF, PETAL, FIN }
static func _blade(s, mode: int, base: String, trim: String, p: Vector3, q: Vector3,
		r: Vector3, tip: Vector3, across: Vector3, width: float, phase: float) -> void:
	var rows := []
	var mid := []
	var edge := []
	var stem := []
	var steps := [12,20,12,16][mode] as int
	var sections := 8
	for i in steps+1:
		var t := float(i)/steps
		var arch := maxf(.001,sin(PI*t))
		var point := p.bezier_interpolate(q,r,tip,t)
		var axis := p.bezier_derivative(q,r,tip,t).normalized()
		var side := across.slide(axis).normalized()
		if side.length_squared()<.1: side=Vector3.UP.slide(axis).normalized()
		side=side.rotated(axis,(.19+.20*sin(phase))*sin(t*4.1+phase)+.3*t*t)
		var normal := side.cross(axis)
		var w := width*pow(arch,.71)*(.81+.42*t)
		if mode==PETAL: w=width*(.14+.86*sin(t*1.72))
		if mode==FIN: w=width*pow(arch,.55)*(.47+1.27*t)
		if mode==ELYTRON: w=width*pow(arch,.62)*(1.25-.63*t)
		var row := PackedVector3Array()
		for j in sections+1:
			var x := j*.25-1.0
			var rim := absf(x)
			var fold := -rim*rim*.30+cos(x*PI*3+t*3+phase)*.037
			var offset := Vector3.ZERO
			if mode==LEAF:
				offset += side*x*w*pow(rim,4)*(.073 if i%2 else -.086)
				fold+=.071*sin(20*t+phase+x)*rim
			elif mode==PETAL:
				fold+=.16*sin(x*8.4+phase+t)*t+.28*t*t
				offset -= axis*(.036*x*x+.013*sin(x*7+phase))*pow(t,3)
			elif mode==FIN:
				fold+=cos(x*PI*4)*.082
			row.append(point+side*x*w+normal*fold*w+offset)
		rows.append(row)
		mid.append(row[4]+normal*.0022)
		edge.append(row[-1])
		stem.append(lerpf(.007,.0007,t))
	_skin(s,base,rows)
	if mode==PETAL:
		# Curled, rolled lip in the pale tint of the reverse.
		s._cord(trim,Array(rows[-1]),.0032,4)
		for j in [2,4,6]:
			var ridge := []
			for i in range(5,steps+1): ridge.append(rows[i][j])
			s._cord("felt" if base=="rust" else "rust",ridge,.0027,4)
	else:
		s._tube(trim,mid,stem,5)
		if mode==ELYTRON:
			s._cord(trim,edge,.004,4)
		if mode==LEAF:
			for i in [3,6,9,12]:
				for j in [-1,1]:
					s._tube(trim,[mid[i],rows[i+2][4+j*2],rows[i+3][4+j*4]],[.0035,.0026,.0007],4)
		if mode==FIN:
			for j in [2,6]:
				var ray := []
				for i in steps+1:
					var surface:Vector3=rows[i][j]
					ray.append(surface+Vector3.UP*.003)
				s._cord(trim,ray,.0039,5)

static func _eyespot(i: int) -> Vector3:
	var x := float(i-2)
	return Vector3(x*.109,.049-.0115*x*x,-.605+.0175*x*x)

static func stalker(s) -> void:
	_dye(s,"rust","ab5840","452b30")
	_dye(s,"felt","665852","372d34")
	_dye(s,"ink","433c3c","221d24")
	_dye(s,"bone","ad987b","604e48")
	_dye(s,"wax","dbc29f","866f5d")
	var fresh: bool = not s.cache.has(s.kind)
	if fresh:
		s._form("ink",Vector3(0,.02,.093),Vector3(.377,.25,.539),15,32,6,.055)
		s._form("felt",Vector3(0,-.022,-.337),Vector3(.299,.203,.255),13,28,5,.04)
		for i in 4: # plate above the eyes
			var a:=float(i)
			var z:=-.581+a*.087
			var h:=.095+sin(.78*a)*.101
			var b:=.246+.017*a
			s._tube("felt" if i%2 else "ink",[Vector3(-b,.012,z+.10),Vector3(-b*.58,h,z+.03),
				Vector3(0,h+.033,z),Vector3(b*.58,h,z+.03),Vector3(b,.012,z+.10)],[.02,.047,.058,.047,.02],10,.77)
		for x in [-1.0,1.0]:
			var k:=float(x)
			# Antennae curve back above the cephalon and cast a thin arc.
			s._tube("bone",[Vector3(k*.107,.127,-.378),Vector3(k*.204,.369,-.18),Vector3(k*.30,.52,.17),
				Vector3(k*.382,.493,.51),Vector3(k*.43,.379,.62)],[.015,.0095,.007,.0045,.0014],7)
			for i in 6:
				var t:=i/5.0
				var col: String = ["bone","felt","wax","felt","bone","ink"][i]
				_blade(s,ELYTRON,col,"bone" if col=="felt" else "linen",
					Vector3(k*(.086+.136*t),.144-.145*t,-.272+.277*t),
					Vector3(k*(.192+.32*t),.423-.34*t,-.094+.24*t),
					Vector3(k*(.34+.255*t),.39-.409*t,.37+.332*t),
					Vector3(k*(.254+.222*t),.16-.397*t,.704+.064*t),
					Vector3(k,-.69,0),.123-.055*t,i+.25*k)
			for i in 3:
				var a:=float(i)
				s._tube("ink",[Vector3(k*(.089+a*.05),-.032,-.476),Vector3(k*(.125+a*.046),-.112,-.547),
					Vector3(k*(.119+a*.056),-.16,-.585)],[.065,.046,.022],10)
			s._tube("wax",[Vector3(k*.13,-.071,-.556),Vector3(k*.154,-.113,-.659),Vector3(k*.11,-.19,-.704),
				Vector3(k*.055,-.201,-.687)],[.058,.041,.022,.001],14,.76)
			s._tube("bone",[Vector3(k*.095,-.092,-.546),Vector3(k*.072,-.147,-.60),Vector3(k*.034,-.176,-.595)],[.021,.017,.001],9)
		for i in 5:
			var p:=_eyespot(i)
			var radius:=.068-.0075*absf(i-2)
			s._form("ink",p+Vector3.BACK*.034,Vector3(radius*1.18,radius*1.15,.065),10,20)
			s._form("rust",p,Vector3(radius,radius*.95,.033),10,20)
			s._sew("bone",p+Vector3.BACK*.002,radius*1.08,radius,13,0,.006)
			s._tube("felt",[p+Vector3(-radius,.01,-.012),p+Vector3(-radius*.48,radius*.74,-.027),
				p+Vector3(radius*.36,radius*.81,-.031),p+Vector3(radius,.015,-.018)],[.009,.015,.013,.006],7)
			s._form("wax",p+Vector3(-radius*.27,radius*.26,-.046),Vector3(.0047,.005,.003),5,7)
	s._section(s,"NightMothThorax",Vector3(0,.535,0))
	for i in 5:
		var size:=.045-.005*absf(i-2)
		s._mount_eye(s.parts[0],"OccludedIris%d"%i,_eyespot(i)+Vector3.FORWARD*.022,Vector3(size,size*.87,size*.53),Vector3(-.235,-.20*(i-2),0))
		# Retain the CC0 iris UVs but stain the whites like the painted eye
		# study. Do not mutate the imported material shared by the observer.
		var lens:MeshInstance3D=s.mounted_eyes[-1].find_children("*","MeshInstance3D",true,false)[0]
		var imported:=lens.get_active_material(0) as StandardMaterial3D
		if imported:
			var glaze:=imported.duplicate() as StandardMaterial3D
			glaze.albedo_color=Color("be6744")
			glaze.metallic=.0
			glaze.roughness=.85
			glaze.shading_mode=BaseMaterial3D.SHADING_MODE_PER_PIXEL
			lens.material_override=glaze
	for i in 6:
		var side: float = -1 if i%2==0 else 1
		var row := floorf(i*.5)-1.0
		if fresh:
			var knee:=Vector3(side*(.556-.092*absf(row)),.233-.086*row,row*.265)
			var ankle:=Vector3(side*(.81-.22*absf(row)),-.271,row*.59)
			var tip:=Vector3(side*(.762-.244*absf(row)),-.458,row*.63-.029)
			var hip:=knee*.52+Vector3.DOWN*.038
			s._tube("ink",[Vector3.ZERO,hip,knee,knee.lerp(ankle,.52),ankle],[.093,.065,.05,.032,.019],13,.78)
			s._tube("felt",[Vector3.ZERO, hip+Vector3.UP*.026,knee+Vector3.UP*.011],[.073,.076,.047],11,.8)
			s._form("felt",knee,Vector3(.069,.068,.071),8,13,5,.056)
			s._tube("wax",[ankle+Vector3.UP*.047, ankle, ankle.lerp(tip,.57)+Vector3(side*.018,0,0),tip],[.032,.029,.016,.001],11)
			s._tube("felt",[knee+Vector3.UP*.053,knee.lerp(ankle,.35),knee.lerp(ankle,.74),ankle],[.032,.069,.038,.032],12,.75)
			# Hook-shaped plate flares catch the side key; the thinner underlying
			# flexor continues through the joint without coplanar surfaces.
			for k in 3:
				var loc:=knee.lerp(ankle,.03+.195*k)
				var v:=Vector3(side*.063,.028,row*.022)
				s._tube("felt",[loc,loc+v,loc+v*1.44+Vector3.UP*.078],[.038,.023,.001],8,.57)
			s._tube("wax",[knee+Vector3(0,.017,-.058),knee.lerp(ankle,.37)+Vector3(0,0,-.063),ankle+Vector3(0,0,-.026)],[.003,.007,.001],5)
			for t in [.30,.69]:
				var location:Vector3=knee.lerp(ankle,t)
				var r:=.076 if t<.5 else .057
				var along:Vector3=(ankle-knee).normalized()
				s._tube("wax",[location-along*.013,location,location+along*.013],[r*.91,r*.956,r*.939],13,.97)
			s._tube("wax",[knee+Vector3.UP*.033,hip+Vector3.UP*.078,hip*.46+Vector3.UP*.046],[.012,.018,.001],7,.51)
		s._section(s,"ListeningLeg%d"%i,Vector3(side*.187,.46,row*.205-.046))

static func hedge(s) -> void:
	_dye(s,"rust","985041","582f31")
	_dye(s,"felt","783e37","452f2f")
	_dye(s,"linen","dd9574","946456")
	_dye(s,"leaf","465c4a","203534")
	_dye(s,"lichen","687756","353f39")
	_dye(s,"wood","533f39","282b29")
	_dye(s,"brass","a29569","756846")
	_dye(s,"wax","f0dab2","937455")
	var fresh: bool = not s.cache.has(s.kind)
	s.idle_variant=Node3D.new()
	s.add_child(s.idle_variant)
	s.active_variant=Node3D.new()
	s.add_child(s.active_variant)
	if fresh:
		s._form("wood",Vector3(0,.137,0),Vector3(.264,.137,.265),9,22,4,.11)
		for i in 11:
			var a:=float(i)*2.399963
			var d:=Vector3(cos(a),0,sin(a))
			var h:=.39+.48*(i/10.0)
			var w:=.77-.046*i
			_blade(s,LEAF,"leaf" if i%3 else "lichen","brass",Vector3.UP*.12,d*.12+Vector3.UP*(h+.08),
				d*w+Vector3.UP*(h+.29),d*(w*.84)+Vector3.UP*(h-.19),Vector3.UP.cross(d),.108+.018*(i%3),a)
	s._section(s.idle_variant,"FoldedRosette")
	if fresh:
		var heart:=Vector3(0,.652,-.103)
		s._form("wood",Vector3(0,.38,0),Vector3(.189,.319,.17),13,22,8,.17)
		s._form("ink",heart,Vector3(.182,.195,.166),16,25,6,.092)
		# Two offset whorls; central slit and pale anthers stay visible
		# from the high shoulder camera rather than facing the ground.
		for i in 15:
			var outer:=i<9
			var a:=TAU*(i/9.0 if outer else (i-8.67)/6.0)
			var d:=Vector3(cos(a),sin(a),.22*sin(a))
			var u:=Vector3(-sin(a),cos(a),.22*cos(a))
			var n:=Vector3(0,.21,-.98)
			var length:float=(.458 if outer else .254)+.034*sin(i*4.65)
			_blade(s,PETAL,"rust" if outer and i%3 else "felt","linen" if i%3 else "rust",
				heart+d*.071,heart+d*(length*.72)+n*(.152 if outer else .214),
				heart+d*(length*.63)+n*(.282 if outer else .323),
				heart+d*length+n*(.088 if outer else .218),u,.178 if outer else .108,a+.3)
			if outer:
				for j in 2:
					var tip:=heart+d*(.239+.058*sin(i*5.86+j))+u*(j-.5)*.042+n*(.25+.039*cos(i*1.7+j))
					s._tube("brass",[heart+d*.138,heart+d*.19+n*.18,tip],[.005,.004,.003],5)
					s._form("wax",tip,Vector3(.011,.017,.012),6,8)
		# Cupped exterior sepals soften the join behind the blossom.
		for i in 7:
			var a:=TAU*i/7.0+.24
			var d:=Vector3(cos(a),sin(a),.22*sin(a))
			var u:=Vector3(-sin(a),cos(a),.22*cos(a))
			_blade(s,PETAL,"wood","rust",heart+Vector3.BACK*.13,heart+d*.24+Vector3.BACK*.19,
				heart+d*.34+Vector3.BACK*.049,heart+d*.345+Vector3.FORWARD*.11,u,.138,a+.84)
		var eye:=heart+Vector3(0,.032,-.158)
		s._form("ink",eye,Vector3(.118,.129,.077),12,24)
		s._form("wax",eye+Vector3.FORWARD*.029,Vector3(.094,.112,.068),17,32)
		s._tube("ink",[eye+Vector3(0,.099,-.064),eye+Vector3(0,.039,-.097),eye+Vector3(0,-.04,-.097),
			eye+Vector3(0,-.096,-.061)],[.001,.018,.016,.001],10)
		s._form("chalk",eye+Vector3(.012,.038,-.112),Vector3(.009,.008,.003),5,8)
	s._section(s.active_variant,"ListeningHeart")
	for i in 8:
		var a:=i*TAU/8+.141
		if fresh:
			var h:=.435+.235*sin(2.43*i)
			if i in [1,2,3]: h=.059+.049*cos(i*2.5)
			_blade(s,LEAF,"leaf" if i%3 else "lichen","brass",Vector3.ZERO,Vector3(.08,h+.12,.09),
				Vector3(.804,h+.197,.135),Vector3(.663+.074*cos(i*1.82),h-.151,-.082),
				Vector3(0,0,1),.154+.034*sin(i*2.08),a)
			s._tube("wood",[Vector3(0,.043,0),Vector3(.091,-.077,-.043),Vector3(.27,-.263,-.015),
				Vector3(.383,-.283,.035),Vector3(.49,-.235,-.046),Vector3(.526,-.19,-.069)],[.069,.055,.024,.013,.009,.001],10)
			s._tube("brass",[Vector3(.155,-.15,0),Vector3(.217,-.21,.039),Vector3(.315,-.29,.097),
				Vector3(.413,-.233,.172)],[.017,.014,.008,.001],7)
		s._section(s.active_variant,"TactileLeaf%d"%i,Vector3(cos(a)*.104,.33,-sin(a)*.104))
		s.parts[-1].rotation.y=a
		s.transforms[-1]=s.parts[-1].transform

# A tapered spiral in the YZ plane. Convex septa mark the growth of
# successive chambers, narrowing in lockstep with the shell radius.
static func _conch(s) -> void:
	var rows := []
	var seam_l := []
	var seam_r := []
	var thickness := []
	for i in 139:
		var t:=i*TAU/60.0
		var r:=.44*exp(-.201*t)
		var radial:=Vector3(0,sin(t),-cos(t))
		var center:=Vector3(0,.551,.201)+radial*r+Vector3.BACK*.122*maxf(0,1.-t*1.1)
		var ring:=PackedVector3Array()
		for j in 25:
			var a:=j*TAU/24
			var swell:=1.0-.041*cos(t*15+cos(a)*1.7)+.013*cos(a*8-t*11)
			ring.append(center+r*swell*(Vector3.RIGHT*cos(a)*.744+radial*sin(a)*.568))
		rows.append(ring)
		# A single bullnose ridge on each side traces the logarithmic
		# whorl and reads against the finer perpendicular septa.
		seam_l.append(ring[1])
		seam_r.append(ring[11])
		thickness.append(r*.044)
		if i%4==1:
			s._cord("bone",Array(ring),r*.021,5)
			if i<69:
				s._cord("felt",Array(rows[i-1]),r*.014,4)
		if i<68 and i%4==2:
			for j in [0,3,7,10,14,17,22]:
				var dot_size:=r*(.012+.030*absf(sin(i*j)))
				s._form("felt",ring[j],Vector3(dot_size*.7,dot_size*1.36,dot_size),5,8)
	s._tube("lichen",seam_l,thickness,6)
	s._tube("lichen",seam_r,thickness,6)
	_skin(s,"glass",rows,true)

static func _speaker(s, center: Vector3, radius: float, miniature: bool) -> void:
	var rims:=[.066,.28,.46,.64,.78,.82,.89,.929,1.0,.995,.91,.83,.71]
	var depths:=[-.08,-.05,.037,.139,.267,.356,.355,.29,.24,.177,-.03,-.29,-.69]
	var rows:=[]
	for i in rims.size():
		var row:=PackedVector3Array()
		for j in 41:
			var a:=j*TAU/40
			var chip:float=.036 if j in [7,23,24,36] and i in [7,8,9] else .0
			row.append(center+radius*Vector3(cos(a)*(rims[i]-chip),sin(a)*(rims[i]-chip),-depths[i]+chip))
		rows.append(row)
		if i in [2,4,6,8]:
			s._cord("wood" if i==4 else "bone",Array(row),radius*.016,5)
		if i==7 and not miniature:
			for j in range(0,40,5): s._form("ink",row[j],Vector3(.008,.008,.006),5,9)
	if not miniature:
		for j in [6,12,27,34]:
			s._tube("wood",[rows[8][j],rows[7][j],rows[6][j],rows[5][j]],[.0025,.0045,.0027,.0006],5)
			s._tube("wood",[rows[4][j],rows[3][j],rows[2][j+1]],[.0027,.0017,.0005],4)
	_skin(s,"ink" if miniature else "wax",rows.slice(0,6),true)
	_skin(s,"bone" if miniature else "chalk",rows.slice(5),true)
	s._form("ink" if miniature else "bone",center,Vector3.ONE*radius*.34,14,28)
	if not miniature:
		s._form("wax",center+Vector3.FORWARD*.023,Vector3.ONE*radius*.27,13,29)
		s._form("wood",center+Vector3.FORWARD*(radius*.27+.024),Vector3(.011,.011,.006),6,10)

static func echo(s) -> void:
	_dye(s,"glass","667882","323943")
	_dye(s,"bone","948e83","595657")
	_dye(s,"chalk","aba699","696365")
	_dye(s,"wax","b2afa7","746960")
	_dye(s,"leaf","3d636c","253842")
	_dye(s,"lichen","8baba6","657874")
	var fresh:bool = not s.cache.has(s.kind)
	if fresh:
		_conch(s)
		s._form("felt",Vector3(0,.432,-.136),Vector3(.292,.31,.269),16,28,9,.071)
		_speaker(s,Vector3(0,.566,-.42),.252,false)
		_speaker(s,Vector3(0,.296,-.428),.069,true)
		for x in [-1.0,1.0]:
			var k:=float(x)
			for i in 3:
				var yaw:=.19+i*.125
				s._tube("bone" if i%2==0 else "glass",[Vector3(k*.116,.436,-.327),Vector3(k*yaw,.282,-.403),
					Vector3(k*(yaw+.054),.129,-.517+.081*i),Vector3(k*(yaw+.163),.062,-.683+.082*i),
					Vector3(k*(yaw+.295),.084,-.706+.083*i),Vector3(k*(yaw+.31),.137,-.634+.08*i)],
					[.046,.034,.021,.014,.008,.001],11,.67)
	s._section(s,"WaterloggedFace")
	for i in 7:
		if fresh:
			var a:float=-.67+(PI+1.34)*i/6.0
			var d:=Vector3(cos(a),0,sin(a))
			var b:=Vector3.UP.cross(d)
			_blade(s,FIN,"leaf","lichen",Vector3.ZERO,d*.297+Vector3.UP*.329,
				d*.639+Vector3.UP*.211-b*.159,d*.744-Vector3.UP*.064+b*.071,
				b,.212,.56*i)
			s._tube("leaf",[Vector3.ZERO,d*.221+Vector3.DOWN*.073,d*.44+Vector3.DOWN*.129+b*.06,
				d*.612+Vector3.DOWN*.088,d*.70+b*.117],[.076,.037,.024,.012,.001],9)
		s._section(s,"WetFrond%d"%i,Vector3(0,.207,.098))
