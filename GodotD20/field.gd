extends Node3D

const Art = preload("res://art.gd")
var rng := RandomNumberGenerator.new()
var g := Art.new()

func radial(angle:float,r:float,h:=0.0) -> Vector3:
	return Vector3(cos(angle)*r,h,sin(angle)*r)

func pick(colors:Array) -> Color:
	return Color(colors[rng.randi_range(0,colors.size()-1)])

func _ready() -> void:
	rng.seed = 1215
	# A weathered flagstone circle. Marks are decorative, never path blockers.
	g.box(Vector3(0,-0.26,0),Vector3(80,0.4,80),Color("344d42"))
	for j in range(18):
		var n := 8 + j*4
		var r := j*0.55
		for i in n:
			var a := (i+0.5*(j%2))*TAU/n
			var tone := pick(["74825a","788760","73825c","7c8862","78845b","6e8058"])
			if j < 4 or j == 15 or j == 16:
				tone = pick(["a3977c","968d74","a89b7e","a0967d"])
			elif j > 16:
				tone = pick(["485c46","4f6143","536a48"])
			elif j % 4 == 0: tone = tone.darkened(0.045)
			g.sector(Vector3(0,-0.018,0),r,r+0.557,a,a+TAU/n+0.001,tone)
	for j in [8.27,8.74,9.30,2.23,1.86,0.72]:
		g.ring(Vector3.ZERO,j,0.045,Color("635e4e"),100)
		g.ring(Vector3.UP*0.005,j-0.05,0.028,Color("cbb790"),100)
	for i in 80:
		var a := TAU*i/80
		g.sector(Vector3(0,0.005,0),8.27,9.30,a,a+0.003,Color("595b4a"))
		if i%2 == 0:
			g.box(radial(a,8.98,0.005),Vector3(0.23,0.012,0.23),Color("786f58"),Vector3(0,-a+PI/4,0))
	for i in 16:
		var a := TAU*i/16
		var p := radial(a,1.79 if i%4 == 0 else (1.45 if i%2 == 0 else 1.0),0.012)
		var q := radial(a,0.12,0.012)
		g.tri(q,p,radial(a+0.35,0.56,0.012),Color("81785f"),Vector3.UP)
		g.tri(q,p,radial(a-0.35,0.56,0.012),Color("c3b08a"),Vector3.UP)
	g.ring(Vector3(0,0.015,0),0.29,0.12,Color("615e50"))
	for j in 1200:
		var a := rng.randf_range(0,TAU)
		var r := sqrt(rng.randf())*8.2
		if r < 2.3: continue
		var p := radial(a,r,0.001)
		var s := rng.randf_range(0.015,0.075)
		var c := pick(["62784e","95a36c","8d9b62","606f48"])
		g.tri(p+Vector3(-s,0,0),p+Vector3(0,0,s),p+Vector3(s*1.7,0,0),c,Vector3.UP)
		if j%5 == 0:
			g.tri(p,p+Vector3(s*0.45,s*1.6,0),p+Vector3(s*0.9,0,s),c.lightened(0.14),Vector3.BACK)
	for j in 165:
		var p := radial(rng.randf_range(0,TAU),rng.randf_range(9.42,16.9))
		var s := rng.randf_range(0.14,0.6)
		g.ball(p,Vector3(s,s*0.6,s*0.84),pick(["475849","60724b","374f44","58604e","6b705b"]),6,3)
	for j in 85:
		var a := rng.randf_range(0,TAU)
		var p := radial(a,rng.randf_range(11.3,18.5))
		if absf(p.x) > 9.0 and absf(p.z)<2.2: continue
		var h := rng.randf_range(1.9,4.2)
		g.rod(p,p+Vector3.UP*h*0.56,h*0.065,h*0.046,Color("4d4035"),6)
		var pine := pick(["1e473e","2c5242","254838","385e41"])
		for branch in 3:
			g.rod(p+Vector3.UP*h*(0.16+branch*0.205),p+Vector3.UP*h*(0.69+branch*0.18),h*(0.32-branch*0.053),0.0,pine.lightened(branch*0.057),7)
	for side in [-1,1]:
		standard(side)
		for z in [-1,1]:
			var p := Vector3(8.6*side,0,4.6*z)
			g.box(p,Vector3(0.82,0.26,0.82),Color("615e53"))
			g.box(p+Vector3.UP*0.42,Vector3(0.54,0.72,0.54),Color("857d69"))
			g.rod(p+Vector3.UP*0.73,p+Vector3.UP*1.02,0.25,0.44,Color("514638"))
			g.rod(p+Vector3.UP*1.02,p+Vector3.UP*1.65,0.27,0.01,Color("ff9b39"),6)
			g.rod(p+Vector3.UP*1.04,p+Vector3.UP*1.37,0.295,0.02,Color("ffe07a"),6)
	g.bake(self,"Glen")
	g = null

func standard(side:int) -> void:
	var p := Vector3(10.0*side,0,-0.3)
	var gold := Color("d3ad61")
	var dye := Color("145db5" if side < 0 else "b32f35")
	g.rod(p,p+Vector3.UP*2.88,0.065,0.065,Color("60492c"))
	g.rod(p+Vector3.UP*2.8,p+Vector3.UP*3.17,0.15,0.01,gold)
	g.box(p+Vector3(0,2.67,0),Vector3(1.6,0.085,0.085),gold)
	g.box(p+Vector3(0,2.0,0.065),Vector3(1.23,1.24,0.06),dye)
	g.tri(p+Vector3(-0.615,1.39,0.09),p+Vector3(0.615,1.39,0.09),p+Vector3(0,0.87,0.09),dye,Vector3.BACK)
	for i in [-1,1]:
		g.box(p+Vector3(i*0.54,2,0.11),Vector3(0.042,1.19,0.02),gold)
	g.box(p+Vector3(0,2,0.115),Vector3(0.43,0.43,0.035),gold,Vector3(0,0,PI/4))
	g.box(p+Vector3(0,2,0.14),Vector3(0.21,0.21,0.05),dye,Vector3(0,0,PI/4))
