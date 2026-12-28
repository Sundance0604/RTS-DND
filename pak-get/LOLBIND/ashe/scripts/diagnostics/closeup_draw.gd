extends SceneTree
## Close-ups of the retargeted drawing hand / string / arrow.
const Gear=preload("equipment.gd")
var view
var rig:Skeleton3D

func _initialize():call_deferred("run")

func clip(name:String)->void:
	for group in view.pages.size():
		var names=view.pages[group][1]
		if name in names:
			view.set_group(group)
			view.choose(names.find(name))
			return

func run():
	view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	view.change_mode(Gear.BOW,0)
	if view.ui:view.ui.visible=false
	rig=view.fighter.get_node("Skeleton3D")
	for item in [["Attack1",0.2,"draw"],["Idle1",4.667,"idle"],["Attack1",0.45,"release"]]:
		clip(item[0])
		view.scrub(item[1])
		for i in 6:await process_frame
		rig.force_update_all_bone_transforms()
		var it=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("IndexFinger3_L")).origin
		var mt=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("MiddleFinger3_L")).origin
		var target=(it+mt)*0.5
		var front=(view.camera.global_position-Vector3(0,view.focus,0)).normalized()
		var dirs={"front":front,"left":Basis(Vector3.UP,PI*.5)*front,"right":Basis(Vector3.UP,-PI*.5)*front,"back":-front}
		for name in dirs:
			var cam=Camera3D.new()
			cam.projection=Camera3D.PROJECTION_ORTHOGONAL
			cam.size=.30
			view.add_child(cam)
			cam.position=target+dirs[name]*1.5
			cam.look_at(target)
			cam.current=true
			for i in 4:await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("D:/game/myowngame/pak-get/tools/drawclose-%s-%s.png"%[item[2],name])
			print("saved drawclose-",item[2],"-",name)
			cam.queue_free()
	view.free()
	quit(0)
