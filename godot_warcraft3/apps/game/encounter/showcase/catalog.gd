extends RefCounted
## The draft and battlefield share names, never numeric positions in an imported list.
const B = preload("../teams.gd")
const SAVE = "user://showcase_lineup.cfg"
const SUITS = ["PlateMail_A_1","Robe_B_Wizard","DrowLeather_A"]
const TITLES = ["曙光板甲","星轨法袍","暮影轻甲"]
const HELMS = ["黎明翼盔","星月冠盔","夜翎轻盔"]
const Helmet = preload("helmets.gd")
var scenes := {}
var notes := []
var enabled := false

static func active() -> bool:
	return OS.get_environment("RTSDND_SHOWCASE") == "1"

static func roster() -> Array:
	if not active(): return B.restore()
	if FileAccess.file_exists(SAVE): return B.restore(SAVE)
	return default_roster()

static func default_roster() -> Array:
	var teams := [[],[]]
	for side in 2:
		for i in 3:
			var card := B.member([[1,4,8],[3,5,9]][side][i])
			card.equipment = {"armor":SUITS[i],"helmet":helm_id(i)}
			if i==2: card.skills=[B.FAN,B.BLINK]
			teams[side].append(card)
	return teams

static func helm_id(i:int) -> String:
	return "showcase_helm_"+str(i)

func setup() -> void:
	if not active(): return
	enabled=true
	var root := OS.get_environment("RTSDND_DEMO_INBOX")
	if root.is_empty(): root=ProjectSettings.globalize_path("res://../../.local/warrior-inbox/Demo").simplify_path()
	scan(root)

func scan(root:String) -> void:
	scenes.clear()
	notes.clear()
	if DirAccess.make_dir_recursive_absolute(root)!=OK:
		push_warning("无法创建演示素材目录 "+root)
		return
	var folders:=DirAccess.get_directories_at(root)
	folders.sort()
	for sub in folders:
		var folder:=root.path_join(sub)
		var path:=folder.path_join("pack.json")
		if not FileAccess.file_exists(path): continue
		var parser:=JSON.new()
		if parser.parse(FileAccess.get_file_as_string(path))!=OK or not parser.data is Dictionary or parser.data.get("version")!=1 or not parser.data.get("assets") is Dictionary or parser.data.assets.is_empty():
			notes.append(sub+"：清单格式错误")
			continue
		var staged:={}
		var failures:=[]
		for key in parser.data.assets:
			var file=parser.data.assets[key]
			if not slot_valid(key) or scenes.has(key):
				failures.append(key+" 槽位无效或重名")
				continue
			if not file is String or file.get_file()!=file or file.contains(":") or file.contains("\\") or file.get_extension().to_lower()!="glb":
				failures.append(key+" 必须是同目录 GLB")
				continue
			var scene:=read_glb(folder.path_join(file),key)
			if not scene: failures.append(key+" 文件、材质或骨架无效")
			else: staged[key]=scene
		if failures:
			notes.append(sub+" 整包跳过："+"，".join(failures))
		else:
			scenes.merge(staged)
			notes.append(sub+" 已加载："+"，".join(staged.keys()))
	var report:=FileAccess.open(root.path_join("导入结果.txt"),FileAccess.WRITE)
	if report:
		report.store_line("已加载 %d 项外部素材，其余槽位沿用内置演示资源。"%scenes.size())
		for line in notes: report.store_line(line)

static func slot_valid(key:String) -> bool:
	if key=="arena": return true
	for suit in SUITS:
		if key in ["armor/"+suit,"helmet/"+suit]: return true
	if key.begins_with("fx/"): return key.trim_prefix("fx/") in B.SKILLS
	return false

