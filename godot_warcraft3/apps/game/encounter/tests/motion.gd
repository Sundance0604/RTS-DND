extends SceneTree
## Checks actual AnimationPlayer time against the 60 Hz duel clock.
const B=preload("../battle.gd")
const Actor=preload("../actor.gd")
const Pack=preload("../skin.gd")
const DT:=1.0/60.0
var failures:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",label)

func _initialize():
	call_deferred("run")

func run():
	var pack:=Pack.new()
	for face in [0,1,4,6,8,10,12,13]:
		var sim:=B.new()
		sim.configure([[B.member(face)],[B.member(0)]])
		sim.next_ai=1000
		var f:=sim.units[0]
		var target:=sim.units[1]
		target.order="stop"
		target.hp=10000
		f.pos=Vector2.ZERO
		target.pos=Vector2(110,0)
		var actor:=Actor.new()
		root.add_child(actor)
		actor.build(pack,f.role,0,face)
		if not actor.motion:
			check(false,"missing local motion "+str(face))
			actor.free()
			continue
		var player:=actor.player
		actor.sync(f,0)
		sim.paused=false
		var contacts:=0
		var tails:=0
		var previous:=-1
		var samples:=0
		var markers:Array=B.ATTACK_MARKERS[f.role]
		var first:String=actor.library+"Attack1"
		for frame in 480:
			var was_attacking:=f.victim!=B.NONE
			sim.tick(DT)
			actor.sync(f,DT)
			if f.victim!=B.NONE and previous!=f.motion_id:
				previous=f.motion_id
				check(actor.action==actor.library+markers[contacts%markers.size()][0],"variant "+actor.action)
			if was_attacking and f.victim==B.NONE:
				var marker:float=markers[contacts%markers.size()][1]
				check(absf(player.current_animation_position-marker)<0.001,"contact "+actor.action)
				contacts+=1
			if actor.action==first and f.motion_age>0.6 and f.motion_age<0.81:
				tails+=1
				if absf(player.current_animation_position-f.motion_age)<0.001: samples+=1
			if contacts==markers.size(): break
		check(contacts==markers.size(),"full attack cycle")
		check(tails>8 and samples==tails,"natural follow-through "+first)
		print("face ",face," ",first," contacts ",contacts," native tail ",samples,"/",tails)
		var at:=player.current_animation_position
		actor.sync(f,0.0)
		check(at==player.current_animation_position,"paused")
		sim.command(0,"move",Vector2(500,40))
		for j in 15:
			sim.tick(DT)
			actor.sync(f,DT)
		check("Run" in actor.action,"retreat from recovery")
		var gait:=actor.action
		f.velocity=Vector2.ZERO
		actor.sync(f,DT)
		check(actor.action==gait,"one stationary tick keeps stride")
		if f.role==B.MAGE:
			# Check repeat casts with native windups after the instant charges.
			f.used_spells={B.ICE:true,B.MAGIC:true}
			# Ice and magic missile share Spell1. Restart from a blended pose.
			for skill in [B.ICE,B.MAGIC]:
				sim.command(f.id,"cast",target.pos,1 if skill==B.MAGIC else -1,skill)
				var windup_ticks:=roundi(B.WINDUP[skill]/DT)
				for j in range(windup_ticks+1):
					sim.tick(DT)
					actor.sync(f,DT)
				check(f.casting==skill and actor.action=="Soraka/Spell1" and absf(player.current_animation_position-windup_ticks*DT)<0.001,"consecutive spell clock at release")
				check(is_equal_approx(player.get_playing_speed(),1.0),"native cast rate")
			# The previous basic attack's timer keeps running during both spells.
			for j in 24:
				sim.tick(DT)
				actor.sync(f,DT)
				if f.victim!=B.NONE: break
			check(f.victim==target.id and actor.action==first,"resume basic attack after casting")
		if f.role==B.ROGUE:
			actor.action=""
			f.motion_age=0.0
			f.velocity=Vector2.ZERO
			f.attack_index=0
			f.pose=0.4
			f.casting=B.NONE
			actor.sync(f,DT)
			f.pose=0.0
			for j in 46: actor.sync(f,DT)
			var rig:Skeleton3D=actor.body.get_node("Skeleton3D")
			var hip:=rig.find_bone("Root_M")
			var rotation:=rig.get_bone_pose_rotation(hip)
			var peak:=0.0
			f.velocity=Vector2.RIGHT*300
			for j in 15:
				actor.sync(f,DT)
				if j==0: check(actor.action=="Akali/Attack1_to_Run_1","authored run exit")
				var next:=rig.get_bone_pose_rotation(hip)
				peak=maxf(peak,rotation.angle_to(next))
				rotation=next
			check(peak<deg_to_rad(75),"no single-frame flip during run exit")
		f.hp=0
		actor.sync(f,DT)
		for j in 36:
			sim.tick(DT)
			actor.sync(f,DT)
		check(actor.action==actor.library+"Death" and absf(player.current_animation_position-0.6)<0.001,"native death")
		actor.free()
	print("Motion assertions: ",checks,"  failures: ",failures)
	quit(1 if failures else 0)
