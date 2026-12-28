extends SceneTree

var view
var errors=[]
var output:String
var gpu=false

func _initialize()->void:
	call_deferred("run")

func capture(label:String)->void:
	if not gpu:return
	for j in 3:await process_frame
	await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image()
	if img.save_png(output.path_join(label+".png"))!=OK:errors.append(label+" png")

func run()->void:
	view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	gpu=DisplayServer.get_name()!="headless"
	var gear=view.equipment
	output=gear.directory.path_join("complexions")
	if "--faces" in OS.get_cmdline_user_args():
		if view.playing or view.zoom>.5:errors.append("portrait launch")
		await capture("portrait")
	var heads=[]
	for i in gear.choices.head.size():
		var row=gear.choices.head[i]
		if row.get("family")=="Hearts":heads.append(i)
	if heads.is_empty() or view.skin_picker.item_count<2 or view.scales_picker.item_count<5:
		printerr("Missing preview inputs")
		quit(1)
		return
	view.change_gear(0,"shield")
	view.scrub(.3)
	view.portrait()
	view.ui.visible=false
	for i in heads:
		view.change_gear(i,"head")
		var row=gear.choices.head[i]
		var face=gear.active.head
		if gear.rig.get_bone_count()!=82 or face.skin.get_bind_count()!=82 or face.get_parent()!=gear.rig:errors.append(row.name+" rig")
		var mat=face.mesh.surface_get_material(0)
		for j in 2:
			view.skin_picker.item_selected.emit(j)
			var channels=row.channels if j==0 else gear.overlays.f7
			for key in ["clea","hmvy","nm"]:
				var tex=mat.get_shader_parameter(key)
				if tex!=gear.read_texture(channels[key]) or mini(tex.get_width(),tex.get_height())<2048:errors.append(row.name+" "+key)
			await capture(row.name+str(j))
	view.change_gear(heads[-1],"head")
	view.ui.visible=true
	for j in [1,2,3,4,0]:
		view.scales_picker.item_selected.emit(j)
		var mat=gear.active.head.mesh.surface_get_material(0)
		if mat.get_shader_parameter("pattern")!=j:errors.append("pattern "+str(j))
		if j:
			for key in ["scales","relief"]:
				var tex=mat.get_shader_parameter(key)
				if not tex or mini(tex.get_width(),tex.get_height())<4096:errors.append(key)
		await capture("scales"+str(j))
	view.set_complexion(true,2)
	if gear.choices.helmet.size()>1:
		var original=gear.active.head
		for i in range(1,gear.choices.helmet.size()):
			view.change_gear(i,"helmet")
			view.portrait()
			if view.skin_picker.disabled or view.scales_picker.disabled:errors.append("helmet")
			if gear.active.head!=original or not original.is_visible_in_tree() or not gear.active.helmet.is_visible_in_tree():errors.append("face replaced")
			if gear.rig.get_node("hood").visible or gear.rig.get_node("MaskMount/Mask").get_child(0).visible:errors.append("hood")
			await capture("helmet"+str(i))
		var helmet=gear.active.helmet
		view.change_gear(heads[1] if heads.size()>1 else heads[0],"head")
		if gear.active.helmet!=helmet or not helmet.visible:errors.append("helmet lost")
		view.set_complexion(false,0)
		view.set_complexion(true,2)
		if gear.active.head.mesh.surface_get_material(0).get_shader_parameter("pattern")!=2:errors.append("helmet skin")
		view.change_gear(0,"helmet")
		if gear.active.has("helmet") or gear.rig.get_node("hood").visible!=(gear.hair==null):errors.append("headwear restore")
		if gear.hair and not gear.hair.visible:errors.append("hair restore")
		if view.skin_picker.selected!=1 or view.scales_picker.selected!=2:errors.append("restore")
	var face_before_switch=view.selectors.head.selected
	view.switch_body(true)
	if not view.skin_picker.disabled or view.skin_picker.selected!=0:errors.append("male skin")
	for i in range(1,view.equipment.choices.helmet.size()):
		view.change_gear(i,"helmet")
		if not view.equipment.active.head.visible or not view.equipment.active.helmet.visible:errors.append("male helmet")
		await capture("male_helmet"+str(i))
	var helm_before_switch=view.selectors.helmet.selected if view.selectors.has("helmet") else 0
	view.switch_body(false)
	if view.selectors.head.selected!=face_before_switch:errors.append("face restore")
	if helm_before_switch and view.selectors.helmet.selected!=helm_before_switch:errors.append("helmet restore")
	if view.skin_picker.selected!=1 or view.scales_picker.selected!=2:errors.append("female restore")
	view.home()
	await capture("preview")
	print("Hearts ",heads.size(),", F7 and 4 patterns. Failures ",errors)
	view.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
