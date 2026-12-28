extends SceneTree
## Read-only probe of bow / hand local positions for the Ashe preview.
const Gear=preload("equipment.gd")

func _initialize():call_deferred("run")

func run():
	var view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	view.change_mode(Gear.BOW,0)
	var rig:Skeleton3D=view.fighter.get_node("Skeleton3D")
	var cases=[
		["Attack1",0,0,[0.,.3,.6,.9,1.1,1.4,1.7,2.0]],
		["Idle1",2,0,[0.,2.,4.7,7.]],
		["Spell1",0,4,[0.,.3,.6,.82,1.,1.3,1.6]],
		["Spell4",1,2,[0.,.4,.7,1.,1.3,1.7]],
		["Run",2,3,[0.,.2,.4,.6]],
	]
	for item in cases:
		view.set_group(item[1]); view.choose(item[2])
		print("=== ",item[0]," ===")
		for t in item[3]:
			view.scrub(t)
			await process_frame
			await process_frame
			rig.force_update_all_bone_transforms()
			var bow=view.equipment.active.get("weapon")
			var xf:Transform3D=bow.global_transform
			var inv=xf.affine_inverse()
			var parts=[]
			for bone in ["Wrist_R","MiddleFinger1_R","IndexFinger1_R","Wrist_L","MiddleFinger1_L","IndexFinger1_L"]:
				var gw=rig.global_transform*rig.get_bone_global_pose(rig.find_bone(bone)).origin
				var p=inv*gw
				parts.append("%s=(%.3f,%.3f,%.3f)"%[bone,p.x,p.y,p.z])
			var hand_distance=(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Wrist_R")).origin).distance_to(xf.origin)
			print("%.2f  dist=%.3f  "%[t,hand_distance],"  ".join(parts))
	view.free()
	quit(0)
