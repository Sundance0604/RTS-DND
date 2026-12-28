extends RefCounted
# Rigid attachments share the character's existing sockets. Decode only the active set.
const METAL=preload("equipment.gdshader")
const Faces=preload("saft.gd")
const SLOTS={"helmet":"Mask","weapon":"Sword","shield":"Shield"}
const DEFAULTS={"head":"","helmet":"","weapon":"EW_Blade_And_NV","shield":"WPN_HUM_Shield_Bodies_Bronze"}
const MIN_SIZE=1024
enum { SHIELD, DUAL, HEAVY, STAFF, BOW }
const MODES=["剑与盾","双持匕首","双手战斧","单持法杖","长弓"]
const PRESETS=[DEFAULTS,{"weapon":"EW_Daggers_Sting","shield":"EW_Daggers_Gam"},{"weapon":"DWA_II"},{"weapon":"EW_Wands_Squid"},{"weapon":"BG3_Longbow_A_1","arrow":"BG3_Arrow_Normal"}]
var mode:=SHIELD
var axe_grip:Node3D
const AXE_OFFSET=.12
var weapons=[]
var shields=[]
var arrows=[]
const ELEMENTS={"Myrmidon_AIR":"风元素","Myrmidon_FIRE":"火元素","Myrmidon_WATER":"水元素"}
const LABELS={"blade":"精灵刀","dagger":"短刃","axe":"战斧","wand":"法杖","head":"头盔","shield":"盾牌","bow":"长弓","arrow":"箭矢"}
var directory=ProjectSettings.globalize_path("res://../../.local/motion/equipment/").simplify_path()
var rig:Skeleton3D
var choices={"head":[],"helmet":[{"slot":"helmet","empty":true}],"weapon":[],"shield":[{"empty":true}],"arrow":[]}
var quality={}
var overlays={}
var active={}
var preview_hair_enabled:=false
var hair:MeshInstance3D
var textures={}
# Optional per-encounter cache shared by the mounted pieces. Studio uses full resolution.
var encounter_textures:Dictionary
var combat := false
var geometry={}
var steel=Color("6c819b")
var accent=Color("edb76e")

func setup(s:Skeleton3D)->bool:
	rig=s
	if not rig.has_node("BowDraw"):
		var marker=Node3D.new()
		marker.name="BowDraw"
		rig.add_child(marker)
	var hand=rig.get_node_or_null("SwordMount/Sword")
	if hand:
		axe_grip=hand.get_node_or_null("AxeGrip")
		if not axe_grip:
			axe_grip=Node3D.new()
			axe_grip.name="AxeGrip"
			hand.add_child(axe_grip)
	var file=directory.path_join("catalog.json")
	choices.head=Faces.collect(self)
	if not FileAccess.file_exists(file):return not choices.head.is_empty()
	var rows=JSON.parse_string(FileAccess.get_file_as_string(file))
	if not rows is Array:return false
	var accepted=choices.head.size()
	for row in rows:
		if not row is Dictionary or not LABELS.has(row.get("slot")):continue
		var usable=row.maps.all(has_maps)
		if row.slot in ["bow","arrow"]:usable=has_bow_maps(row.maps)
		if row.maps.is_empty() or not usable:continue
		if row.has("body") and row.body!=rig.get_meta("body","HUM_F"):continue
		# Old equipment catalogs label rigid helmets "head". Skinned faces stay on the rig.
		var slot="helmet" if row.slot=="head" else ("arrow" if row.slot=="arrow" else (row.slot if row.slot in SLOTS else "weapon"))
		choices[slot].append(row)
		accepted+=1
	weapons=choices.weapon
	shields=choices.shield
	arrows=choices.arrow
	return accepted>0

func options(kind:int)->Array:
	match kind:
		DUAL:return weapons.filter(func(r):return r.slot=="dagger" and r.name.begins_with("EW_Daggers_"))
		HEAVY:return weapons.filter(func(r):return r.slot=="axe")
		STAFF:return weapons.filter(func(r):return r.slot=="wand")
		BOW:return weapons.filter(func(r):return r.slot=="bow")
		SHIELD:return weapons.filter(func(r):return r.slot!="bow")
	return weapons.filter(func(r):return r.slot!="bow")

