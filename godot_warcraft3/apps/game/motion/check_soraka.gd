extends SceneTree
const Gear=preload("equipment.gd")
const CASES={"Attack1":[.32],"Attack2":[.42],"Spell1":[.32,.53,.8],"Spell2":[.4],"Spell3":[.46],"Spell4":[.55,1.1],"Idle1":[0.],"Run":[.23],"Recall":[5.],"Death":[2.55],"Dance":[1.1],"Channel":[.5]}
var gpu=DisplayServer.get_name()!="headless"
var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()
var view
var errors=[]

func _initialize():call_deferred("run")

func capture(key:String,t:float):
	view.scrub(t)
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var path=dir.path_join("sor-%s-%s-%03d.png"%["m" if view.male else "f",key,roundi(t*100)])
	if root.get_texture().get_image().save_png(path)!=OK:errors.append("capture")

func run():
	view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	if not view.player or view.player.current_animation!="Soraka/Spell1":
		printerr("Missing default staff clip")
		quit(1)
		return
	for male in [false,true]:
		if male:
			view.switch_body(true)
			if not view.male:errors.append("male")
		var rig:Skeleton3D=view.fighter.get_node("Skeleton3D")
		var gear=view.equipment
		if rig.get_bone_count()!=82 or gear.mode!=Gear.STAFF or gear.active.has("shield") or view.selectors.shield.visible:
			errors.append("rig or equipment")
		for i in gear.choices.weapon.size():
			if not gear.equip("weapon",i):errors.append("wand")
		view.change_gear(view.selectors.weapon.selected,"weapon")
		var seen={}
		var count=0
		var socket=rig.get_node("SwordMount/Sword")
		for group in range(1,view.pages.size()):
			view.set_group(group)
			for index in view.pages[group][1].size():
				view.choose(index)
				var key=view.pages[group][1][index]
				seen[key]=true
				var anim=view.player.get_animation(view.player.current_animation)
				if view.player.current_animation!="Soraka/"+key or anim.length<=0.:errors.append("clip "+key)
				var steps=roundi(view.duration*60.)
				var floor_y=INF
				var tip_y=-INF
				var max_step=0.
				var worst=""
				var prev=[]
				var framed=true
				for frame in steps+1:
					count+=1
					view.scrub(frame*view.duration/steps)
					rig.force_update_all_bone_transforms()
					var grip=rig.get_bone_global_pose(rig.find_bone("Wrist_R"))*socket.transform
					for p in [grip.origin+grip.basis.y*.8,grip.origin-grip.basis.y*.86]:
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
				if floor_y<-.01:errors.append("shaft below floor "+key)
				if not framed:errors.append("staff outside frame "+key)
				print(key," shaft %.2f..%.2f m, max step %.1f "%[floor_y,tip_y,max_step],worst)
				if gpu and CASES.has(key) and (not male or key=="Spell2"):
					for t in CASES[key]:await capture(key,t)
				if gpu and key=="Idle4" and not male:await capture(key,3.)
		print("Male=",male," clips=",seen.size()," samples=",count)
		if seen.size()!=20:errors.append("coverage")
		for mode in [Gear.DUAL,Gear.SHIELD,Gear.STAFF]:
			view.change_mode(mode)
			if view.equipment.mode!=mode:errors.append("switch")
		if view.player.current_animation!="Soraka/Spell1":errors.append("return")
	view.free()
	print("Soraka checks: ",errors)
	quit(0 if errors.is_empty() else 1)
