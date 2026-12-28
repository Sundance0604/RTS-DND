extends SceneTree

var scene
var errors=[]
var folder=ProjectSettings.globalize_path("res://../../.local/motion/equipment/hair").simplify_path()

func _initialize():
	call_deferred("run")

func shot(label:String):
	if DisplayServer.get_name()=="headless":return
	for j in 5:await process_frame
	await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image()
	if img.save_png(folder.path_join(label+".png"))!=OK:errors.append(label)

func run():
	scene=load("res://motion/preview.tscn").instantiate()
	root.add_child(scene)
	var gear=scene.equipment
	var hair=gear.hair
	if not hair:
		printerr("SGT not loaded")
		quit(1)
		return
	print("SGT vertices ",hair.mesh.surface_get_array_len(0)," atlas ",hair.material_override.get_shader_parameter("has_atlas"))
	if hair.skin.get_bind_count()!=82 or hair.get_parent()!=gear.rig or gear.rig.get_node("hood").visible:errors.append("binding")
	scene.ui.visible=false
	scene.scrub(.3)
	scene.portrait()
	await shot("portrait")
	scene.ui.visible=true
	await shot("preview")
	scene.ui.visible=false
	scene.zoom=.79
	scene.focus=1.52
	for angle in [3.61,1.85,.33]:
		scene.yaw=angle
		scene.frame()
		await shot("angle-"+str(angle))
	scene.detail()
	for i in [1,2,3,4,0]:
		scene.choose(i)
		scene.scrub(.28)
		if not hair.is_visible_in_tree():errors.append("hair lost")
		if i==2:await shot("action")
	for i in gear.choices.head.size():
		scene.change_gear(i,"head")
		if hair!=gear.hair or not hair.visible:errors.append("face")
	for i in range(1,gear.choices.helmet.size()):
		scene.change_gear(i,"helmet")
		if hair.visible or gear.rig.get_node("hood").visible:errors.append("helmet")
	scene.change_gear(0,"helmet")
	if not hair.visible:errors.append("restore")
	scene.switch_body(true)
	if not scene.male or scene.equipment.hair:errors.append("male")
	scene.switch_body(false)
	if not scene.equipment.hair or not scene.equipment.hair.visible:errors.append("female")
	scene.free()
	await process_frame
	print("Hair checks ",errors)
	quit(0 if errors.is_empty() else 1)
