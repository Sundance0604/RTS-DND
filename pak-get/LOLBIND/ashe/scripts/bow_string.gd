extends Node3D
## Coordinates in the fitted longbow mesh. The arrow shelf sits above the
## index knuckle, to the side of the riser. The string stays in its plane.
const TIP_A=Vector3(.1191,.011,.867)
const TIP_B=Vector3(.1191,.011,-.867)
const REST=.1191
const HEIGHT=.087
const OFFSET=.031
const REAR=.4677
const RADIUS=.00135
const SPEED=22.
const FLIGHT=.22
var skeleton:Skeleton3D
var marker:Node3D
var segments:Array[MeshInstance3D]=[]
var arrow:MeshInstance3D
var nock:=Vector3(REST,.011,HEIGHT)

func _ready():
	var node=get_parent()
	while node and not node is Skeleton3D:node=node.get_parent()
	skeleton=node
	marker=skeleton.get_node("BowDraw")

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("d8d2ba")
	for i in 2:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = RADIUS
		cylinder.bottom_radius = RADIUS
		cylinder.height = 1.0
		cylinder.radial_segments = 8
		cylinder.rings = 1
		var instance := MeshInstance3D.new()
		instance.mesh = cylinder
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		segments.append(instance)

func set_arrow(piece:MeshInstance3D):
	if is_instance_valid(arrow):arrow.free()
	arrow=piece
	add_child(arrow)
	arrow.visible=false

func pose_at(clip:Animation,time:float):
	var value=marker.position
	nock=Vector3(maxf(REST,value.y),lerpf(.011,OFFSET,value.z),HEIGHT)
	_set_segment(segments[0],TIP_A,nock)
	_set_segment(segments[1],TIP_B,nock)
	if not is_instance_valid(arrow):return
	# Sample flight from the clip, so pause, rewind, changing clips and
	# slow motion cannot advance the arrow independently of the character.
	var elapsed=time-float(clip.get_meta("release",INF))
	var flying=elapsed>=0. and elapsed<FLIGHT
	arrow.visible=flying or value.z>.97
	arrow.top_level=flying
	if flying:
		var launch:Transform3D=clip.get_meta("launch")
		launch.origin+=launch.basis.x*SPEED*elapsed
		arrow.global_transform=skeleton.global_transform*launch
	elif arrow.visible:
		arrow.transform=arrow_pose(nock)

static func arrow_pose(point:Vector3)->Transform3D:
	return Transform3D(Basis(Vector3.BACK,PI),point-Vector3.RIGHT*REAR)

func _set_segment(instance: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var delta := b - a
	var length := delta.length()
	if length < 0.0001:
		instance.visible = false
		return
	instance.visible = true
	var basis := Basis(Quaternion(Vector3.UP, delta / length))
	instance.transform = Transform3D(
		basis * Basis.from_scale(Vector3(1.0, length, 1.0)),
		(a + b) * 0.5)
