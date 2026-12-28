extends SceneTree
const Gear=preload("equipment.gd")
const Bow=preload("bow_string.gd")
var v
var s
var m
var inv
var totals={}
var worst={}
var failures=[]
## Capsule distances are conservative proxies, not skinned triangle tests.
func _initialize():call_deferred("run")

func bone(key):
	return inv*s.get_bone_global_pose(s.find_bone(key)).origin

func run():
	v=load("res://motion/preview.tscn").instantiate()
	root.add_child(v)
	v.change_mode(Gear.BOW,0)
	for male in [false,true]:
		if male:v.switch_body(true)
		v.set_group(0)
		v.choose(0)
		v.scrub(.2)
		var before=v.equipment.active.weapon.get_node("BowString").nock
		v.change_gear(v.selectors.weapon.selected,"weapon")
		s=v.equipment.rig
		var bow=v.equipment.active.weapon
		var ctrl=bow.get_node("BowString")
		if not ctrl.arrow.visible or ctrl.nock.distance_to(before)>.0001:
			failures.append("paused bow swap")
		var sock=s.get_node("SwordMount/Sword")
		m=s.get_node("BowDraw")
		var points=0
		var n=0
		var max_err=0.
		for g in v.pages.size():
			v.set_group(g)
			for i in v.pages[g][1].size():
				v.choose(i)
				var k=v.pages[g][1][i]
				var clip=v.player.get_animation(v.selected_clip)
				var cnt=roundi(60*v.duration)
				var errs={}
				var top=0.
				var last=""
				var prior={}
				var flying=false
				var latched=0
				var low=INF
				var high=-INF
				var drawn_high=-INF
				var pad=[0.,0.]
				var gap_t={}
				for j in cnt+1:
					var time=j*v.duration/cnt
					v.scrub(time)
					s.force_update_all_bone_transforms()
					n+=1
					var world=s.get_bone_global_pose(s.find_bone("Wrist_R"))*sock.transform*bow.transform
					inv=world.affine_inverse()
					var mark=m.position
					var relative=s.get_bone_global_pose(s.find_bone("Elbow_L")).origin.y-s.get_bone_global_pose(s.find_bone("Shoulder_L")).origin.y
					low=minf(low,relative)
					high=maxf(high,relative)
					if mark.x>.85:drawn_high=maxf(drawn_high,relative)
					var point=ctrl.nock
					var held=ctrl.arrow.visible and not ctrl.arrow.top_level
					if ctrl.arrow.top_level:flying=true
					var paths={"stringA":[Bow.TIP_A,point],"stringB":[point,Bow.TIP_B],"stave":[Vector3(-.025,.011,-.64),Vector3(-.025,.011,.64)]}
					if held:
						paths["arrow"]=[point,point-Vector3.RIGHT*.916]
						var tail=ctrl.arrow.transform*Vector3(-Bow.REAR,0,0)
						if tail.distance_to(point)>.001:failures.append(k+" tail")
						if mark.x>.85:
							points+=1
							latched+=1
							var mid=Vector3.ZERO
							for d in ["Index","Middle"]:
								mid+=bone(d+"Finger2_L").lerp(bone(d+"Finger3_L"),.76)*.5
							if mid.distance_to(point)>pad[0]:pad=[mid.distance_to(point),time]
							max_err=maxf(max_err,mid.distance_to(point))
					var head=bone("Head_M")
					var volumes={"head":[head,head+inv.basis*Vector3(0,.08,-.03),.11],"chest":[bone("Spine2_M"),bone("Chest_M"),.145],"bowarm":[bone("Elbow_R"),bone("Wrist_R"),.051],"Larm":[bone("Elbow_L"),bone("Wrist_L"),.05],"leg":[bone("Hip_L"),bone("Knee_L"),.087],"Rleg":[bone("Hip_R"),bone("Knee_R"),.087]}
					for area in volumes:
						var u=volumes[area]
						for part in paths:
							var pair=paths[part]
							var p=Geometry3D.get_closest_points_between_segments(pair[0],pair[1],u[0],u[1])
							var gap=p[0].distance_to(p[1])-u[2]
							var hit=part.trim_suffix("A").trim_suffix("B")+"-"+area
							if gap<-.003 and not (area=="bowarm" and part=="stave"):
								if gap<errs.get(hit,0.):gap_t[hit]=time
								errs[hit]=minf(errs.get(hit,0.),gap)
								totals[hit]=totals.get(hit,0)+1
								if gap<worst.get(hit,[0])[0]:worst[hit]=[snappedf(gap,.001),k,snappedf(time,.01),male]
					for key in ["Wrist_L","Wrist_R","Elbow_L","Shoulder_L","Shoulder_R","Elbow_R"]:
						var q=s.get_bone_pose_rotation(s.find_bone(key))
						if j>0:
							var angle=rad_to_deg(prior[key].angle_to(q))
							if angle>top:
								top=angle
								last=key+"@"+str(snappedf(time,.01))
						prior[key]=q
				if not male or not errs.is_empty():
					var log=[]
					for key in errs:log.append(key+str(roundi(errs[key]*1000))+"@"+str(snappedf(gap_t[key],.01)))
					print(k," ",roundi(top)," ",last," "," ".join(log)," pad %.1f @%.2f"%[pad[0]*1000.,pad[1]])
				if top>75.:failures.append(k+" arm flip")
				if k in ["Attack1","Attack2","Crit","Spell1_In","Spell1","Spell2","Spell4","Channel"]:
					if drawn_high>=0. or drawn_high==-INF:failures.append(k+" draw elbow")
					if k in ["Attack1","Attack2","Crit","Spell4"] and high-low>.18:failures.append(k+" elbow travel")
					print("  ",k," male=",male," highest drawn elbow %.1f cm, vertical span %.1f cm"%[100.*drawn_high,100.*(high-low)])
				if k in ["Attack1","Attack2","Crit","Spell1","Spell2","Spell4"]:
					if not flying or not latched:failures.append(k+" release")
					var t=clip.get_meta("release")+.08
					v.scrub(t)
					var first=ctrl.arrow.global_position
					v.scrub(0.)
					v.scrub(t)
					if first.distance_to(ctrl.arrow.global_position)>.0001:failures.append(k+" seek")
		if max_err>.009 or points==0:failures.append("finger pad distance")
		print("male=",male," frames=",n," full=",points," pad offset mm=",max_err*1000)
	if not totals.is_empty():failures.append("capsule overlap")
	print("contacts ",totals," worst ",worst)
	print("check ",failures.slice(0,8))
	v.free()
	quit(0 if failures.is_empty() else 1)
