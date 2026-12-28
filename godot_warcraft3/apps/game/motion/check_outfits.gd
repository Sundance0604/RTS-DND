extends SceneTree

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	var library=view.outfits
	var bad=[]
	var count=0
	var graphical=DisplayServer.get_name()!="headless"
	if library.candidates and library.sets.is_empty() and not view.armor_picker:
		print("Excluded ",library.candidates," incomplete outfits. ElfPally retained.")
		quit(0)
		return
	if not view.armor_picker or library.sets.is_empty():
		printerr("No armor found")
		quit(1)
		return
	if graphical and view.selectors.has("shield"):view.change_gear(0,"shield")
	var original_face=view.equipment.active.get("head")
	if "--all-bcb" in OS.get_cmdline_user_args() and library.sets.filter(func(row):return row.has("parts")).size()!=74:
		bad.append("Expected 74 BCB variants")
	for i in library.sets.size():
		var key=library.sets[i].name
		view.change_armor(i+1)
		if original_face and view.equipment.active.get("head")!=original_face:bad.append(key+" removed face")
		if view.equipment.ELEMENTS.has(key):
			if not view.selectors.has("helmet") or view.equipment.choices.helmet[view.selectors.helmet.selected].get("name")!=key:
				bad.append(key+" helmet")
			if not library.foot_armor or library.foot_armor.visible!=(key!="Myrmidon_FIRE"):
				bad.append(key+" boots")
		if library.selected!=i+1 or not library.current or not library.rig.get_node("liner").visible:
			bad.append(key)
			continue
		var item:MeshInstance3D=library.current
		if view.skirt_toggle.visible:
			var previous=library.show_skirt
			view.toggle_skirt()
			if library.show_skirt==previous:bad.append(key)
			view.toggle_skirt()
		for variant in [0,1,2,3]:
			view.apply_finish(variant)
		view.toggle_material()
		view.toggle_material()
		if item.get_node(item.skeleton)!=library.rig or item.skin.get_bind_count()!=82:bad.append(key)
		for j in item.mesh.get_surface_count():
			var mat=item.mesh.surface_get_material(j)
			for channel in ["bm","nm","pm"]:
				var tex=mat.get_shader_parameter(channel)
				if not tex or mini(tex.get_width(),tex.get_height())<1024:bad.append(key+" "+channel)
			var arr=item.mesh.surface_get_arrays(j)
			var weights=arr[Mesh.ARRAY_WEIGHTS]
			var bones=arr[Mesh.ARRAY_BONES]
			if weights.size()!=4*arr[0].size() or bones.size()!=weights.size():bad.append(key)
			for v in range(0,weights.size(),4):
				if absf(weights[v]+weights[v+1]+weights[v+2]+weights[v+3]-1.)>.001:
					bad.append(key)
					break
		for action in [1,2,3,4,0]:
			view.choose(action)
			view.scrub(.27)
		count+=1
		if graphical:
			for j in 4:await process_frame
			await RenderingServer.frame_post_draw
			var path=library.source.directory.get_base_dir().path_join(key+".png")
			if root.get_texture().get_image().save_png(path)!=OK:bad.append(key)
	view.change_armor(0)
	if library.rig.get_node("liner").mesh!=library.base_liner:bad.append("liner")
	if library.foot_armor and library.foot_armor.visible:bad.append("feet")
	for name in library.ORIGINAL:
		if not library.rig.get_node(name).visible:bad.append(name)
	print("Checked ",count," outfits. Failures ",bad)
	view.free()
	await process_frame
	quit(0 if bad.is_empty() and count>0 else 1)
