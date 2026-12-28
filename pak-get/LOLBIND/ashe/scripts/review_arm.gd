extends SceneTree
## Full draw from the left side. Source uses the same Z reflection as the baker.
var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()
func _initialize():call_deferred("run")
func run():
	var v=load("res://motion/preview.tscn").instantiate()
	root.add_child(v)
	v.change_mode(preload("equipment.gd").BOW,0)
	v.ui.visible=false
	var doc=GLTFDocument.new()
	var state=GLTFState.new()
	if doc.append_from_file(dir.path_join("ashe-source.glb"),state)!=OK:
		quit(1)
		return
	var model=doc.generate_scene(state,60.)
	root.add_child(model)
	model.scale.z=-1.
	var src=model.find_children("*","Skeleton3D",true,false)[0]
	var p=model.find_children("*","AnimationPlayer",true,false)[0]
	p.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var overlays=FileAccess.open(dir.path_join("arm-markers.csv"),FileAccess.WRITE)
	overlays.store_line("variant,pose,shoulderX,shoulderY,elbowX,elbowY,height")
	for variant in ["glb","new","old"]:
		if variant=="old":
			var path=ProjectSettings.globalize_path("res://../../..").simplify_path().path_join("backups/ashe-before-elbow-20261228-110810/ashe/ashe.res")
			if not FileAccess.file_exists(path):continue
			v.player.remove_animation_library("Ashe")
			v.player.add_animation_library("Ashe",load(path))
		model.visible=variant=="glb"
		v.fighter.visible=not model.visible
		for item in [[0,0,.2,"aim"],[0,0,.46,"follow"],[0,0,1.1,"recover"],[0,0,1.67,"nock"],[0,0,1.85,"pull"],[0,4,.16,"q"],[1,0,.16,"w"],[1,4,.4,"channel"]]:
			v.set_group(item[0])
			v.choose(item[1])
			v.scrub(item[2])
			var k=v.pages[item[0]][1][item[1]]
			p.play(k)
			p.advance(0.)
			p.seek(item[2],true)
			for i in 3:await process_frame
			var sk=src if model.visible else v.equipment.rig
			var center=sk.to_global(sk.get_bone_global_pose(sk.find_bone("L_upArm" if model.visible else "Shoulder_L")).origin)
			center+=Vector3(0.,.025,-.10)
			v.camera.position=center+Vector3(5.,0.,-.74)
			v.camera.look_at(center)
			v.camera.size=.87 if model.visible else .94
			for i in 3:await process_frame
			var elbow=sk.to_global(sk.get_bone_global_pose(sk.find_bone("L_foreArm" if model.visible else "Elbow_L")).origin)
			var shoulder=sk.to_global(sk.get_bone_global_pose(sk.find_bone("L_upArm" if model.visible else "Shoulder_L")).origin)
			var a=v.camera.unproject_position(shoulder)
			var b=v.camera.unproject_position(elbow)
			overlays.store_csv_line(PackedStringArray([variant,item[3],a.x,a.y,b.x,b.y,(elbow.y-shoulder.y)*100.]))
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(dir.path_join("arm-"+variant+"-"+item[3]+".png"))
	overlays.close()
	model.free()
	v.free()
	quit()
