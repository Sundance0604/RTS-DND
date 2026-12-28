extends Node3D
## LSFX light tracks only. A missing sprite material never becomes a placeholder.
var elapsed:=0.0
var duration:=0.0
var tracks:Array=[]
var phase:String

static func scalar(keys:Array,t:float) -> float:
	var start:=0.0
	var value:=float(keys[0][1])
	for key in keys:
		var stop:=float(key[0])
		var u:=minf(t,stop)-start
		if key.size()==5:
			value=((float(key[4])*u+float(key[3]))*u+float(key[2]))*u+float(key[1])
		elif stop>start:
			value=lerpf(value,float(key[1]),u/(stop-start))
		else:
			value=key[1]
		if t<=stop: break
		start=stop
	return value

static func rgb(keys:Array,t:float) -> Color:
	var c:=Color.BLACK
	var start:=0.0
	for key in keys:
		var v:Array=key[1]
		var next:=Color(v[0],v[1],v[2])
		var stop:=float(key[0])
		if start<stop and t<=stop: return c.lerp(next,(t-start)/(stop-start))
		c=next
		start=stop
	return c

func build(id:String,rows:Array) -> void:
	phase=id
	tracks=rows
	for row in rows:
		duration=maxf(duration,row.end)
		var light:=OmniLight3D.new()
		light.position=Vector3(row.offset[0],row.offset[1],row.offset[2])
		add_child(light)
	advance_fx(0.)

func advance_fx(delta:float) -> void:
	elapsed+=delta
	for i in tracks.size():
		var row:Dictionary=tracks[i]
		var light:=get_child(i) as OmniLight3D
		light.visible=elapsed>=row.start and elapsed<row.end
		if not light.visible: continue
		var t:float=(elapsed-row.start)/(row.end-row.start)
		light.light_color=rgb(row.color,t)
		light.omni_range=maxf(.001,scalar(row.radius,t)*row.base.radius)
		# Source intensity units are not Godot light energy. Use a single exposure scale.
		light.light_energy=maxf(0.,scalar(row.intensity,t)*row.base.power*.012)
