extends SceneTree

func _initialize():
	var reader=preload("equipment.gd").new()
	reader.directory=OS.get_cmdline_user_args()[0].replace("\\","/")
	var seen=0
	for key in DirAccess.get_files_at(reader.directory):
		if not key.ends_with(".dds"):continue
		var tex=reader.read_texture(key)
		if not tex or tex.get_size()!=Vector2(1024,1024) or not tex.get_image().has_mipmaps():
			printerr("Failed to load virtual material layer ",key)
			quit(1)
			return
		seen+=1
	print("Godot loaded ",seen," synthetic virtual texture layers with mipmaps")
	quit(0 if seen==3 else 1)
