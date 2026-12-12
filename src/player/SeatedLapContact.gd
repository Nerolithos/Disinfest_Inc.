extends RefCounted
## Left-front cloth only, extracted once from the imported body. Sample after
## the seated skirt bones are applied; the left hand never animates through it.

var _rig: Skeleton3D
var _skin: Skin
var _rest := PackedVector3Array()
var _joints: Array[PackedInt32Array] = []
var _weights: Array[PackedFloat32Array] = []
var _faces := PackedInt32Array()
var _hand := PackedInt32Array()
var _binds: Dictionary = {}
var _bone_mats: Dictionary = {}

func bind(rig: Skeleton3D) -> void:
	_rig=rig
	var mesh := rig.get_node_or_null("Body") as MeshInstance3D
	if mesh==null or mesh.mesh==null or mesh.skin==null:
		return
	_skin=mesh.skin
	var cloth: Dictionary = {}
	var hand: Dictionary = {}
	var left_id:=rig.find_bone("J_Bip_L_Hand")
	for b in _skin.get_bind_count():
		var idx := _skin.get_bind_bone(b)
		if idx<0:idx=rig.find_bone(_skin.get_bind_name(b))
		_binds[b]=idx
		if idx>=0 and str(rig.get_bone_name(idx)).to_lower().contains("skirt"):
			cloth[b]=true
		var ancestor:=idx
		while ancestor>=0 and ancestor!=left_id: ancestor=rig.get_bone_parent(ancestor)
		if ancestor>=0 and ancestor==left_id: hand[b]=true
	if cloth.is_empty():
		return
	for n in mesh.mesh.get_surface_count():
		var a := mesh.mesh.surface_get_arrays(n)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var j: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		if j.size()!=v.size()*4 or w.size()!=j.size():
			continue
		var cloth_vertices: Dictionary = {}
		var hand_regions: Dictionary = {}
		for i in v.size():
			var p:=v[i]
			if p.x>.36:
				var palm_weight:=0.0
				for k in 4:
					if hand.has(j[i*4+k]):palm_weight+=w[i*4+k]
				if palm_weight>.72:
					var key:=Vector3i(roundi(p.x*142.0),roundi(p.y*142.0),roundi(p.z*142.0))
					hand_regions[key]=i
			if p.x<-.055 or p.z<-.057:
				continue
			var weight:=0.0
			for k in 4:
				if cloth.has(j[i*4+k]): weight+=w[i*4+k]
			if weight>.12: cloth_vertices[i]=true
		if indices.is_empty():
			indices.resize(v.size())
			for i in v.size(): indices[i]=i
		var mapped: Dictionary = {}
		for i in range(0,indices.size()-2,3):
			if not cloth_vertices.has(indices[i]) and not cloth_vertices.has(indices[i+1]) and not cloth_vertices.has(indices[i+2]):
				continue
			for k in 3:
				var old := indices[i+k]
				if not mapped.has(old):
					mapped[old]=_rest.size()
					_rest.append(v[old])
					_joints.append(j.slice(old*4,old*4+4))
					_weights.append(w.slice(old*4,old*4+4))
				_faces.append(mapped[old])
		var samples:=hand_regions.values()
		var step:=maxi(1,ceili(float(samples.size())/190.0))
		for i in range(0,samples.size(),step):
			var old:=int(samples[i])
			_hand.append(_rest.size())
			_rest.append(v[old])
			_joints.append(j.slice(old*4,old*4+4))
			_weights.append(w.slice(old*4,old*4+4))


func approach_lift(wrist_y: float) -> float:
	# At partial blend, interrogate the animated hand itself (not the IK
	# goal). Raise only by the amount required to pass the moving cloth.
	if _hand.is_empty():return 0.0
	_bone_mats.clear()
	var points:=PackedVector3Array()
	for i in _hand: points.append(_deformed(i))
	var fabric:=surface_heights(points,wrist_y)
	var rise:=0.0
	for j in points.size():
		if is_finite(fabric[j]):
			rise=maxf(rise,fabric[j]-points[j].y+.008)
	return minf(rise,.115)

func _deformed(i: int) -> Vector3:
	var v:=_rest[i]
	var total:=Vector3.ZERO
	for j in 4:
		var w := _weights[i][j]
		if w<=.001:continue
		var n := _joints[i][j]
		if not _bone_mats.has(n):
			var idx := int(_binds.get(n,-1))
			if idx<0:continue
			_bone_mats[n]=_rig.get_bone_global_pose(idx)*_skin.get_bind_pose(n)
		total+=Transform3D(_bone_mats[n])*v*w
	return total

func surface_heights(points: PackedVector3Array, about_y: float) -> PackedFloat32Array:
	var result:=PackedFloat32Array()
	result.resize(points.size())
	result.fill(-INF)
	if points.is_empty() or _faces.is_empty():return result
	var min_x:=INF; var min_z:=INF
	var max_x:=-INF; var max_z:=-INF
	for pt in points:
		min_x=minf(min_x,pt.x);max_x=maxf(max_x,pt.x)
		min_z=minf(min_z,pt.z);max_z=maxf(max_z,pt.z)
	_bone_mats.clear()
	var posed:=PackedVector3Array()
	posed.resize(_rest.size())
	for i in _rest.size():posed[i]=_deformed(i)
	var high:=about_y+.32
	var low:=about_y-.14
	for i in range(0,_faces.size(),3):
		var a:=posed[_faces[i]];var b:=posed[_faces[i+1]];var c:=posed[_faces[i+2]]
		var x0:=minf(a.x,minf(b.x,c.x));var x1:=maxf(a.x,maxf(b.x,c.x))
		var z0:=minf(a.z,minf(b.z,c.z));var z1:=maxf(a.z,maxf(b.z,c.z))
		if x1<min_x or x0>max_x or z1<min_z or z0>max_z:continue
		if minf(a.y,minf(b.y,c.y))>high or maxf(a.y,maxf(b.y,c.y))<low:continue
		for q in points.size():
			var p:=points[q]
			if p.x<x0 or p.x>x1 or p.z<z0 or p.z>z1:continue
			var hit=Geometry3D.segment_intersects_triangle(Vector3(p.x,high,p.z),Vector3(p.x,low,p.z),a,b,c)
			if hit!=null:result[q]=maxf(result[q],hit.y)
	return result
