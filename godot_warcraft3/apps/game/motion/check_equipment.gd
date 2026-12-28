extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	view.scrub(0.)
	var gear=view.equipment
	var total=0
	var failures=[]
	if view.selectors.is_empty():
		printerr("No equipment catalog")
		quit(1)
		return
	var folder=gear.directory
	if DisplayServer.get_name()=="headless":
		for slot in gear.choices:
			for i in gear.choices[slot].size():
				var row=gear.choices[slot][i]
				if not gear.equip(slot,i):
					failures.append(row.get("name",slot))
				elif row.has("mesh"):
					total+=1
					var piece=gear.active[slot]
					if not piece.get_aabb().has_volume():failures.append(row.name)
					for j in row.maps.size():
						var mat=piece.mesh.surface_get_material(j)
						for key in row.maps[j]:
							if not mat.get_shader_parameter("has_"+key):failures.append(row.name+" "+key)
			if gear.choices[slot].size():gear.equip(slot,0)
		print("Loaded ",total," variants. Failures ",failures)
	else:
		for preset in ["blade","wand","guard"]:
			if preset=="wand":
				for i in gear.choices.weapon.size():
					if gear.choices.weapon[i].get("name")=="EW_Wands_Academy":
						view.change_gear(i,"weapon")
			if preset=="guard":
				view.change_gear(view.selectors.weapon.get_item_index(1),"weapon")
				view.choose(3)
				view.scrub(.35)
			for j in 4:await process_frame
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(folder.path_join(preset+".png"))!=OK:failures.append(preset)
	view.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
