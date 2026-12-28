extends SceneTree
const Gear=preload("equipment.gd")
const CASES={"Attack1":[.0,.20,.27,.48],"Attack2":[.33],"Crit":[.17,.55],"Idle1":[.4],"Run":[.3],"Spell1Windup_Upper":[.5],"Spell1":[.2],"Spell2":[.3],"Spell3":[.16],"Spell4":[.15,.38,.55],"Death":[.93],"Dance":[.8]}
var gpu=DisplayServer.get_name()!="headless"
var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()
var view
var errors=[]

func _initialize():call_deferred("run")

func capture(key:String,t:float):
	view.scrub(t)
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var path=dir.path_join("dar-%s-%s-%03d.png"%["m" if view.male else "f",key,roundi(t*100)])
	if root.get_texture().get_image().save_png(path)!=OK:errors.append("capture")

func run():
	view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	if not view.player or view.player.current_animation!="Darius/Attack1":
		printerr("Missing default axe clip")
		quit(1)
		return
	for male in [true,false]:
		if male!=view.male:view.switch_body(male)
		if view.male!=male:errors.append("body")
		var rig:Skeleton3D=view.fighter.get_node("Skeleton3D")
		var gear=view.equipment
		if rig.get_bone_count()!=82 or gear.mode!=Gear.HEAVY or gear.active.has("shield") or view.selectors.shield.visible:errors.append("rig or equipment")
		for i in gear.choices.weapon.size():
			if not gear.equip("weapon",i) or gear.active.weapon.get_parent()!=gear.axe_grip:errors.append("axe")
		view.change_gear(view.selectors.weapon.selected,"weapon")
		var seen={}
		var count=0
		var socket=rig.get_node("SwordMount/Sword")
		var socket_l=rig.get_node("ShieldMount/Shield")
		var piece=gear.active.weapon
		for group in range(1,view.pages.size()):
			view.set_group(group)
			for index in view.pages[group][1].size():
				view.choose(index)
				var key=view.pages[group][1][index]
				seen[key]=true
				var anim=view.player.get_animation(view.player.current_animation)
				if view.player.current_animation!="Darius/"+key or anim.length<=0.:errors.append("clip "+key)
				var steps=anim.track_get_key_count(0)-1
				var floor_y=INF
				var tip_y=-INF
				var max_step=0.
				var worst=""
				var prev=[]
				var framed=true
				var error=0.
				var contact=0
				for frame in steps+1:
					count+=1
					view.scrub(frame*view.duration/steps)
					rig.force_update_all_bone_transforms()
					var hand=rig.get_bone_global_pose(rig.find_bone("Wrist_R"))*socket.transform
					var off=rig.get_bone_global_pose(rig.find_bone("Wrist_L"))*socket_l.transform
					var axe=hand*gear.axe_grip.transform*piece.transform
					var shaft=axe*Vector3(0,.01,0)
					var direction=-axe.basis.z
					if frame==steps and key=="Death":
						var hips=rig.to_global(rig.get_bone_global_pose(rig.find_bone("Root_M")).origin)
						if absf(hips.z)>.45:errors.append("fall off platform")
					error=maxf(error,(hand.origin-shaft).slide(direction).length())
					if (off.origin-shaft).slide(direction).length()<.012 and absf((off.origin-shaft).dot(direction))<.52:contact+=1
					for p in [shaft+direction*.942,shaft-direction*.287,shaft+direction*.78+axe.basis.x*.246,shaft+direction*.78-axe.basis.x*.246]:
						floor_y=minf(floor_y,p.y)
						tip_y=maxf(tip_y,p.y)
						if gpu and not root.get_visible_rect().has_point(view.camera.unproject_position(rig.to_global(p))):framed=false
					for j in rig.get_bone_count():
						var pose=rig.get_bone_global_pose(j)
						if not pose.is_finite():errors.append("invalid "+key)
						var q=rig.get_bone_pose_rotation(j)
						if frame==0:prev.append(q)
						else:
							var degrees=rad_to_deg(prev[j].angle_to(q))
							if degrees>max_step:
								max_step=degrees
								worst=str(rig.get_bone_name(j))+"@"+str(frame)
							prev[j]=q
				if max_step<.01:errors.append("static "+key)
				if max_step>85.:errors.append("joint flip "+key)
				if floor_y<-.025:errors.append("axe below floor "+key)
				if not framed:errors.append("offscreen "+key)
				if error>.003:errors.append("grip "+key)
				if key in ["Spell4","Crit","Spell1Windup_Upper"] and contact<10:errors.append("two hands "+key)
				if key in ["Idle1","Run","Attack1","Attack2"] and contact>steps*.2:errors.append("one hand "+key)
				print(key," %.2f..%.2f m, %.3f mm, L %d, step %.1f "%[floor_y,tip_y,error*1000.,contact,max_step],worst)
				if gpu and CASES.has(key) and (male or key=="Idle1"):
					for t in CASES[key]:await capture(key,t)
		print("Male=",male," clips=",seen.size()," samples=",count)
		if seen.size()!=21:errors.append("coverage")
		view.set_group(0)
		if not gear.axe_grip.transform.is_equal_approx(Transform3D.IDENTITY):errors.append("reset")
		for mode in [Gear.DUAL,Gear.SHIELD,Gear.STAFF,Gear.HEAVY]:
			view.change_mode(mode)
			if view.equipment.mode!=mode:errors.append("switch")
		if view.player.current_animation!="Darius/Attack1":errors.append("return")
	view.free()
	print("Darius checks: ",errors)
	quit(0 if errors.is_empty() else 1)
