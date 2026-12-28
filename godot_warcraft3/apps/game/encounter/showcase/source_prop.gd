extends RefCounted
## Decode one validated LOD0 surface from the local reader's in-memory buffer.
static func surface(data:PackedByteArray)->ArrayMesh:
	if data.size()<12 or data.decode_u32(0)!=1: return null
	var n:=data.decode_u32(4)
	var end:=8+n*48
	if n<3 or n>2000000 or data.size()<end+4: return null
	var count:=data.decode_u32(end)
	if count<3 or count%3 or end+4+count*4!=data.size(): return null
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=data.slice(8,8+12*n).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL]=data.slice(8+12*n,8+24*n).to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV]=data.slice(8+24*n,8+32*n).to_vector2_array()
	arrays[Mesh.ARRAY_TANGENT]=data.slice(8+32*n,end).to_float32_array()
	var indices:=data.slice(end+4).to_int32_array()
	for i in indices:
		if i<0 or i>=n: return null
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func texture(path:String)->ImageTexture:
	if not FileAccess.file_exists(path): return null
	var image:=Image.new()
	if image.load_dds_from_buffer(FileAccess.get_file_as_bytes(path))!=OK: return null
	if mini(image.get_width(),image.get_height())<1024: return null
	if not image.has_mipmaps():
		if image.is_compressed() and image.decompress()!=OK: return null
		if image.generate_mipmaps()!=OK: return null
	return ImageTexture.create_from_image(image)

static func mount(parent:Node3D,prop:Dictionary)->int:
	var mesh:=surface(Marshalls.base64_to_raw(prop.mesh))
	if not mesh: return 0
	var mat:=StandardMaterial3D.new()
	mat.albedo_texture=texture(prop.maps.albedo)
	mat.normal_texture=texture(prop.maps.normal)
	var pm:=texture(prop.maps.physical)
	if not mat.albedo_texture or not mat.normal_texture or not pm: return 0
	mat.normal_enabled=true
	mat.metallic=1.
	mat.metallic_texture=pm
	mat.metallic_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness_texture=pm
	mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.ao_enabled=true
	mat.ao_texture=pm
	mat.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mesh.surface_set_material(0,mat)
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=mesh
	batch.instance_count=prop.placements.size()
	for i in batch.instance_count:
		var item:Dictionary=prop.placements[i]
		var p:=Vector3(item.p[0],item.p[1],item.p[2])
		var q:=Quaternion(item.q[0],item.q[1],item.q[2],item.q[3])
		if not p.is_finite() or not q.is_normalized() or item.s<=0: return 0
		batch.set_instance_transform(i,Transform3D(Basis(q).scaled(Vector3.ONE*item.s),p))
	var node:=MultiMeshInstance3D.new()
	node.multimesh=batch
	node.name=prop.name
	parent.add_child(node)
	return batch.instance_count
