extends RefCounted

const FABRIC=preload("outfit.gdshader")
const BODY=preload("body_skin.gdshader")
const DETAIL=preload("armor_detail.gdshader")
const FINISHES=["metal","leather","fabric","trim","mail"]
const ORIGINAL=["ElfPally","ElfPallyArms","ElfPallyLegs"]
var source=preload("equipment.gd").new()
var images=preload("equipment.gd").new()
var packs=preload("equipment.gd").new()
var mappings={}
var resources={}
var preview_sets=false
var allowed_preview: Array=[]
var candidates=0
var rig:Skeleton3D
var sets=[]
var remap=PackedInt32Array()
var current:MeshInstance3D
var fabrics=[]
var selected=0
var dye=Color("627fa0")
var trim=Color("eeb461")
var leather=Color("8d5747")
var plain=false
var show_skirt=false
var base_liner:Mesh
var fitted_liner:Mesh
var armor_liner:Mesh
var foot_armor:MeshInstance3D
var body_material:ShaderMaterial
var base_layer=false

func setup(s:Skeleton3D,load_body:=true)->bool:
	rig=s
	base_liner=rig.get_node("liner").mesh
	if load_body and rig.get_meta("body","HUM_F")=="HUM_F":prepare_body()
	var manifest=packs.directory.path_join("catalog.json")
	if FileAccess.file_exists(manifest):
		var rows=JSON.parse_string(FileAccess.get_file_as_string(manifest))
		if rows is Array:
			for row in rows:
				if row.get("slot")!="outfit":continue
				if row.get("body","HUM_F")!=rig.get_meta("body","HUM_F"):continue
				candidates+=1
				if not row.maps.all(packs.has_maps):continue
				var binding=PackedInt32Array()
				for bone in row.rig:binding.append(rig.find_bone(bone))
				if binding.has(-1) or binding.size()!=rig.get_bone_count():continue
				row.binding=binding
				sets.append(row)
	if rig.get_meta("body","HUM_F")=="HUM_F":load_loose_sets()
	return not sets.is_empty() or body_material!=null

func prepare_body()->void:
	var data=packs.Faces.catalog_at(packs,"complexions").get("female_body",{})
	var keys=["clea","hmvy","nm"]
	if not packs.Faces.complete_set(packs,data,keys,4096):return
	var mat=ShaderMaterial.new()
	mat.shader=BODY
	for key in keys:
		var tex=packs.read_texture(data[key])
		if not tex or tex.get_width()!=4096 or tex.get_height()!=4096:return
		mat.set_shader_parameter(key,tex)
	# Store a second, continuous coordinate set without touching the baked
	# PackedScene or the 82 bone indices, weights and primary UVs.
	var arr=base_liner.surface_get_arrays(0)
	var binding=PackedVector2Array()
	for v in arr[Mesh.ARRAY_VERTEX]:binding.append(Vector2(v.x,v.y))
	arr[Mesh.ARRAY_TEX_UV2]=binding
	var body=ArrayMesh.new()
	body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	base_liner=body
	body_material=mat
	rig.get_node("liner").mesh=body
	rig.get_node("liner").material_override=mat

func load_loose_sets()->void:
	var folder=ProjectSettings.globalize_path("res://../../.local/motion/armor/").simplify_path()
	var path=folder.path_join("outfits.json")
	if not FileAccess.file_exists(path):return
	var catalog=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not catalog is Dictionary or not catalog.has("sets"):return
	if not str(catalog.id).is_valid_hex_number(false):return
	source.directory=folder.path_join(catalog.id)
	for bone in catalog.rig:
		var idx=rig.find_bone(bone)
		if idx<0:return
		remap.append(idx)
	if remap.size()!=rig.get_bone_count():return
	images.directory=ProjectSettings.globalize_path("res://../../.local/warrior-inbox/Textures/").simplify_path()
	var library=ProjectSettings.globalize_path("res://../../.local/motion/materials").simplify_path()
	var manifest=library.path_join("catalog.json")
	if preview_sets and FileAccess.file_exists(manifest):
		var data=JSON.parse_string(FileAccess.get_file_as_string(manifest))
		if data is Dictionary and data.get("version")==1 and data.get("armor")==catalog.id and str(data.get("id","")).is_valid_hex_number(false) and data.get("surfaces") is Dictionary:
			resources=data.surfaces
			images.directory=library.path_join(data.id)
	candidates+=catalog.sets.size()
	for row in catalog.sets:
		if not allowed_preview.is_empty() and row.name not in allowed_preview:continue
		if not row.parts.all(part_ready):continue
		row.preview=false
		for part in row.parts:
			if mappings[part].any(func(rec):return rec.mode=="preview"):row.preview=true
		sets.append(row)

