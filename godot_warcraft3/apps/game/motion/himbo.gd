extends RefCounted
const Moves=preload("moves.gd")
const PATH="res://../../.local/motion/equipment/himbo/body.json"

static func prepare(actor:Node3D,reader,bake_basic:=true)->bool:
	var rig:Skeleton3D=actor.get_node("Skeleton3D")
	var data=JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(PATH).simplify_path()))
	if not data is Dictionary or not data.has("rest"):return false
	var mesh=reader.read_mesh(data.mesh)
	var skin=FileAccess.open(reader.data_path(data.skin),FileAccess.READ)
	if not mesh or not skin or skin.get_32()!=1:return false
	skin.get_pascal_string()
	var arr=mesh.surface_get_arrays(0)
	var n=skin.get_32()
	if arr[0].size()!=n:return false
	var mapping=PackedInt32Array()
	for bone in data.rig:
		var joint=rig.find_bone(bone)
		if joint<0:return false
		mapping.append(joint)
	var ids=skin.get_buffer(n*16).to_int32_array()
	for i in ids.size():ids[i]=mapping[ids[i]]
	arr[Mesh.ARRAY_BONES]=ids
	arr[Mesh.ARRAY_WEIGHTS]=skin.get_buffer(n*16).to_float32_array()
	# Opaque tailored undersuit inside the standard HUM_M armor shells.
	var v=arr[0]
	for j in v.size():
		var p:Vector3=v[j]
		if p.y<.98:
			p.x=lerpf(p.x,signf(p.x)*.105,.19)
			p.z*=.79
		elif absf(p.x)<.255:
			var taper=1.-smoothstep(1.48,1.665,p.y)
			p.x*=1.-.13*taper
			p.z*=1.-.20*taper
		v[j]=p
	arr[0]=v
	var cloth=ArrayMesh.new()
	cloth.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	rig.get_node("liner").mesh=cloth
	rig.set_meta("body","HUM_M")
	# Preserve Godot bone indices. Import the male global bind transforms by name.
	for i in rig.get_bone_count():
		var name=rig.get_bone_name(i)
		if not data.rest.has(name):return false
		var m=data.rest[name]
		var pose=Transform3D(Vector3(m[0],m[1],m[2]),Vector3(m[4],m[5],m[6]),Vector3(m[8],m[9],m[10]),Vector3(m[12],m[13],m[14])).affine_inverse()
		var parent=rig.get_bone_parent(i)
		if parent>=0:pose=rig.get_bone_global_rest(parent).affine_inverse()*pose
		rig.set_bone_rest(i,pose.orthonormalized())
		rig.reset_bone_pose(i)
	var binding=rig.create_skin_from_rest_transforms()
	for part in rig.get_children():
		if part is MeshInstance3D:
			part.skin=binding
			if part.name.begins_with("ElfPally"):part.visible=false
	var moves=Moves.new()
	moves.setup(rig)
	# A high cloth collar closes the seam between HFL_M neck and HUM_M suit.
	var collar=BoneAttachment3D.new()
	collar.name="Collar"
	rig.add_child(collar)
	collar.bone_name="Neck_M"
	for i in 4:
		var fold=MeshInstance3D.new()
		var cloth_ring=TorusMesh.new()
		cloth_ring.inner_radius=.064+.003*i
		cloth_ring.outer_radius=.099+.004*i
		cloth_ring.rings=72
		cloth_ring.ring_segments=14
		fold.mesh=cloth_ring
		fold.material_override=rig.get_node("hood").material_override
		var basis=Basis(Vector3.BACK,.09 if i%2 else -.08).scaled(Vector3(1,.85,1.05))
		fold.transform=moves.rest.Neck_M.affine_inverse()*Transform3D(basis,Vector3(0,1.657-.018*i,.006))
		collar.add_child(fold)
	rig.get_node("SwordMount/Sword").transform=moves.socket("_R")
	rig.get_node("ShieldMount/Shield").transform=moves.socket("_L")
	rig.get_node("MaskMount/Mask").transform=moves.rest.Head_M.affine_inverse()*Transform3D(Basis.IDENTITY,Vector3(0,1.688,-.025))
	if not bake_basic:return true
	var library=AnimationLibrary.new()
	for i in Moves.NAMES.size():library.add_animation(Moves.NAMES[i],moves.bake(i))
	var player=actor.get_node("AnimationPlayer")
	player.remove_animation_library("")
	player.add_animation_library("",library)
	return true
