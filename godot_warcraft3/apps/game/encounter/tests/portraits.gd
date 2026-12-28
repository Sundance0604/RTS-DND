extends SceneTree
## Run with a rendering device to refresh local roster icons after replacing the rigs.
const Kit=preload("../loadout.gd")
const B=preload("../teams.gd")

func _initialize():
	call_deferred("capture")

func capture():
	if DisplayServer.get_name()=="headless":
		quit(1)
		return
	var kit:=Kit.new()
	var view:=SubViewport.new()
	view.size=Vector2i(240,240)
	view.msaa_3d=Viewport.MSAA_4X
	view.own_world_3d=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var cam:=Camera3D.new()
	view.add_child(cam)
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color("193342")
	cam.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color=Color("ebe6df")
	cam.environment.ambient_light_energy=0.64
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=0.46
	for angle in [Vector3(-36,-20,0),Vector3(-28,165,0)]:
		var light:=DirectionalLight3D.new()
		view.add_child(light)
		light.rotation_degrees=angle
		light.light_energy=1.15
	for i in B.CHARACTERS.size():
		var data:=kit.create(i,0,{})
		if data.is_empty(): continue
		var body:Node3D=data.model
		view.add_child(body)
		var rig:=body.get_node("Skeleton3D") as Skeleton3D
		for node in ["SwordMount","ShieldMount"]: rig.get_node(node).hide()
		rig.reset_bone_poses()
		var center:=rig.get_bone_global_rest(rig.find_bone("Head_M")).origin+Vector3.UP*0.034
		cam.position=center+Vector3(-1.0,0.3,-4)
		cam.look_at(center)
		for tick in 3: await process_frame
		await RenderingServer.frame_post_draw
		var path:=kit.folder.path_join("portrait_%d.png"%i)
		if view.get_texture().get_image().save_png(path)!=OK:
			quit(1)
			return
		body.free()
	view.queue_free()
	await process_frame
	print("Portraits ready")
	quit()
