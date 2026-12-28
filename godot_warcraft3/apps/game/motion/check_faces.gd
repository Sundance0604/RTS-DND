extends SceneTree
func _initialize()->void:
	call_deferred("run")

func run()->void:
	var view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	var male="--male" in OS.get_cmdline_user_args()
	if male:view.switch_body(true)
	var gear=view.equipment
	var errors=[]
	if view.male!=male:errors.append("switch")
	var count=0
	var gpu=DisplayServer.get_name()!="headless"
	if male and view.outfits.sets.size()!=3:errors.append("male armor count")
	var folder=gear.directory.path_join("faces")
	if view.selectors.has("shield"):view.change_gear(0,"shield")
	for i in gear.choices.head.size():
		var row=gear.choices.head[i]
		view.change_gear(i,"head")
		if not gear.active.has("head") or view.selectors.head.selected!=i:
			errors.append(row.name)
			continue
		count+=1
		var face=gear.active.head
		if face.get_parent()!=gear.rig or face.skin.get_bind_count()!=82 or face.mesh.get_surface_count()!=4:errors.append(row.name)
		if gear.rig.get_node("MaskMount/Mask").get_child(0).visible:errors.append("mask")
		for key in row.channels:
			var map=face.mesh.surface_get_material(0).get_shader_parameter(key)
			if not map or mini(map.get_width(),map.get_height())<1024:errors.append(key)
		for action in [1,2,3,4,0]:
			view.choose(action)
			view.scrub(.27)
		view.portrait()
		if gpu:
			view.ui.visible=false
			view.zoom=.435
			view.focus=1.745 if male else 1.655
			view.frame()
			for j in 4:await process_frame
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(folder.path_join(row.name+".png"))!=OK:errors.append(row.name)
	if count:
		view.ui.visible=true
		view.portrait()
		if not gear.active.head.skin:errors.append("restore")
		view.home()
	if gpu:
		for j in 4:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join("male.png" if male else "full.png"))
	if male:
		for i in view.outfits.sets.size():
			view.change_armor(i)
			if view.outfits.selected!=i+1:errors.append("armor")
			if not view.outfits.foot_armor or view.outfits.foot_armor.visible!=(view.outfits.sets[i].name!="Myrmidon_FIRE"):errors.append("boots")
			view.choose(i+1)
			view.scrub(.22)
			if gpu:
				for j in 3:await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(folder.path_join("male_"+str(i)+".png"))
		view.switch_body(false)
		if view.male or view.playing or not is_equal_approx(view.time,.22):errors.append("return")
	print("Checked ",count," faces. Failures ",errors)
	view.free()
	await process_frame
	quit(0 if count>0 and errors.is_empty() else 1)
