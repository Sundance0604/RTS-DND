extends SceneTree
## Measure the actual finger curl circles in the bow's own axis frame after
## the wrist correction, relative to the bow handle (socket origin).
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
	for i in 8:await process_frame
	rig.force_update_all_bone_transforms()
	var bow:MeshInstance3D=view.equipment.active.get("weapon")
	var socket:Node3D=bow.get_parent()
	var o=socket.global_transform.origin
	var bx=bow.global_transform.basis.x.normalized()
	var by=bow.global_transform.basis.y.normalized()
	var bz=bow.global_transform.basis.z.normalized()
	print("axis check meshZ dot bowZ=%.4f"%bz.dot(bow.global_transform.basis.z.normalized()))
	print("finger circles measured relative to the socket origin; handle cross-section in (meshX,meshY) is u +-0.0114, v +-0.0156 around the handle centre placed at the average circle centre")
	var centers=[]
	for digit in ["Index","Middle","Ring","Pinky"]:
		var pts=[]
		for j in [1,2,3]:
			var id=rig.find_bone(digit+"Finger"+str(j)+"_R")
			var p=rig.global_transform*rig.get_bone_global_pose(id).origin
			var rel=p-o
			pts.append(Vector3(rel.dot(bx),rel.dot(by),rel.dot(bz)))
		var a=pts[0]; var b=pts[1]; var c=pts[2]
		print("%s: j1=(%.4f,%.4f | z %.4f) j2=(%.4f,%.4f | z %.4f) j3=(%.4f,%.4f | z %.4f)"%[digit,a.x,a.y,a.z,b.x,b.y,b.z,c.x,c.y,c.z])
		# 2D circumcentre in the cross-section plane (u,v).
		var d=2.0*(a.x*(b.y-c.y)+b.x*(c.y-a.y)+c.x*(a.y-b.y))
		if absf(d)<1e-8:
			continue
		var ux=((a.x*a.x+a.y*a.y)*(b.y-c.y)+(b.x*b.x+b.y*b.y)*(c.y-a.y)+(c.x*c.x+c.y*c.y)*(a.y-b.y))/d
		var uy=((a.x*a.x+a.y*a.y)*(c.x-b.x)+(b.x*b.x+b.y*b.y)*(a.x-c.x)+(c.x*c.x+c.y*c.y)*(b.x-a.x))/d
		var r=Vector2(ux-a.x,uy-a.y).length()
		print("   circle centre in (meshX,meshY)=(%.4f,%.4f) radius=%.4f"%[ux,uy,r])
		centers.append(Vector2(ux,uy))
	if centers.size()>=3:
		var avg=Vector2.ZERO
		for c in centers:avg+=c
		avg/=centers.size()
		print("average finger circle centre=(%.4f,%.4f) -> shift handle by this (in mesh X,Y)"%[avg.x,avg.y])
	# thumb
	for j in [1,2,3]:
		var id=rig.find_bone("ThumbFinger"+str(j)+"_R")
		if id<0:continue
		var p=rig.global_transform*rig.get_bone_global_pose(id).origin
		var rel=p-o
		print("Thumb j%d: (%.4f,%.4f | z %.4f)"%[j,rel.dot(bx),rel.dot(by),rel.dot(bz)])
	view.free()
	quit(0)