# Look up texture sets by the actual GR2 surface name. A multi-material
# mesh cannot be filled with one unrelated texture without breaking its UVs.
func part_ready(part:String)->bool:
	if mappings.has(part):return not mappings[part].is_empty()
	mappings[part]=[]
	var skin=FileAccess.open(source.data_path(part+".skinbin"),FileAccess.READ)
	if not skin:return false
	var surfaces=skin.get_32()
	if surfaces<1 or surfaces>128:return false
	var result=[]
	for i in surfaces:
		var stem=skin.get_pascal_string().trim_suffix("_Mesh")
		var n=skin.get_32()
		if n<3 or skin.get_position()+n*32>skin.get_length():return false
		skin.seek(skin.get_position()+n*32)
		var rec=resources.get(stem,{})
		if resources.is_empty():
			rec={"mode":"dds","maps":{"bm":stem+"_BM.dds","nm":stem+"_NM.dds","pm":stem+"_PM.dds"}}
		if rec.get("mode")=="liner":
			if stem.begins_with("HUM_F_ARM_"):return false
		elif rec.get("mode") not in ["dds","virtual","preview"] or not images.has_maps(rec.get("maps",{})):
			return false
		result.append(rec)
	mappings[part]=result
	return true

func add_part(target:ArrayMesh,part:String,kind:String,materials:Array,pack:Dictionary={})->bool:
	var bundled=not pack.is_empty()
	var reader=packs if bundled else source
	var image_reader=packs if bundled else images
	var binding=pack.binding if bundled else remap
	var maps=pack.maps if bundled else mappings[part]
	var mesh=reader.read_mesh(pack.mesh if bundled else part+".meshbin")
	var skin=FileAccess.open(reader.data_path(pack.skin if bundled else part+".skinbin"),FileAccess.READ)
	if not mesh or not skin or skin.get_32()!=mesh.get_surface_count():return false
	if maps.size()!=mesh.get_surface_count():return false
	var details:FileAccess
	if not bundled and maps.any(func(m):return m.mode=="preview"):
		details=FileAccess.open(images.data_path(part+".detail"),FileAccess.READ)
		if not details or details.get_32()!=maps.size():return false
	for i in mesh.get_surface_count():
		var label=skin.get_pascal_string().to_lower()
		var n=skin.get_32()
		if n!=mesh.surface_get_array_len(i) or skin.get_position()+n*32>skin.get_length():return false
		var record:Dictionary={"maps":maps[i],"mode":"dds"} if bundled else maps[i]
		var attributes:PackedColorArray
		if details:
			if details.get_32()!=n or details.get_position()+n*16>details.get_length():return false
			if record.mode=="preview":attributes=details.get_buffer(n*16).to_color_array()
			else:details.seek(details.get_position()+n*16)
		if record.mode=="liner":
			skin.seek(skin.get_position()+n*32)
			continue
		var indices=skin.get_buffer(n*16).to_int32_array()
		for j in indices.size():
			if indices[j]<0 or indices[j]>=binding.size():return false
			indices[j]=binding[indices[j]]
		var arr=mesh.surface_get_arrays(i)
		if details and record.mode=="preview":arr[Mesh.ARRAY_COLOR]=attributes
		arr[Mesh.ARRAY_BONES]=indices
		arr[Mesh.ARRAY_WEIGHTS]=skin.get_buffer(n*16).to_float32_array()
		target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		var mat=ShaderMaterial.new()
		mat.shader=DETAIL if record.mode=="preview" else FABRIC
		if record.mode=="preview":
			mat.set_shader_parameter("finish",FINISHES.find(record.kind))
		for key in record.maps:
			var image=image_reader.read_texture(record.maps[key])
			if not image:return false
			mat.set_shader_parameter(key,image)
		if record.mode!="preview":mat.set_shader_parameter("masked",record.maps.has("msk"))
		var material_kind=kind
		if "skirt" in label or "tabard" in label or "cloth" in label:material_kind="fabric"
		var lower="pants" in label or "boots" in label or "footwear" in label
		if "belt" in label or lower:material_kind="leather"
		var ornament="trim" in label or "decor" in label or "buckle" in label
		if ornament:material_kind="trim"
		if record.mode=="preview":material_kind=record.kind
		target.surface_set_material(target.get_surface_count()-1,mat)
		materials.append([mat,material_kind,"skirt" in label or part.ends_with("_Skirt")])
	return true