func configure(kind:int)->void:
	mode=kind
	choices.weapon=options(kind)
	choices.shield=shields if kind==SHIELD else (choices.weapon if kind==DUAL else [{"empty":true}])
	choices.arrow=arrows if kind==BOW else [{"slot":"arrow","empty":true}]

func display_name(row:Dictionary,slot:String)->String:
	if mode==DUAL and slot in ["weapon","shield"]:
		return ("右手" if slot=="weapon" else "左手")+"  ·  "+caption(row)
	return caption(row)

func hd_texture(key:String)->bool:
	if quality.has(key):return quality[key]
	var file=FileAccess.open(data_path(key),FileAccess.READ)
	var good=false
	if file and file.get_length()>128 and file.get_32()==0x20534444 and file.get_32()==124:
		file.seek(12)
		good=file.get_32()>=MIN_SIZE and file.get_32()>=MIN_SIZE
	quality[key]=good
	return good

func has_maps(maps:Dictionary)->bool:
	for key in ["bm","nm","pm"]:
		if not maps.has(key) or not hd_texture(maps[key]):return false
	return true

func has_bow_maps(maps:Array)->bool:
	if maps.is_empty():return false
	for surface in maps:
		if not surface.has("msk") or not hd_texture(surface["msk"]):return false
	return true

func caption(row:Dictionary)->String:
	if row.is_empty():return "初始装备"
	if row.has("empty"):return "头盔  ·  不佩戴" if row.get("slot")=="helmet" else "不持盾"
	if row.has("face"):return row.get("family","SAFT")+"  ·  "+row.name.replace("Elfling","Elfling ").replace("Halfling","Halfling ").trim_suffix("Masc")
	var title:String=row.name
	if ELEMENTS.has(title):return LABELS[row.slot]+"  ·  "+ELEMENTS[title]
	for prefix in ["HUM_F_","WPN_HUM_Shield_","EW_WPN_","EW_","DWA_","Wands_","Blade_","Daggers_"]:
		title=title.trim_prefix(prefix)
	title=title.trim_suffix("_GD").replace("_Helmet","").replace("_Helm","")
	return LABELS[row.slot]+"  ·  "+title.replace("_"," ")

func data_path(key:String)->String:
	if key.contains("..") or key.contains(":") or key.contains("\\") or key.begins_with("/"):return ""
	return directory.path_join(key)

func read_texture(key:String)->Texture2D:
	if textures.has(key):return textures[key]
	var path=data_path(key)
	if combat and encounter_textures.has(path):return encounter_textures[path]
	if not FileAccess.file_exists(path):return null
	var im=Image.new()
	if im.load_dds_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:return null
	# Reconstructed tilesets contain the top mip. Build the lower levels
	# once on upload to keep distant armour stable during camera motion.
	if not im.has_mipmaps() and directory.get_base_dir().ends_with("/materials"):
		if im.is_compressed() and im.decompress()!=OK:return null
		if im.generate_mipmaps()!=OK:return null
	if combat and im.has_mipmaps():
		var level:=0
		while level<im.get_mipmap_count() and (maxi(im.get_width(),im.get_height())>>level)>1024:
			level+=1
		if level>0:
			im=Image.create_from_data(im.get_width()>>level,im.get_height()>>level,true,im.get_format(),im.get_data().slice(im.get_mipmap_offset(level)))
	var tex=ImageTexture.create_from_image(im)
	if combat:
		if encounter_textures.size()>=128:encounter_textures.erase(encounter_textures.keys()[0])
		encounter_textures[path]=tex
	if textures.size()>=18:textures.erase(textures.keys()[0])
	textures[key]=tex
	return tex

