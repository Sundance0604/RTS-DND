extends RefCounted
## Author in centimetres, facing +Z. Geometry shares a single rest skeleton.
## Each piece has a single draw surface. Vertex red encodes its material index.
var skeleton: Skeleton3D
var skin: Skin
var material: ShaderMaterial
var pivot := Vector3.ZERO
var basis := Basis.IDENTITY
var joint := 0
var blend_joint := -1
var blend_y := 0.0
var blend_width := 1.0
var verts := PackedVector3Array()
var norms := PackedVector3Array()
var colors := PackedColorArray()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var indices := PackedInt32Array()

func bind(bone: String, at := Vector3.ZERO, rotation := Basis.IDENTITY) -> void:
	joint = skeleton.find_bone(bone)
	pivot = at
	basis = rotation
	blend_joint = -1

func blend(lower: String, y: float, width: float) -> void:
	blend_joint = skeleton.find_bone(lower)
	blend_y = y
	blend_width = width

func vertex(p: Vector3, n: Vector3, m: int) -> void:
	var v := pivot + basis * p
	verts.append(v)
	norms.append(basis * n.normalized())
	colors.append(Color(float(m) / 255.0, 0, 0))
	var t := 0.0 if blend_joint < 0 else 1.0 - smoothstep(blend_y-blend_width, blend_y+blend_width, v.y)
	bones.append(joint)
	bones.append(maxi(0, blend_joint))
	bones.append(0)
	bones.append(0)
	weights.append(1.0 - t)
	weights.append(t)
	weights.append(0.0)
	weights.append(0.0)

func finish(label: String) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var geo := ArrayMesh.new()
	geo.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = geo
	node.material_override = material
	node.skin = skin
	node.skeleton = NodePath("..")
	node.extra_cull_margin = 150.0
	skeleton.add_child(node)
	verts = PackedVector3Array()
	norms = PackedVector3Array()
	colors = PackedColorArray()
	bones = PackedInt32Array()
	weights = PackedFloat32Array()
	indices = PackedInt32Array()
	return node

func tri(a:int,b:int,c:int) -> void:
	indices.append(a)
	indices.append(b)
	indices.append(c)

func flat(a:Vector3,b:Vector3,c:Vector3,m:int) -> void:
	var n := (b-a).cross(c-a)
	var base := verts.size()
	vertex(a,n,m)
	vertex(b,n,m)
	vertex(c,n,m)
	tri(base,base+2,base+1)

# Surface of rings, wound clockwise from outside. The first row is at the bottom.
func grid(rows:Array, m:int, wrap:=true, cap:=false) -> void:
	var count:int = rows[0].size()
	var start := verts.size()
	for j in rows.size():
		var row:Array = rows[j]
		for i in count:
			var next := (i+1)%count if wrap else mini(i+1,count-1)
			var prev := (i-1+count)%count if wrap else maxi(i-1,0)
			var du:Vector3 = row[next]-row[prev]
			var dv:Vector3 = rows[mini(j+1,rows.size()-1)][i]-rows[maxi(j-1,0)][i]
			vertex(row[i],du.cross(dv),m)
			if j>0 and next!=i:
				var a := start+j*count+i
				var b := start+j*count+next
				tri(a-count,a,b)
				tri(a-count,b,b-count)
	if cap:
		for i in range(1,count-1):
			flat(rows[0][0],rows[0][i],rows[0][i+1],m)
			flat(rows[-1][0],rows[-1][i+1],rows[-1][i],m)

# Section fields are height, width radius, depth radius, optional z, x and front drop.
func loft(m:int, sections:Array, count:=32) -> void:
	var rows := []
	for s in sections:
		var row := []
		for i in count:
			var a := TAU*i/count
			var c := cos(a)
			var y:float = s[0] - (s[5]*pow(maxf(c,0),4) if s.size()>5 else 0.0)
			row.append(Vector3(sin(a)*s[1]+(s[4] if s.size()>4 else 0), y, c*s[2]+(s[3] if s.size()>3 else 0)))
		rows.append(row)
	grid(rows,m,true,true)

func oval(m:int,p:Vector3,r:Vector3,rot:=Basis.IDENTITY,count:=20) -> void:
	var rows := []
	for j in 13:
		var b := lerpf(-1.569,1.569,j/12.0)
		var row := []
		for i in count:
			var a := TAU*i/count
			row.append(p + rot * (r*Vector3(sin(a)*cos(b),sin(b),cos(a)*cos(b))))
		rows.append(row)
	grid(rows,m)

func line(m:int,points:Array,radius:float,sides:=8) -> void:
	var rows := []
	var axis := Vector3.ZERO
	for i in points.size():
		var tangent:Vector3 = (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		if i==0:
			axis = Vector3.BACK if absf(tangent.z)<0.92 else Vector3.RIGHT
		var u := tangent.cross(axis).normalized()
		axis = u.cross(tangent)
		var row := []
		for j in sides:
			var angle := TAU*j/sides
			row.append(points[i]+radius*(sin(angle)*u+cos(angle)*axis))
		rows.append(row)
	grid(rows,m,true,true)

# Stamped metal with a raised ridge at its centre. Outline may be concave.
func relief(m:int,outline:Array,peak:Vector3) -> void:
	for i in outline.size():
		var a:Vector3 = outline[i]
		var b:Vector3 = outline[(i+1)%outline.size()]
		if (a-peak).cross(b-peak).z>0: flat(peak,a,b,m)
		else: flat(peak,b,a,m)

func gem(m:int,p:Vector3,w:float,h:float,rise:float) -> void:
	relief(m,[p+Vector3.UP*h,p+Vector3.RIGHT*w,p+Vector3.DOWN*h,p+Vector3.LEFT*w],p+Vector3.BACK*rise)
