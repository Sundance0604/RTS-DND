extends RefCounted

const FACE=preload("saft.gdshader")
const IRIS=preload("iris.gdshader")

static func fit_hood(hood:MeshInstance3D)->void:
	if hood.has_meta("saft_fitted"):return
	# Lift the front seam above the brows while retaining the back and collar.
	var arr=hood.mesh.surface_get_arrays(0)
	var vertices=arr[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		var p:Vector3=vertices[i]
		var weight=smoothstep(1.65,1.745,p.y)*(1.-smoothstep(-.135,-.04,p.z))
		p.y+=.024*weight
		p.z+=.016*weight
		if hood.get_parent().get_meta("body","HUM_F")=="HUM_M":
			p=Vector3(p.x*1.13,1.763+(p.y-1.674)*1.16,p.z*1.17-.021)
		vertices[i]=p
	arr[Mesh.ARRAY_VERTEX]=vertices
	var shell=ArrayMesh.new()
	shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	hood.mesh=shell
	hood.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	hood.set_meta("saft_fitted",true)

static func catalog_at(gear,folder:String)->Dictionary:
	var path=gear.directory.path_join(folder+"/catalog.json")
	if not FileAccess.file_exists(path):return {}
	var catalog=JSON.parse_string(FileAccess.get_file_as_string(path))
	return catalog if catalog is Dictionary else {}

static func complete_set(gear,maps:Dictionary,keys:Array,size:int)->bool:
	for key in keys:
		var path=maps.get(key,"")
		if not gear.hd_texture(path):return false
		var file=FileAccess.open(gear.data_path(path),FileAccess.READ)
		if not file:return false
		file.seek(12)
		if file.get_32()<size or file.get_32()<size:return false
	return true

static func collect(gear)->Array:
	var extra=catalog_at(gear,"complexions")
	var skin_keys=["nm","clea","hmvy"]
	if complete_set(gear,extra.get("f7",{}),skin_keys,2048):gear.overlays.f7=extra.f7
	if complete_set(gear,extra.get("dragon",{}),["scales","relief"],4096):gear.overlays.dragon=extra.dragon
	var found=[]
	for row in extra.get("faces",[])+catalog_at(gear,"faces").get("faces",[]):
		if row.body!=gear.rig.get_meta("body","HUM_F"):continue
		var hearts=row.get("family")=="Hearts"
		var required=skin_keys if hearts or row.body=="HUM_M" else ["bm","nm","clea","hmvy","msk"]
		if not FileAccess.file_exists(gear.data_path(row.face)) or not FileAccess.file_exists(gear.data_path(row.skin)):continue
		if complete_set(gear,row.channels,required,2048 if hearts else 1024):found.append(row)
	return found

# Resolve all maps before changing the visible face. The ear surface shares this material.
static func apply_skin(gear,material:ShaderMaterial,row:Dictionary,f7:bool,pattern:int)->bool:
	var maps:Dictionary=row.channels.duplicate()
	if f7:
		if not gear.overlays.has("f7") or row.get("family")!="Hearts":return false
		maps=gear.overlays.f7.duplicate()
	if pattern:
		if not gear.overlays.has("dragon") or pattern<1 or pattern>4:return false
		maps.merge(gear.overlays.dragon)
	var loaded={}
	for key in maps:
		var tex=gear.read_texture(maps[key])
		if not tex:return false
		loaded[key]=tex
	for key in loaded:material.set_shader_parameter(key,loaded[key])
	material.set_shader_parameter("pattern",pattern)
	material.set_shader_parameter("has_mask",maps.has("msk"))
	material.set_shader_parameter("has_base",maps.has("bm"))
	return true

static func build(gear,row:Dictionary)->MeshInstance3D:
	var rig:Skeleton3D=gear.rig
	var base=gear.read_mesh(row.face)
	var file=FileAccess.open(gear.data_path(row.skin),FileAccess.READ)
	if not base or not file or file.get_32()!=base.get_surface_count():return null
	var material=ShaderMaterial.new()
	material.shader=FACE
	var male=row.body=="HUM_M"
	material.set_shader_parameter("male",male)
	if not apply_skin(gear,material,row,false,0):return null
	var eyes=ShaderMaterial.new()
	eyes.shader=IRIS
	var mouth=StandardMaterial3D.new()
	mouth.albedo_color=Color("34191b")
	var binding=PackedInt32Array()
	var head=rig.find_bone("Head_M")
	if head<0:return null
	# Keep neck and shoulder weights. Facial expression bones stay at rest
	# relative to the animated head until a facial rig is present.
	for bone in row.rig:
		var joint=rig.find_bone(bone)
		binding.append(joint if joint>=0 else head)
	var mesh=ArrayMesh.new()
	for i in base.get_surface_count():
		var label=file.get_pascal_string()
		var n=file.get_32()
		if n!=base.surface_get_array_len(i) or file.get_position()+32*n>file.get_length():return null
		var bones=file.get_buffer(16*n).to_int32_array()
		for j in bones.size():
			if bones[j]<0 or bones[j]>=binding.size():return null
			bones[j]=binding[bones[j]]
		var arr=base.surface_get_arrays(i)
		if male:
			# Align the HFL_M head pivot to HUM_M while easing the neck toward the collar.
			var verts=arr[0]
			var pivot=rig.get_bone_global_rest(head).origin
			for j in verts.size():
				var p:Vector3=verts[j]
				var neck=1.-smoothstep(1.045,1.143,p.y)
				p=pivot+(p-Vector3(0,1.180262,-.014189))*Vector3(1.,.99,.98)
				p.z+=neck*.013
				verts[j]=p
			arr[0]=verts
		arr[Mesh.ARRAY_BONES]=bones
		arr[Mesh.ARRAY_WEIGHTS]=file.get_buffer(16*n).to_float32_array()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		mesh.surface_set_material(i,eyes if "_Eyes_" in label else (mouth if "_Mouth_" in label else material))
	var piece=MeshInstance3D.new()
	piece.name=row.get("family","SAFT")+"_"+row.name
	piece.mesh=mesh
	piece.skin=rig.get_node("liner").skin
	piece.skeleton=NodePath("..")
	piece.extra_cull_margin=2.
	fit_hood(rig.get_node("hood"))
	return piece
