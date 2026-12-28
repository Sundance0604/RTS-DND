extends SceneTree
# Imports only the local offline build. No animation or mesh data in the repository.
const Moves=preload("moves.gd")
const Kit=preload("kit.gd")
const FINISH=preload("armor.gdshader")
const LINING=preload("lining.gdshader")
var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()
var rig=Skeleton3D.new()
var file:FileAccess
var skin:Skin
var ok=true
var unit=Node3D.new()
var moves=Moves.new()

func _initialize()->void:
	call_deferred("build")

func build()->void:
	file=FileAccess.open(dir.path_join("elfpally.bin"),FileAccess.READ)
	if file==null:
		printerr("Run Build-Motion.ps1 to prepare the local mesh data.")
		quit(1)
		return
	unit.name="Warrior"
	rig.name="Skeleton3D"
	unit.add_child(rig)
	root.add_child(unit)
	var n=file.get_32()
	if n!=82:
		quit(1)
		return
	for i in n:
		var key=file.get_pascal_string()
		var parent=file.get_32()
		var m=file.get_buffer(64).to_float32_array()
		var inv=Transform3D(Vector3(m[0],m[1],m[2]),Vector3(m[4],m[5],m[6]),Vector3(m[8],m[9],m[10]),Vector3(m[12],m[13],m[14]))
		var rest=inv.affine_inverse()
		rig.add_bone(key)
		if parent<i:
			rig.set_bone_parent(i,parent)
			rest=rig.get_bone_global_rest(parent).affine_inverse()*rest
		rig.set_bone_rest(i,rest.orthonormalized())
		rig.reset_bone_pose(i)
	skin=rig.create_skin_from_rest_transforms()
	for i in file.get_32(): read_piece()
	file.close()
	moves.setup(rig)
	Kit.dress(rig,moves)
	var player=AnimationPlayer.new()
	player.name="AnimationPlayer"
	unit.add_child(player)
	var library=AnimationLibrary.new()
	for i in Moves.NAMES.size():
		var anim=moves.bake(i)
		library.add_animation(Moves.NAMES[i],anim)
		print(anim.resource_name,"  ",anim.length," s  ",anim.get_track_count()," tracks")
	if not ok:
		quit(1)
		return
	save(library,"combat.res")
	player.add_animation_library("",library)
	for child in unit.find_children("*","",true,false):
		child.owner=unit
	var scene=PackedScene.new()
	if scene.pack(unit)!=OK: ok=false
	save(scene,"warrior.scn")
	print("Motion build: ",rig.get_bone_count()," bones. Output: ",dir)
	quit(0 if ok else 1)

func save(resource:Resource,filename:String)->void:
	if ResourceSaver.save(resource,dir.path_join(filename),ResourceSaver.FLAG_COMPRESS)!=OK:
		ok=false
		printerr("Save failed: ",filename)

func read_piece()->void:
	var part=file.get_pascal_string()
	var n=file.get_32()
	var verts=file.get_buffer(n*12).to_vector3_array()
	var normals=file.get_buffer(n*12).to_vector3_array()
	var uvs=file.get_buffer(n*8).to_vector2_array()
	var color_values=file.get_buffer(n*16).to_float32_array()
	var tangents=file.get_buffer(n*16).to_float32_array()
	var colors=PackedColorArray()
	colors.resize(n)
	for i in n:
		var k=4*i
		colors[i]=Color(color_values[k],color_values[k+1],color_values[k+2],color_values[k+3])
	var bones=file.get_buffer(n*16).to_int32_array()
	var weights=file.get_buffer(n*16).to_float32_array()
	var indices=file.get_buffer(file.get_32()*4).to_int32_array()
	var visible_tris=PackedInt32Array()
	for i in range(0,indices.size(),3):
		var a=indices[i]
		var b=indices[i+1]
		var c=indices[i+2]
		var reverse=(verts[b]-verts[a]).cross(verts[c]-verts[a]).dot(normals[a])>0.
		visible_tris.append(a)
		visible_tris.append(c if reverse else b)
		visible_tris.append(b if reverse else c)
	if part=="liner":
		# Keep a dark, close-fitting underlayer inside the armour.
		for i in n:
			var p=verts[i]
			if p.y<.98:
				p.x=lerpf(p.x,signf(p.x)*.1,.11)
				p.z*=.84
			elif absf(p.x)<.235:
				p*=Vector3(.94,1,.88)
			verts[i]=p
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=verts
	arr[Mesh.ARRAY_NORMAL]=normals
	arr[Mesh.ARRAY_TEX_UV]=uvs
	arr[Mesh.ARRAY_COLOR]=colors
	arr[Mesh.ARRAY_TANGENT]=tangents
	arr[Mesh.ARRAY_BONES]=bones
	arr[Mesh.ARRAY_WEIGHTS]=weights
	arr[Mesh.ARRAY_INDEX]=visible_tris
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var view=MeshInstance3D.new()
	view.name=part
	view.mesh=mesh
	view.skin=skin
	view.skeleton=NodePath("..")
	view.extra_cull_margin=2.
	var mat=ShaderMaterial.new()
	if part.begins_with("ElfPally"):
		mat.shader=FINISH
		for suffix in ["BM","NM","PM","MSK"]:
			var key=part+"_"+suffix
			var path=dir.path_join("ElfPally/"+key+".dds")
			var im=Image.new()
			if im.load_dds_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:
				printerr("Cannot load ",path)
				ok=false
				return
			var tex=ImageTexture.create_from_image(im)
			tex.resource_name=key
			mat.set_shader_parameter(suffix.to_lower(),tex)
	else:
		mat.shader=LINING
		mat.set_shader_parameter("fabric",Color("273e58") if part=="hood" else Color("1c212c"))
	view.material_override=mat
	rig.add_child(view)