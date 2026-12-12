extends MeshInstance3D
## Small soft contact patch, not a substitute for a cast shadow. Both feet drive
## one transparent draw and height fades out the swinging foot. The center ray
## rejects stairs, tall furniture, genuinely wet floors and unsupported edges.
const MATERIAL := preload("res://shaders/sole_occlusion.gdshader")
var rig: Skeleton3D
var feet: Array[int] = []
var actor: CharacterBody3D
var patch := ShaderMaterial.new()
var floor_ray := PhysicsRayQueryParameters3D.new()

func bind(body: CharacterBody3D, skeleton: Skeleton3D) -> void:
	name = "SoleOcclusion"
	actor = body
	rig = skeleton
	for side in ["L", "R"]:
		feet.append(skeleton.find_bone("J_Bip_" + side + "_Foot"))
	if feet.has(-1):
		queue_free()
		return
	top_level = true
	process_priority = 60
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * 1.8
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	patch.shader = MATERIAL
	material_override = patch
	floor_ray.collision_mask = 1
	hide()

func _physics_process(_dt: float) -> void:
	if not is_instance_valid(actor) or not is_instance_valid(rig) or actor.get("is_dead") \
		or actor.get("current_surface") == "water" or not actor.is_visible_in_tree():
		hide()
		return
	var root_point := actor.global_position
	floor_ray.from = root_point + Vector3.UP * .18
	floor_ray.to = root_point - Vector3.UP * .14
	var hit := get_world_3d().direct_space_state.intersect_ray(floor_ray)
	if hit.is_empty() or hit.normal.y < .995 or not (hit.collider.name in ["FloorWalkableCol","LobbyFloor","PlazaSidewalk","StreetAsphalt"]):
		hide()
		return
	global_position = hit.position + Vector3.UP * .004
	show()

func _process(_dt: float) -> void:
	if not visible or not is_instance_valid(rig):
		return
	for i in 2:
		var pose := rig.global_transform * rig.get_bone_global_pose(feet[i])
		var shoe := pose.origin + pose.basis.z.normalized() * .045 - global_position
		var weight := 1.0 - smoothstep(.085,.255,shoe.y)
		patch.set_shader_parameter(&"left_sole" if i==0 else &"right_sole",Vector3(shoe.x,shoe.z,weight))
	var front := rig.global_basis.z.normalized()
	patch.set_shader_parameter(&"forward_xz", Vector2(front.x,front.z).normalized())
