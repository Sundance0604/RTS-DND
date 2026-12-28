extends SceneTree
## Close-up hand/bow inspection for Ashe.
const Gear=preload("equipment.gd")

func _initialize():call_deferred("run")

func run():
	var view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	view.change_mode(Gear.BOW,0)
	view.set_group(2)
	view.choose(0)
	view.scrub(4.667)
	var rig:Skeleton3D=view.fighter.get_node("Skeleton3D")
	if view.ui:view.ui.visible=false
	for i in 8:await process_frame
	rig.force_update_all_bone_transforms()
	var wrist=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Wrist_R")).origin
	var finger=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("MiddleFinger1_R")).origin
	var hand=(wrist+finger)*.5
	var dir=(view.camera.global_position-Vector3(0,view.focus,0)).normalized()
	for variant in [["front",dir],["side",Basis(Vector3.UP,PI*.5)*dir],["side2",Basis(Vector3.UP,-PI*.5)*dir]]:
		var cam=Camera3D.new()
		cam.projection=Camera3D.PROJECTION_ORTHOGONAL
		cam.size=.42
		view.add_child(cam)
		cam.position=hand+variant[1]*1.5
		cam.look_at(hand)
		cam.current=true
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/game/myowngame/pak-get/tools/closeup-idle-"+variant[0]+".png")
		cam.queue_free()
	view.free()
	quit(0)