# GLB only. Do not load scene scripts, remote URIs or neighbouring files.
func read_glb(path:String,key:String) -> PackedScene:
	var f:=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()<24 or f.get_length()>192*1024*1024: return null
	if f.get_32()!=0x46546c67 or f.get_32()!=2 or f.get_32()!=f.get_length(): return null
	var n:=f.get_32()
	if n>f.get_length()-20 or n>16777216 or f.get_32()!=0x4e4f534a: return null
	var parser:=JSON.new()
	if parser.parse(f.get_buffer(n).get_string_from_utf8())!=OK or not parser.data is Dictionary: return null
	for field in ["images","buffers"]:
		var rows=parser.data.get(field,[])
		if not rows is Array: return null
		for row in rows:
			if not row is Dictionary or row.has("uri"): return null
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	f.seek(0)
	if doc.append_from_buffer(f.get_buffer(f.get_length()),"",state)!=OK: return null
	var node:=doc.generate_scene(state)
	if not node is Node3D:
		if node: node.free()
		return null
	var meshes:=node.find_children("*","MeshInstance3D",true,false)
	if node is MeshInstance3D: meshes.append(node)
	var good:=not meshes.is_empty() and meshes.size()<=1024
	for mesh in meshes:
		if not mesh.mesh or mesh.mesh.get_surface_count()==0:
			good=false
			break
		if key.begins_with("armor/") and (not mesh.skin or not mesh.mesh.surface_get_format(0)&Mesh.ARRAY_FORMAT_BONES):
			good=false
		for i in mesh.mesh.get_surface_count():
			var mat=mesh.get_active_material(i)
			if not mat is BaseMaterial3D:
				good=false
			elif not key.begins_with("fx/"):
				for tex in [mat.albedo_texture,mat.normal_texture,mat.roughness_texture]:
					if not tex or mini(tex.get_width(),tex.get_height())<1024: good=false
	var result:=PackedScene.new()
	if not good or result.pack(node)!=OK: result=null
	node.free()
	return result

func instantiate_slot(key:String) -> Node3D:
	return scenes[key].instantiate() if scenes.has(key) else null

func equip_helmet(rig:Skeleton3D,i:int,side:int) -> void:
	var socket:=rig.get_node("MaskMount/Mask")
	var helmet:=instantiate_slot("helmet/"+SUITS[i])
	if not helmet: helmet=Helmet.build(i,side)
	rig.get_node("hood").hide()
	socket.add_child(helmet)

func replace_suit(rig:Skeleton3D,key:String) -> void:
	var model:=instantiate_slot("armor/"+key)
	if not model: return
	var pieces:=model.find_children("*","MeshInstance3D",true,false)
	var pending:=[]
	var ok:=not pieces.is_empty()
	for original in pieces:
		var source:=original.get_node_or_null(original.skeleton) as Skeleton3D
		if not source or not original.skin:
			ok=false
			break
		var skin:Skin=original.skin.duplicate()
		for j in skin.get_bind_count():
			var bone:=skin.get_bind_bone(j)
			var label:StringName=skin.get_bind_name(j)
			if label.is_empty() and bone>=0 and bone<source.get_bone_count(): label=source.get_bone_name(bone)
			var idx:=rig.find_bone(label)
			if idx<0:
				ok=false
				break
			var diff:=rig.get_bone_global_rest(idx)*skin.get_bind_pose(j)
			if diff.origin.length()>0.015 or diff.basis.get_rotation_quaternion().angle_to(Quaternion.IDENTITY)>0.04:
				ok=false
				break
			skin.set_bind_bone(j,idx)
			skin.set_bind_name(j,label)
		if not ok: break
		var mesh:=MeshInstance3D.new()
		mesh.mesh=original.mesh
		mesh.skin=skin
		mesh.skeleton=NodePath("..")
		mesh.extra_cull_margin=2
		pending.append(mesh)
	model.free()
	if not ok:
		for part in pending: part.free()
		push_warning("外部护甲绑定不匹配，使用演示套装 "+key)
		return
	rig.get_node("FittedArmor").hide()
	for part in pending: rig.add_child(part)