func read_mesh(key:String)->ArrayMesh:
	if geometry.has(key):return geometry[key]
	var file=FileAccess.open(data_path(key),FileAccess.READ)
	if not file:return null
	var result=ArrayMesh.new()
	var surfaces=file.get_32()
	if surfaces<1 or surfaces>128:return null
	for i in surfaces:
		var n=file.get_32()
		if n<3 or n>2000000 or file.get_position()+n*48+4>file.get_length():return null
		var arr=[]
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX]=file.get_buffer(n*12).to_vector3_array()
		arr[Mesh.ARRAY_NORMAL]=file.get_buffer(n*12).to_vector3_array()
		arr[Mesh.ARRAY_TEX_UV]=file.get_buffer(n*8).to_vector2_array()
		arr[Mesh.ARRAY_TANGENT]=file.get_buffer(n*16).to_float32_array()
		var count=file.get_32()
		if count<3 or count%3 or file.get_position()+count*4>file.get_length():return null
		arr[Mesh.ARRAY_INDEX]=file.get_buffer(count*4).to_int32_array()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	if geometry.size()>=8:geometry.erase(geometry.keys()[0])
	geometry[key]=result
	return result

## Share the exact grip transform between the offline arm solver and the mesh.
## In bow space +X runs back toward the archer, +Z is the upper limb.
static func bow_mount(s:Skeleton3D,socket:Node3D)->Transform3D:
	var wrist=s.get_bone_global_rest(s.find_bone("Wrist_R"))
	var middle=s.get_bone_global_rest(s.find_bone("MiddleFinger1_R")).origin
	var index=s.get_bone_global_rest(s.find_bone("IndexFinger1_R")).origin
	var pinky=s.get_bone_global_rest(s.find_bone("PinkyFinger1_R")).origin
	var f=(middle-wrist.origin).normalized()
	var t=(index-pinky).slide(f).normalized()
	var palm=wrist.basis.inverse()*Basis(t,f,t.cross(f))
	var forward=Vector3(-1.,.47,0.).normalized()
	var mesh_palm=Basis(Vector3.BACK,forward,Vector3.BACK.cross(forward))
	var rotation=socket.basis.inverse()*palm*mesh_palm.inverse()
	# Retain the narrow fitted waist inside the curl of the four digits.
	var grip=Vector3(-.0255,.0108,0.)
	var centre=socket.basis.inverse()*palm*Vector3(0.,.014,-.010)
	return Transform3D(rotation,centre-rotation*grip)

