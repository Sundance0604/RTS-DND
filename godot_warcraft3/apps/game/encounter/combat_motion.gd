extends RefCounted
## A bound clip always advances in source seconds. Orders interrupt the recovery
## through a blend; the simulator never speeds up a clip to fit its cooldown.
const B = preload("battle.gd")
const Kit = preload("loadout.gd")
const TO_RUN = {
	"Attack1":["Attack1_to_Run_1",0.73],"Attack2":["Attack2_to_Run_1",0.90],
	"Spell3":["Spell3_To_Run",0.75],"Spell4_Dash1":["Spell4_Dash1_to_run",0.60]
}
const TO_IDLE = {"Attack1":"Attack1_To_Idle","Attack2":"Attack2_To_Idle","Spell1_0":"Spell1_To_Idle","Spell3":"Spell3_To_Idle","Spell4_Dash1":"Spell4_Dash1_to_idle"}
enum { REST, TRAVEL, MOVE, EXIT_RUN, EXIT_IDLE, FALL }
var player:AnimationPlayer
var prefix:String
var state:=REST
var clip:=""
var serial:=-1
var run_time:=0.0
var stop_grace:=0.0
var pending_hit:=false
var yaw:=0.0

func _init(p:AnimationPlayer,library:String) -> void:
	player=p
	prefix=library

func reset(f:B.Fighter) -> void:
	player.stop()
	yaw=f.facing.angle()
	clip=""
	state=REST
	serial=-1
	run_time=0.0
	stop_grace=0.0
	pending_hit=false

func play(next:String,kind:int,blend:float,offset:=0.0) -> void:
	if state==TRAVEL and player.is_playing(): run_time=player.current_animation_position
	if not player.has_animation(prefix+next): next="Idle1"
	# Two skills can use the same clip. An alternate library key lets Godot
	# blend its outgoing pose into a fresh start without rewinding that pose.
	var key:=prefix+next
	if player.current_animation==key:
		if not player.has_animation_library("Repeat"):
			player.add_animation_library("Repeat",AnimationLibrary.new())
		var aliases:=player.get_animation_library("Repeat")
		if not aliases.has_animation(next): aliases.add_animation(next,player.get_animation(key))
		key="Repeat/"+next
	player.play(key,blend if clip!="" else 0.0,1.0)
	clip=next
	state=kind
	if offset>0.0:
		player.seek(minf(offset,player.current_animation_length),true)
	else:
		player.advance(0.0)

func ground(f:B.Fighter,walking:bool) -> void:
	if walking:
		var run:="Run_Base1" if f.role in [B.ROGUE,B.RANGER] else "Run"
		if f.role==B.WARRIOR and f.has(B.POWER_HIT): run="Spell2_Run"
		if state==TRAVEL and clip==run: return
		var phase:=player.current_animation_position if state==TRAVEL else run_time
		play(run,TRAVEL,0.13,fmod(phase,player.get_animation(prefix+run).length))
	else:
		var idle:="Spell2_Idle" if f.role==B.WARRIOR and f.has(B.POWER_HIT) else "Idle1"
		if state==REST and clip==idle: return
		# Desynchronise breathing for units sharing a rig, including on deployment.
		var phase:=fmod(0.317*f.id,player.get_animation(prefix+idle).length)
		play(idle,REST,0.18,phase)

func recover(f:B.Fighter,walking:bool) -> void:
	var playing:=player.is_playing()
	var t:=player.current_animation_position if playing else 0.0
	var left:=player.current_animation_length-t if playing else 0.0
	if state==MOVE and f.role in [B.ROGUE,B.RANGER]:
		if walking and TO_RUN.has(clip):
			var exit:Array=TO_RUN[clip]
			if absf(t-exit[1])<0.11:
				# The outgoing and entry poses already match. Finish the blend
				# before the authored spin passes the opposite orientation.
				play(exit[0],EXIT_RUN,0.033)
				return
		elif not walking and left<=0.05 and TO_IDLE.has(clip):
			play(TO_IDLE[clip],EXIT_IDLE,0.08)
			return
	if state==EXIT_RUN and walking and left>0.14: return
	if state in [MOVE,EXIT_IDLE] and not walking and left>0.14:
		# A completed strike can follow through past the gameplay recovery.
		return
	ground(f,walking)

func update(f:B.Fighter,dt:float,subframe:float,finished:bool) -> void:
	var heading:=f.facing.angle()
	if f.hp<=0:
		if state!=FALL: play("Death",FALL,0.09,f.dead_time)
		elif dt>0 and player.is_playing(): player.advance(dt)
		return
	if clip=="": ground(f,false)
	if dt<=0: return
	if finished:
		recover(f,false)
		if player.is_playing(): player.advance(dt)
		return
	if f.stun>0 or f.has(B.HOLD): return
	# Keep the collision heading exact, but turn the visible rig over several
	# frames when a targeted spell changes the heading in a single tick.
	var delta:=angle_difference(yaw,heading)
	yaw+=clampf(delta*(1.0-exp(-34.0*dt)),-dt*18.0,dt*18.0)
	var moving:=f.velocity.length_squared()>1.0
	if moving: stop_grace=0.075
	else: stop_grace=maxf(0.0,stop_grace-dt)
	var walking:=moving or (stop_grace>0 and state in [TRAVEL,EXIT_RUN])
	var winding:=f.preparing!=B.NONE or f.victim!=B.NONE
	var active:=winding or f.pose>0.0
	var cancelled:=pending_hit and not active
	pending_hit=winding
	if active and serial!=f.motion_id:
		serial=f.motion_id
		stop_grace=0.0
		var skill:=f.preparing if f.preparing!=B.NONE else f.casting
		var next:String=Kit.CAST[skill] if skill!=B.NONE else B.ATTACK_MARKERS[f.role][f.attack_index][0]
		play(next,MOVE,0.095,f.motion_age+subframe)
		return
	if cancelled:
		ground(f,walking)
	elif state==MOVE and active and (winding or not moving):
		# The strike can wait at its contact frame for facing to catch up.
		if player.is_playing():
			player.advance(clampf(f.motion_age+subframe-player.current_animation_position,0.0,dt+0.00001))
		return
	elif state in [MOVE,EXIT_RUN,EXIT_IDLE]:
		recover(f,walking)
	else:
		ground(f,walking)
	if player.is_playing(): player.advance(dt)
