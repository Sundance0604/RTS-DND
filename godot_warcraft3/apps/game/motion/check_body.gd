extends SceneTree

var view
var errors=[]

func _initialize()->void:
	call_deferred("run")

func capture(label:String)->void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var path=view.equipment.directory.path_join("complexions/body-"+label+".png")
	if root.get_texture().get_image().save_png(path)!=OK:errors.append(label)

func run()->void:
	view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	var wardrobe=view.outfits
	var mat=wardrobe.body_material
	if not mat or not wardrobe.base_layer:
		printerr("Missing HUM_F textures or --body")
		quit(1)
		return
	var rig=wardrobe.rig
	var body=rig.get_node("liner")
	var original=view.model.instantiate()
	var baked=original.get_node("Skeleton3D/liner").mesh.surface_get_arrays(0)
	var current=body.mesh.surface_get_arrays(0)
	for k in [Mesh.ARRAY_TEX_UV,Mesh.ARRAY_WEIGHTS,Mesh.ARRAY_BONES]:
		if baked[k]!=current[k]:errors.append("changed array "+str(k))
	# ArrayMesh repacks tangent vectors when UV2 is added.
	for j in baked[Mesh.ARRAY_TANGENT].size():
		if absf(baked[Mesh.ARRAY_TANGENT][j]-current[Mesh.ARRAY_TANGENT][j])>.0003:
			errors.append("tangent")
			break
	original.free()
	for k in ["clea","hmvy","nm"]:
		var tex=mat.get_shader_parameter(k)
		if not tex or tex.get_size()!=Vector2(4096,4096):errors.append(k)
	if rig.get_bone_count()!=82 or body.skin.get_bind_count()!=82:errors.append("rig")
	await capture("base-layer")
	view.ui.visible=false
	view.yaw=.3
	view.frame()
	await capture("back")
	view.yaw=3.4
	view.zoom=1.19
	view.focus=1.284
	view.frame()
	await capture("detail")
	view.yaw=4.17
	view.frame()
	await capture("side")
	view.detail()
	for i in [2,3,4,1,0]:
		view.choose(i)
		view.scrub(.27)
		if not body.is_visible_in_tree() or body.material_override!=mat:errors.append("pose")
		if i==2:await capture("attack")
	view.home()
	await capture("full")
	view.detail()
	for i in wardrobe.sets.size()+1:
		view.change_armor(i)
		if wardrobe.base_layer or mat.get_shader_parameter("base_layer"):errors.append("base layer")
		if i==0 and not rig.get_node("ElfPallyLegs").visible:errors.append("leg armor")
		if body.material_override!=mat or not body.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:errors.append("skin "+str(i))
		if i==0 or i==1:await capture("armor"+str(i))
	view.change_armor(wardrobe.sets.size()+1)
	if not wardrobe.base_layer or not mat.get_shader_parameter("base_layer"):errors.append("restore")
	for node in wardrobe.ORIGINAL:
		if rig.get_node(node).visible:errors.append(node)
	if wardrobe.foot_armor and wardrobe.foot_armor.visible:errors.append("boots")
	view.switch_body(true)
	if not view.male or view.outfits.body_material or view.outfits.rig.get_node("liner").material_override.shader==wardrobe.BODY:errors.append("male")
	view.switch_body(false)
	if view.male or not view.outfits.body_material:errors.append("female")
	print("Female skin and armor checks: ",errors)
	view.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
