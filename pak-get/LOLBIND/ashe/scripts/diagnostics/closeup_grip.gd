extends SceneTree
## Orthographic grip inspection from the bow's own axes. Target = grip centre
## (shot origin after equipment.gd moved the handle centre there).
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
	var bow:MeshInstance3D=view.equipment.active.get("weapon")
	# The socket origin sits 1.9 cm from the grip centre; the handle waist is
	# placed at the measured finger-circle centre (meshX/meshY +0.0160/-0.0100).
	var target=bow.get_parent().global_transform.origin
	var b=bow.global_transform.basis.orthonormalized()
	var x=b.x.normalized()
	var y=b.y.normalized()
	var z=b.z.normalized()
	print("target=",target," meshX=",x," meshY=",y," meshZ=",z)
	var dirs={"front":x,"rear":-x,"right":y,"left":-y,"top":z,"bottom":-z}
	for name in dirs:
		var dir:Vector3=dirs[name]
		var cam=Camera3D.new()
		cam.projection=Camera3D.PROJECTION_ORTHOGONAL
		cam.size=.30
		view.add_child(cam)
		cam.position=target+dir*1.2
		var up=Vector3(0,1,0) if absf(dir.y)<.9 else Vector3(0,0,1)
		cam.look_at(target,up)
		cam.current=true
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("D:/game/myowngame/pak-get/tools/grip2-"+name+".png")
		print("saved grip2-",name)
		cam.queue_free()
	view.free()
	quit(0)