func fit_layers(key:String)->void:
	# The BCB underlayer is fuller than the HUM_F body used by these shells.
	# Alter only a local copy in bind space and retain the original skin weights.
	var elemental=key.begins_with("Myrmidon_") and rig.get_meta("body","HUM_F")=="HUM_F"
	if elemental and not fitted_liner:
		var arr=base_liner.surface_get_arrays(0)
		var verts=arr[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			var p:Vector3=verts[i]
			var torso=smoothstep(1.13,1.29,p.y)*(1.-smoothstep(1.41,1.5,p.y))
			torso*=1.-smoothstep(.13,.21,absf(p.x))
			if p.z<0.:p.z*=1.-.33*torso
			if p.y<1.15:
				var hips=smoothstep(.6,.86,p.y)*(1.-smoothstep(.95,1.15,p.y))
				p.x=lerpf(p.x,signf(p.x)*.085,.22*hips)
				p.z*=1.-.22*hips
			verts[i]=p
		arr[Mesh.ARRAY_VERTEX]=verts
		fitted_liner=ArrayMesh.new()
		fitted_liner.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var tailored=preview_sets and not key.is_empty() and not key.begins_with("Myrmidon_")
	if tailored and not armor_liner:
		var arr=base_liner.surface_get_arrays(0)
		var points=arr[Mesh.ARRAY_VERTEX]
		var normals=arr[Mesh.ARRAY_NORMAL]
		for i in points.size():
			var v:Vector3=points[i]
			var slope=1.-smoothstep(1.42,1.53,v.y)
			var sleeve=smoothstep(.165,.29,absf(v.x))
			var inset=maxf(.005*slope,.009*sleeve)*(1.-smoothstep(.48,.553,absf(v.x)))
			inset*=smoothstep(.08,.16,v.y)
			points[i]=v-normals[i]*inset
		arr[Mesh.ARRAY_VERTEX]=points
		armor_liner=ArrayMesh.new()
		armor_liner.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	rig.get_node("liner").mesh=fitted_liner if elemental else (armor_liner if tailored else base_liner)
	var add_feet=key in ["Myrmidon_AIR","Myrmidon_WATER"]
	if add_feet and not foot_armor:
		# Greaves end at the ankles. Reuse the original textured sabatons only.
		var legs=rig.get_node("ElfPallyLegs")
		var arr=legs.mesh.surface_get_arrays(0)
		var finish=legs.material_override
		if rig.get_meta("body","HUM_F")=="HUM_M":
			var boots=ArrayMesh.new()
			for row in sets:
				if row.name=="Myrmidon_FIRE" and add_part(boots,row.name,"metal",[],row):
					if boots.get_surface_count()!=3:return
					arr=boots.surface_get_arrays(2)
					finish=boots.surface_get_material(2)
					break
			if not boots.get_surface_count():return
		var indices=arr[Mesh.ARRAY_INDEX]
		var verts=arr[Mesh.ARRAY_VERTEX]
		var feet=PackedInt32Array()
		for j in range(0,indices.size(),3):
			if (verts[indices[j]].y+verts[indices[j+1]].y+verts[indices[j+2]].y)/3.<.14:
				feet.append_array(indices.slice(j,j+3))
		arr[Mesh.ARRAY_INDEX]=feet
		foot_armor=MeshInstance3D.new()
		foot_armor.name="Sabatons"
		foot_armor.mesh=ArrayMesh.new()
		foot_armor.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		foot_armor.material_override=finish
		foot_armor.skin=legs.skin
		foot_armor.skeleton=NodePath("..")
		foot_armor.extra_cull_margin=2.
		rig.add_child(foot_armor)
	if foot_armor:foot_armor.visible=add_feet

func equip(index:int)->bool:
	var underwear=body_material!=null and index==sets.size()+1
	if underwear:index=0
	if index<0 or index>sets.size():return false
	if index==0 and rig.get_meta("body","HUM_F")=="HUM_M":return false
	var next_mesh=ArrayMesh.new()
	var materials=[]
	if index:
		var row=sets[index-1]
		if row.has("mesh"):
			if not add_part(next_mesh,row.name,"metal",materials,row):return false
		else:
			for part in row.parts:
				if not add_part(next_mesh,part,row.kind,materials):return false
		if not next_mesh.get_surface_count():return false
	if current:current.free()
	fit_layers(sets[index-1].name if index else "")
	for original in ORIGINAL:rig.get_node(original).visible=index==0 and not underwear
	base_layer=underwear
	if body_material:body_material.set_shader_parameter("base_layer",base_layer)
	if index:
		current=MeshInstance3D.new()
		current.name="FittedArmor"
		current.mesh=next_mesh
		current.skin=rig.get_node("ElfPally").skin
		current.skeleton=NodePath("..")
		current.extra_cull_margin=2.
		rig.add_child(current)
	else:
		current=null
	fabrics=materials
	if index and sets[index-1].has("parts"):show_skirt=true
	toggle_skirt(show_skirt)
	selected=index
	tint(dye,trim,leather,plain)
	return true

func toggle_skirt(value:bool)->void:
	show_skirt=value
	for pair in fabrics:
		pair[0].set_shader_parameter("hidden_skirt",pair[2] and not show_skirt)

func tint(primary:Color,edge:Color,hide:Color,untextured:bool)->void:
	dye=primary
	trim=edge
	leather=hide
	plain=untextured
	if foot_armor and rig.get_meta("body","HUM_F")=="HUM_M":
		foot_armor.material_override.set_shader_parameter("plain",plain)
		foot_armor.material_override.set_shader_parameter("dye",dye)
		foot_armor.material_override.set_shader_parameter("trim",trim)
		foot_armor.material_override.set_shader_parameter("leather",leather)
	for pair in fabrics:
		var color=hide if pair[1]=="leather" else primary
		if pair[1]=="trim":color=edge
		pair[0].set_shader_parameter("dye",color)
		pair[0].set_shader_parameter("trim",edge)
		pair[0].set_shader_parameter("leather",hide)
		pair[0].set_shader_parameter("plain",untextured)
