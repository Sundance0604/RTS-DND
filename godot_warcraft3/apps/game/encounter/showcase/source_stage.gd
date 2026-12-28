extends RefCounted
const SourceLight=preload("source_light.gd")
const SourceMaterial=preload("source_material.gd")
var bindings:Dictionary={}
var emitters:Dictionary={}
var tracks:Dictionary={}
var probe_loaded:=false
var scene_lights:=0
var prop_count:=0
var report:Array[String]=[]
static var previous:Dictionary={}

func read_source()->Dictionary:
	if not previous.is_empty(): return previous
	var shell:=OS.get_environment("RTSDND_STAGE_SHELL")
	if shell.is_empty(): shell="pwsh.exe"
	var script:=ProjectSettings.globalize_path("res://../../tools/stage/Read-ShowcaseStage.ps1").simplify_path()
	var result:=[]
	var args:=PackedStringArray(["-NoProfile","-NonInteractive","-File",script])
	var source:=OS.get_environment("RTSDND_STAGE_ROOT")
	if source!="": args.append_array(["-Source",source])
	if OS.execute(shell,args,result,true)!=0 or result.is_empty():
		report.append("关卡读取失败，未加载场景和特效。"+str(result).left(320))
		return {}
	var parser:=JSON.new()
	if parser.parse(str(result[0]))!=OK or not parser.data is Dictionary:
		report.append("无法读取关卡数据。"+str(result[0]).left(240))
		return {}
	previous=parser.data
	return previous

# Photobooth specular maps are six BC6H faces, each with its own mip chain.
# Keep the DDS in its original location. Godot receives only an in-memory cubemap.
static func probe_texture(path:String)->Cubemap:
	if path.is_empty() or not FileAccess.file_exists(path): return null
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()!=131380: return null
	var header:=file.get_buffer(148)
	if header.decode_u32(0)!=0x20534444 or header.decode_u32(84)!=0x30315844: return null
	if header.decode_u32(128)!=95 or header.decode_u32(136)!=4: return null
	if header.decode_u32(12)!=128 or header.decode_u32(16)!=128 or header.decode_u32(28)!=8: return null
	var images:Array[Image]=[]
	for i in 6:
		var img:=Image.create_from_data(128,128,true,Image.FORMAT_BPTC_RGBFU,file.get_buffer(21872))
		if not img or img.is_empty(): return null
		images.append(img)
	var cube:=Cubemap.new()
	if cube.create_from_images(images)!=OK: return null
	return cube

func attach(parent:Node3D,env:Environment) -> void:
	var src:=read_source()
	report.append("白天修道院 PB_Day_Monastery · 只显示可读取的源组件")
	for issue in src.get("issues",[]): report.append(str(issue))
	var cube:=probe_texture(src.get("probe",""))
	if cube:
		var shader:=Shader.new()
		# Convert the probe's linear HDR scale to the non-physical NvN exposure.
		shader.code="shader_type sky; uniform samplerCube probe : filter_linear_mipmap; void sky() { COLOR = textureLod(probe, EYEDIR, 0.0).rgb / 64.0; }"
		var mat:=ShaderMaterial.new()
		mat.shader=shader
		mat.set_shader_parameter("probe",cube)
		env.sky=Sky.new()
		env.sky.sky_material=mat
		env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
		env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
		probe_loaded=true
	for row in src.get("lights",[]):
		var node:=OmniLight3D.new()
		node.name=row.id
		node.position=Vector3(row.pos[0],row.pos[1],row.pos[2])
		node.omni_range=row.radius
		# Temperature conversion for projects with physical light units disabled.
		var k:float=clampf(row.kelvin*.01,10.,400.)
		var red:=1. if k<=66. else 1.29294*pow(k-60.,-.133205)
		var green:=.390082*log(k)-.631841 if k<=66. else 1.12989*pow(k-60.,-.075515)
		var blue:=1. if k>=66. else (.543207*log(k-10.)-1.19625 if k>19. else 0.)
		node.light_color=Color(red,green,blue).clamp()
		node.light_energy=row.energy*.00004
		parent.add_child(node)
		scene_lights+=1
	report.append("关卡点光源 %d，反射探针 %d。地面和建筑未加载，不绘制替代场景。"%[scene_lights,int(probe_loaded)])
	for prop in src.get("props",[]):
		var count:=preload("source_prop.gd").mount(parent,prop)
		prop_count+=count
		report.append("%s · 已显示 %d/%d，按模型名匹配同名三张 DDS。"%[prop.name,count,prop.placements.size()])
	var materials:Dictionary=src.get("materials",{})
	var textures:Dictionary={}
	for id in materials:
		var binding:=SourceMaterial.new()
		binding.bind(materials[id],textures)
		bindings[id]=binding
	var banks:Dictionary=src.get("banks",{})
	report.append("已索引 %d 个不同材质实例、%d 个纹理编号。"%[banks.get("materials",0),banks.get("textures",0)])
	var phases:Array=src.get("effects",{}).keys()
	phases.sort()
	for phase in phases:
		var spec:Dictionary=src.effects[phase]
		if not spec.lights.is_empty(): tracks[phase]=spec.lights
		emitters[phase]=[]
		report.append("%s · 光照 %d，粒子记录 %d"%[spec.file,spec.lights.size(),spec.emitters.size()])
		for emitter in spec.emitters:
			var guid:String=emitter.material
			var channel:Dictionary=emitter.duplicate(true)
			channel.binding=bindings.get(guid)
			emitters[phase].append(channel)
			report.append("  "+(guid if guid else "未指定材质，需检查网格绑定 "+str(emitter.mesh)))
	report.append("去重后 %d 个粒子材质。模板只描述着色方式，实例决定纹理绑定。"%materials.size())
	var ids:=materials.keys()
	ids.sort()
	for id in ids:
		var mat:Dictionary=materials[id]
		report.append("%s · %s · %s · %s"%[id,str(mat.name),
			"已找到模板" if mat.shader else "缺少模板",
			bindings[id].status()])
	var text:="\n".join(report)
	var output:=FileAccess.open(ProjectSettings.globalize_path("res://../../.local/stage-report.txt").simplify_path(),FileAccess.WRITE)
	if output: output.store_line(text)
	print(report[0]," lights=",scene_lights," probe=",probe_loaded," phases=",tracks.keys())

func make(phase:String)->Node3D:
	if not tracks.has(phase): return null
	var node:=SourceLight.new()
	node.build(phase,tracks[phase])
	return node
