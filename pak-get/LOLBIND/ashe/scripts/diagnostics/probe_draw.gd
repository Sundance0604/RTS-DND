extends SceneTree
## Probe the retargeted draw hand in bow-piece local space (fitted BG3 bow).
const Gear=preload("equipment.gd")

func _initialize():call_deferred("run")

func run():
	var view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	view.change_mode(Gear.BOW,0)
	for i in 4:await process_frame
	var rig:Skeleton3D=view.fighter.get_node("Skeleton3D")
	# Attack1
	for group in view.pages.size():
		for i in view.pages[group][1].size():
			if view.pages[group][1][i]=="Attack1":
				view.set_group(group)
				view.choose(i)
	for t in [0.0,0.2,0.317,0.45,0.62]:
		view.scrub(t)
		for k in 3:await process_frame
		rig.force_update_all_bone_transforms()
		var bow:MeshInstance3D=view.equipment.active.get("weapon")
		var inv=bow.global_transform.affine_inverse()
		var marker=rig.get_node_or_null("BowDraw")
		print("=== Attack1 t=%.3f weight=%.3f ===" % [t,marker.position.x if marker else -1.0])
		var parts=[]
		for b in ["Wrist_L","IndexFinger1_L","IndexFinger2_L","IndexFinger3_L","MiddleFinger1_L","MiddleFinger2_L","MiddleFinger3_L","ThumbFinger1_L","ThumbFinger3_L","Wrist_R","MiddleFinger1_R"]:
			var id=rig.find_bone(b)
			var p=inv*(rig.global_transform*rig.get_bone_global_pose(id).origin)
			parts.append("%s=(%.3f,%.3f,%.3f)"%[b,p.x,p.y,p.z])
		print("  ".join(parts))
		var idx=inv*(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("IndexFinger3_L")).origin)
		var mid=inv*(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("MiddleFinger3_L")).origin)
		var idx2=inv*(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("IndexFinger2_L")).origin)
		var mid2=inv*(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("MiddleFinger2_L")).origin)
		var pad_i=idx+(idx-idx2).normalized()*0.012
		var pad_m=mid+(mid-mid2).normalized()*0.012
		print("  padIndex=(%.3f,%.3f,%.3f) padMiddle=(%.3f,%.3f,%.3f) pinch=(%.3f,%.3f,%.3f)" % [pad_i.x,pad_i.y,pad_i.z,pad_m.x,pad_m.y,pad_m.z,(pad_i.x+pad_m.x)*.5,(pad_i.y+pad_m.y)*.5,(pad_i.z+pad_m.z)*.5])
	view.free()
	quit(0)
