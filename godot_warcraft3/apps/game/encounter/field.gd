extends Node3D

const Art = preload("art.gd")
const B = preload("balance.gd")

func build(skin,source_only:=false) -> void:
	if source_only:
		# The rim is a tactical boundary, independent of the visible floor.
		pass
	elif skin.loadout.demo.enabled:
		var stage:Node3D=skin.loadout.demo.instantiate_slot("arena")
		if stage: add_child(stage)
		else: preload("showcase/court.gd").new().build(self,B.RADIUS*Wc3Coords.WORLD_SCALE)
	else: build_ground(skin)
	var radius := B.RADIUS * Wc3Coords.WORLD_SCALE
	var rim := Art.new()
	rim.ring(Vector3(0,0.015,0),radius,0.038,Color("ccb577"),144)
	for i in 48:
		var angle := i*TAU/48.0
		rim.sector(Vector3(0,0.018,0),radius+0.04,radius+(0.29 if i%4==0 else 0.15),angle-0.004,angle+0.004,Color("e1c88f"))
	rim.bake(self,"Arena edge")

func build_ground(skin) -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80,80)
	ground.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = preload("ground.gdshader")
	mat.set_shader_parameter("grass",skin.icons.get("grass"))
	mat.set_shader_parameter("dirt",skin.icons.get("dirt"))
	var radius := B.RADIUS * Wc3Coords.WORLD_SCALE
	mat.set_shader_parameter("radius",radius)
	ground.material_override = mat
	add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7128
	for i in 68:
		var tree := i%3!=0
		var model:Node3D = skin.instance("tree" if tree else "rock")
		if model == null: continue
		var angle := TAU*i/68.0 + rng.randf_range(-0.05,0.05)
		var r := radius + (rng.randf_range(3.1,6.0) if tree else rng.randf_range(0.95,2.2))
		model.position = Vector3(cos(angle)*r,-0.055,sin(angle)*r)
		model.rotation.y = angle
		model.scale *= rng.randf_range(0.72,1.21) if tree else rng.randf_range(0.38,0.79)
		add_child(model)
		for player in model.find_children("*","AnimationPlayer",true,false):
			if player.has_animation("Stand"):
				player.play("Stand")
				player.advance(0)
				player.pause()
