extends SceneTree
var v
var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()
func _initialize():call_deferred("run")
func run():
	v=load("res://motion/preview.tscn").instantiate()
	root.add_child(v)
	v.change_mode(preload("equipment.gd").BOW,0)
	for item in [[0,0,.2,"main"],[0,0,.2,"draw",2.05],[0,0,.2,"face",2.65],[0,0,.2,"grip",2.05],[0,0,.35,"release",2.05],[0,0,.6,"return"],[0,0,1.6,"nock"],[0,0,1.8,"pull"],[0,4,.14,"q"],[1,0,.16,"w"],[1,2,.15,"r"],[1,4,.45,"channel"],[2,0,4.67,"idle"],[2,3,2.52,"run"],[2,1,2.4,"idle2"],[3,1,2.6,"idle5"],[3,4,1.5,"death"],[4,2,4.85,"joke"],[0,0,.2,"axis",1.3],[0,0,.2,"side",1.52],[0,0,.2,"male",2.05]]:
		if item[3]=="male":v.switch_body(true)
		v.set_group(item[0])
		v.choose(item[1])
		v.scrub(item[2])
		v.ui.visible=item[3]=="main"
		for i in 3:await process_frame
		if item.size()>4:
			var s=v.equipment.rig
			var p=s.to_global(s.get_bone_global_pose(s.find_bone("Wrist_R" if item[3] in ["grip","axis"] else "Wrist_L")).origin)
			p+=Vector3(0,0,-.08)
			v.camera.position=p+Basis(Vector3.UP,item[4])*Vector3(0,.9,5)
			v.camera.look_at(p)
			v.camera.size=.50
			if item[3]=="axis":
				var bow=v.equipment.active.weapon
				p=bow.to_global(Vector3(-.0255,.0108,0))
				v.camera.position=p+bow.global_basis.z*.23
				v.camera.look_at(p,bow.global_basis.x)
				v.camera.size=.24
		for i in 3:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join("draw-"+item[3]+".png"))
	v.free()
	quit()
