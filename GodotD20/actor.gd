extends Node3D

const Art = preload("res://art.gd")
const Battle = preload("res://battle.gd")
const STEEL = Color("b1c3cc")
const LIGHT = Color("eef3e8")
const GOLD = Color("efba58")
const DARK = Color("232735")
const BOOT = Color("51372a")
const SKIN = Color("e8a367")

var dye: Color
var trim: Color
var cloak: Color
var torso: MeshInstance3D
var weapon: MeshInstance3D
var feet: Array[MeshInstance3D] = []
var shadow: MeshInstance3D
var walk_phase := 0.0

func build(role:int,side:int) -> void:
	dye = Color("1973dc" if side == 0 else "ce303e")
	trim = Color("56d4ff" if side == 0 else "ff895f")
	cloak = Color("22468c" if side == 0 else "922039")
	var g := Art.new()
	var w := Art.new()
	if role != 3:
		for i in [-1,1]:
			var foot := Art.new()
			foot.box(Vector3(0,-0.16,0),Vector3(0.21,0.34,0.23),DARK)
			foot.box(Vector3(0,-0.33,0.055),Vector3(0.24,0.20,0.36),BOOT)
			foot.box(Vector3(0,-0.28,0.18),Vector3(0.235,0.09,0.08),GOLD if role == 0 else cloak)
			feet.append(foot.bake(self,"Boot"))
			feet[-1].position = Vector3(i*0.155,0.46,0)
		g.rod(Vector3(0,0.42,0),Vector3(0,1.1,0),0.30,0.37,dye)
		g.rod(Vector3(0,0.57,0),Vector3(0,0.7,0),0.348,0.354,BOOT)
		g.box(Vector3(0,0.64,0.341),Vector3(0.15,0.13,0.055),GOLD)
		g.box(Vector3(0,0.79,-0.34),Vector3(0.62,0.83,0.10),cloak,Vector3(0.3,0,0))
		g.box(Vector3(0,0.41,-0.46),Vector3(0.61,0.07,0.12),GOLD if role!=2 else dye)
	match role:
		0:
			for i in [-1,1]:
				g.ball(Vector3(i*0.40,1.04,0),Vector3(0.295,0.25,0.33),GOLD)
				g.ball(Vector3(i*0.42,1.10,0),Vector3(0.265,0.21,0.32),dye)
				g.rod(Vector3(i*0.52,0.82,0.04),Vector3(i*0.5,1.0,0.01),0.14,0.17,STEEL)
			g.ball(Vector3(0,1.42,0),Vector3(0.406,0.41,0.40),STEEL,10,6)
			g.box(Vector3(0,1.38,0.339),Vector3(0.58,0.21,0.12),DARK)
			g.box(Vector3(0,1.40,0.405),Vector3(0.47,0.044,0.025),trim)
			g.box(Vector3(0,1.38,0.417),Vector3(0.069,0.26,0.048),GOLD)
			g.rod(Vector3(0,1.47,0),Vector3(0,1.55,0),0.43,0.43,GOLD,10)
			g.ball(Vector3(0,1.82,-0.055),Vector3(0.108,0.21,0.41),dye)
			g.rod(Vector3(0,1.91,-0.28),Vector3(0,1.56,-0.62),0.13,0.046,cloak)
			for i in [-1,1]:
				g.rod(Vector3(0.51,0.88,0.38+i*0.045),Vector3(0.51,0.88,0.43+i*0.045),0.43,0.43,GOLD,8)
			g.rod(Vector3(0.51,0.88,0.495),Vector3(0.51,0.88,0.54),0.364,0.364,cloak)
			g.box(Vector3(0.51,0.88,0.57),Vector3(0.295,0.295,0.072),GOLD,Vector3(0,0,PI/4))
			w.rod(Vector3(0,-0.45,0),Vector3(0,0.61,0),0.062,0.062,BOOT)
			w.box(Vector3(0,0.54,0),Vector3(0.32,0.31,0.57),STEEL)
			for i in [-1,1]:
				w.box(Vector3(0,0.54,i*0.26),Vector3(0.40,0.38,0.095),GOLD)
			w.box(Vector3(0,0.54,0),Vector3(0.36,0.345,0.14),cloak)
		1:
			g.rod(Vector3(0,0.12,0),Vector3(0,0.72,0),0.48,0.30,cloak,10)
			g.rod(Vector3(0,0.14,0),Vector3(0,0.21,0),0.48,0.47,GOLD,10)
			g.ball(Vector3(0,1.29,0),Vector3(0.30,0.31,0.31),SKIN)
			g.rod(Vector3(0,0.73,0.42),Vector3(0,1.25,0.26),0.05,0.26,LIGHT,7)
			for i in [-1,1]:
				g.rod(Vector3(i*0.29,1.06,0),Vector3(i*0.48,0.88,0.20),0.16,0.2,dye)
				g.ball(Vector3(i*0.49,0.88,0.28),Vector3.ONE*0.114,SKIN)
			g.rod(Vector3(0,1.46,0),Vector3(0,1.54,0),0.57,0.57,GOLD,12)
			g.rod(Vector3(0,1.53,0),Vector3(0,1.93,0),0.53,0.18,dye,12)
			g.rod(Vector3(0,1.64,0),Vector3(0,1.71,0),0.46,0.40,cloak,12)
			g.rod(Vector3(0,1.91,0),Vector3(0.12,2.23,-0.22),0.20,0.014,dye,10)
			g.ball(Vector3(0,1.7,0.40),Vector3(0.094,0.126,0.083),GOLD,5,3)
			w.rod(Vector3(0,-0.86,0),Vector3(0,0.79,0),0.054,0.043,BOOT)
			w.rod(Vector3(0,0.62,0),Vector3(0,0.84,0),0.055,0.165,GOLD)
			w.ball(Vector3(0,1.0,0),Vector3(0.16,0.235,0.16),trim,6,4)
			w.ring(Vector3(0,0.96,0),0.211,0.038,GOLD,12)
		2:
			g.ball(Vector3(0,1.37,-0.06),Vector3(0.395,0.412,0.413),cloak,10,6)
			g.rod(Vector3(0,1.61,-0.04),Vector3(0,1.74,-0.48),0.27,0.03,dye)
			g.ball(Vector3(0,1.32,0.22),Vector3(0.30,0.31,0.2),DARK)
			for i in [-1,1]:
				g.box(Vector3(i*0.13,1.39,0.406),Vector3(0.139,0.038,0.024),trim,Vector3(0,0,i*0.16))
				g.rod(Vector3(i*0.3,1.03,0),Vector3(i*0.49,0.91,0.27),0.16,0.11,DARK)
			g.rod(Vector3(0,1.05,0),Vector3(0,1.19,0.09),0.38,0.39,dye)
			g.rod(Vector3(-0.1,1.16,-0.2),Vector3(-0.26,0.91,-0.91),0.146,0.052,trim,5)
			for i in [0,1]:
				var h := Vector3(i*1.02,0,0)
				w.rod(h+Vector3(0,-0.08,0.08),h+Vector3(0,0.19,0.69),0.11,0.005,LIGHT,4)
				w.box(h+Vector3(0,0,0.09),Vector3(0.29,0.077,0.08),GOLD)
		3:
			for i in 5:
				g.rod(Vector3(0,i*0.22,0),Vector3(0,i*0.22+0.27,0),0.14+i*0.052,0.31+i*0.045,dye.lerp(Color("6de4eb"),i*0.165),9)
			g.ball(Vector3(0,1.27,0),Vector3(0.29,0.32,0.29),Color("83edef"))
			for i in [-1,1]:
				g.ball(Vector3(i*0.44,0.95,0.23),Vector3(0.23,0.24,0.22),trim)
				g.box(Vector3(i*0.115,1.28,0.26),Vector3(0.12,0.07,0.06),DARK)
			w.ball(Vector3.ZERO,Vector3.ONE*0.113,LIGHT,6,4)
	torso = g.bake(self,"Body")
	weapon = w.bake(torso,"Weapon")
	weapon.position = Vector3(-0.53,0.9,0.29)
	var disk := Art.new()
	disk.ring(Vector3.ZERO,0.52,0.046,trim,32)
	shadow = disk.bake(self,"Team",false)
	shadow.position.y = 0.03

func sync(f,clock:float,dt:float) -> void:
	visible = f.hp > 0 or f.dead_time < 0.48
	if not visible: return
	position = Vector3(f.pos.x/100.0,0,-f.pos.y/100.0)
	# Movement and attacks now turn in simulation time. Do not turn twice.
	rotation.y = atan2(f.facing.x,-f.facing.y)
	if f.velocity.length() > 1:
		walk_phase += dt*13
	else:
		walk_phase = 0
	var stride := sin(walk_phase)
	for i in feet.size(): feet[i].rotation.x = (1.0 if i else -1.0)*stride*0.58
	var swing := sin(clampf(f.pose/Battle.ATTACK_DURATION,0,1)*PI)
	torso.position.y = absf(stride)*0.076+sin(clock*3.1+f.id)*0.017
	torso.rotation.x = 0.12*swing - 0.14*f.flash/0.17
	torso.rotation.y = -0.26*swing
	weapon.rotation.x = (0.0 if f.role == 2 else 0.14)+swing*(0.27 if f.role == 2 else 1.31)
	weapon.position.z = 0.29+swing*0.27
	rotation.z = minf(1.45,f.dead_time*4.0) if f.hp <= 0 else 0.0
	shadow.visible = f.hp > 0