func equip(slot:String,index:int)->bool:
	var row:Dictionary=choices[slot][index]
	var socket:Node3D=null
	if slot=="head":socket=rig
	elif slot!="arrow":socket=rig.get_node(SLOTS[slot]+"Mount/"+SLOTS[slot])
	var piece:MeshInstance3D
	if row.has("face"):
		piece=Faces.build(self,row)
		if not piece:return false
	elif row.has("mesh"):
		var mesh=read_mesh(row.mesh)
		if not mesh or row.maps.size()!=mesh.get_surface_count():return false
		piece=MeshInstance3D.new()
		# Baked sockets contain generated @MeshInstance3D names. Avoid runtime ID collisions.
		piece.name="Equipped_"+slot
		piece.mesh=mesh
		for i in mesh.get_surface_count():
			var mat=ShaderMaterial.new()
			mat.shader=METAL
			mat.set_shader_parameter("handle",row.slot=="shield" and i>0)
			mat.set_shader_parameter("steel",steel)
			mat.set_shader_parameter("accent",accent)
			for key in row.maps[i]:
				var tex=read_texture(row.maps[i][key])
				if not tex:
					piece.free()
					return false
				mat.set_shader_parameter(key,tex)
				mat.set_shader_parameter("has_"+key,true)
			mesh.surface_set_material(i,mat)
		match row.slot:
			"bow":
				piece.transform=bow_mount(rig,socket)
			"head":
				# The mount is in bind space. Scale at the skull, not the model origin.
				var mount=Vector3(0,1.688,-.025)
				var pivot=rig.get_bone_global_rest(rig.find_bone("Head_M")).origin
				var shift=Vector3.ZERO
				if rig.get_meta("body","HUM_F")=="HUM_M":
					# SAFT's halfling heads are broader and sit higher than HUM_M.
					piece.scale=Vector3(1.06,1.035,1.075)
					shift=Vector3(0,.006,-.004)
					if row.name=="Myrmidon_WATER":
						piece.scale=Vector3(1.075,1.07,1.12)
						shift=Vector3(0,.005,-.008)
				piece.position=pivot-mount-piece.scale*pivot+shift
			"shield":
				piece.rotation.x=-PI*.5
			"arrow":
				# Arrow mesh keeps its native axes (long axis +X, nock at -X);
				# the BowString controller places and animates it.
				pass
			_:
				var roll=.65 if slot=="shield" else -.65
				if mode in [HEAVY,STAFF]:roll+=PI*.5
				var angle=-PI*.5 if mode==STAFF else PI*.5
				piece.basis=Basis(Vector3.UP,roll)*Basis(Vector3.RIGHT,angle)
				if mode!=SHIELD:
					# Native mesh -Z is the blade axis. Centre the handle inside the palm.
					var lift=.01 if mode==HEAVY else (.0 if row.name=="EW_Wands_Academy" else .019)
					piece.position=-piece.basis.y*lift
					if mode==HEAVY:piece.position.y=AXE_OFFSET
					if mode==STAFF:
						piece.position.y=.61
						add_staff_grip(piece,lift)
	if active.has(slot):
		active[slot].free()
		active.erase(slot)
		# The equipped arrow lives under the bow's string controller.
		if slot=="weapon" and active.has("arrow"):active.erase("arrow")
	if socket and slot not in ["head","helmet"]:
		for child in socket.get_children():child.visible=row.is_empty()
	if piece:
		if slot=="arrow":
			var bow=active.get("weapon")
			var ctrl=bow.get_node_or_null("BowString") if bow else null
			if ctrl and ctrl.has_method("set_arrow"):
				ctrl.set_arrow(piece)
				active["arrow"]=piece
			else:
				piece.free()
				return false
		else:
			if slot=="weapon" and mode==HEAVY:
				axe_grip.visible=true
				axe_grip.add_child(piece)
			else:socket.add_child(piece)
			if slot=="weapon" and row.slot=="bow":
				var bow_string=preload("bow_string.gd").new()
				bow_string.name="BowString"
				piece.add_child(bow_string)
			active[slot]=piece
	if slot in ["head","helmet"]:
		if preview_hair_enabled and active.has("head") and not hair and rig.get_meta("body","HUM_F")=="HUM_F":
			hair=preload("hair.gd").build(self)
		var uncovered=not active.has("helmet")
		if hair:hair.visible=uncovered and active.has("head")
		rig.get_node("hood").visible=uncovered and (not hair or not hair.visible)
		# The baked mask is only a fallback for installs without any face assets.
		for child in rig.get_node("MaskMount/Mask").get_children():
			child.visible=child==active.get("helmet") or not (active.has("head") or active.has("helmet"))
	return true

func add_staff_grip(piece:MeshInstance3D,lift:float)->void:
	# Use the decorated end of the short wand as a finial above a full shaft.
	for dim in [[.20,1.28,.016,"342333"],[.835,.048,.023,"cc9c56"],[.24,.036,.021,"cc9c56"],[.78,.012,.018,"cc9c56"],[-.44,.046,.025,"cc9c56"],[-.36,.014,.019,"cc9c56"]]:
		var node=MeshInstance3D.new()
		var rod=CylinderMesh.new()
		rod.height=dim[1]
		rod.top_radius=dim[2]
		rod.bottom_radius=dim[2]
		var mat=StandardMaterial3D.new()
		mat.albedo_color=Color(dim[3])
		mat.metallic=.65
		mat.roughness=.36
		rod.material=mat
		node.mesh=rod
		node.rotation.x=PI*.5
		node.position=Vector3(0,lift,-piece.position.y-dim[0])
		piece.add_child(node)

func tint(primary:Color,trim:Color)->void:
	steel=primary
	accent=trim
	for piece in active.values():
		if piece.skin:continue
		for i in piece.mesh.get_surface_count():
			var mat=piece.mesh.surface_get_material(i)
			mat.set_shader_parameter("steel",steel)
			mat.set_shader_parameter("accent",accent)
