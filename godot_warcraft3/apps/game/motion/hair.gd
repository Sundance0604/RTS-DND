extends RefCounted

const MATERIAL=preload("hair.gdshader")

static func build(gear)->MeshInstance3D:
	var data=gear.Faces.catalog_at(gear,"hair")
	var rig:Skeleton3D=gear.rig
	if not data.get("rig") is Array or data.rig.size()!=rig.get_bone_count():return null
	for i in data.rig.size():
		if rig.get_bone_name(i)!=data.rig[i]:return null
	var file=FileAccess.open(gear.data_path(data.get("cards","")),FileAccess.READ)
	if not file:return null
	var n=file.get_32()
	if n<3 or file.get_length()!=4+56*n:return null
	var src=gear.read_mesh(data.get("mesh",""))
	if not src or src.get_surface_count()!=1 or src.surface_get_array_len(0)!=n:return null
	var arr=src.surface_get_arrays(0)
	arr[Mesh.ARRAY_TEX_UV2]=file.get_buffer(8*n).to_vector2_array()
	arr[Mesh.ARRAY_COLOR]=file.get_buffer(16*n).to_color_array()
	arr[Mesh.ARRAY_BONES]=file.get_buffer(16*n).to_int32_array()
	arr[Mesh.ARRAY_WEIGHTS]=file.get_buffer(16*n).to_float32_array()
	var mat=ShaderMaterial.new()
	mat.shader=MATERIAL
	mat.set_shader_parameter("has_atlas",false)
	# An optional user-supplied ID/depth/root/opacity atlas keeps the mesh UVs.
	var path=ProjectSettings.globalize_path("res://../../.local/warrior-inbox/Hair/HAIR_Straight_Long_A_MSKA.DDS").simplify_path()
	if FileAccess.file_exists(path):
		var image=Image.new()
		if image.load_dds_from_buffer(FileAccess.get_file_as_bytes(path))==OK and mini(image.get_width(),image.get_height())>=2048:
			if not image.has_mipmaps():
				if image.is_compressed():image.decompress()
				image.generate_mipmaps()
			mat.set_shader_parameter("atlas",ImageTexture.create_from_image(image))
			mat.set_shader_parameter("has_atlas",true)
	var hair=MeshInstance3D.new()
	hair.name="SGT_LongHair"
	hair.mesh=ArrayMesh.new()
	hair.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	hair.material_override=mat
	hair.skin=rig.get_node("liner").skin
	hair.skeleton=NodePath("..")
	hair.extra_cull_margin=1.0
	rig.add_child(hair)
	return hair
