extends RefCounted
## Source binding data is independent of an engine-specific shader implementation.
var uniforms:Dictionary={}
var textures:Dictionary={}
var missing:Array[String]=[]
var template:String
var instance_file:String
var label:String

func bind(record:Dictionary,cache:Dictionary)->void:
	label=str(record.name)
	template=str(record.template)
	instance_file=str(record.bank)
	uniforms=record.values.duplicate(true)
	if not record.instance:
		missing.append("缺少材质实例")
		return
	if not record.shader: missing.append("缺少材质模板 "+template)
	for slot in record.virtual:
		missing.append("%s 虚拟纹理 %s"%[slot,record.virtual[slot]])
	for slot in record.maps:
		var ref:Dictionary=record.maps[slot]
		var path:String=ref.path
		if path.is_empty() or not FileAccess.file_exists(path):
			missing.append("%s · %s"%[slot,ref.src if ref.src else ref.id])
			continue
		if not cache.has(path):
			var im:=Image.new()
			if im.load_dds_from_buffer(FileAccess.get_file_as_bytes(path))!=OK or im.is_empty():
				missing.append("%s 无法解码 %s"%[slot,path])
				continue
			cache[path]=ImageTexture.create_from_image(im)
		textures[slot]=cache[path]

func status()->String:
	if missing.size()>0: return "，".join(missing)
	return "实例和纹理已读取，待适配原始着色器"
