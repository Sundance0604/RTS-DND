extends RefCounted
## A small flat-shaded mesh builder. All static details in one batch per mesh.
var st := SurfaceTool.new()
var mat := StandardMaterial3D.new()

func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.93

func bake(parent:Node3D, title:String, lit:=true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = title
	if not lit: mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st.set_material(mat)
	m.mesh = st.commit()
	parent.add_child(m)
	return m

func tri(a:Vector3,b:Vector3,c:Vector3,col:Color,out:Vector3) -> void:
	var normal := (b-a).cross(c-a).normalized()
	if normal.is_zero_approx(): return
	var reverse := normal.dot(out) >= 0
	st.set_normal(normal if reverse else -normal)
	st.set_color(col)
	st.add_vertex(a)
	st.add_vertex(c if reverse else b)
	st.add_vertex(b if reverse else c)

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,col:Color,out:Vector3) -> void:
	tri(a,b,c,col,out)
	tri(a,c,d,col,out)

func box(p:Vector3,size:Vector3,col:Color,rot:=Vector3.ZERO) -> void:
	var basis := Basis.from_euler(rot)
	for i in 3:
		var u := basis[(i+1)%3]*size[(i+1)%3]*0.5
		var v := basis[(i+2)%3]*size[(i+2)%3]*0.5
		for side in [-1,1]:
			var n:Vector3 = basis[i]*side
			var mid := p+n*size[i]*0.5
			quad(mid-u-v,mid+u-v,mid+u+v,mid-u+v,col,n)

func rod(a:Vector3,b:Vector3,r:float,s:float,col:Color,n:=8) -> void:
	var w := (b-a).normalized()
	var u := w.cross(Vector3.RIGHT if absf(w.x)<0.9 else Vector3.FORWARD).normalized()
	var v := w.cross(u)
	var prev := u
	for i in range(1,n+1):
		var angle := TAU*i/n
		var cur := u*cos(angle)+v*sin(angle)
		quad(a+prev*r,b+prev*s,b+cur*s,a+cur*r,col,prev+cur)
		tri(a,a+prev*r,a+cur*r,col,-w)
		tri(b,b+prev*s,b+cur*s,col,w)
		prev = cur

func ball(p:Vector3,size:Vector3,col:Color,n:=8,layers:=5) -> void:
	for t in layers:
		var lat := PI*t/layers
		var end := PI*(t+1)/layers
		for i in n:
			var a := TAU*i/n
			var b := TAU*(i+1)/n
			var v1 := Vector3(cos(a)*sin(lat),cos(lat),sin(a)*sin(lat))*size
			var v2 := Vector3(cos(b)*sin(lat),cos(lat),sin(b)*sin(lat))*size
			var v3 := Vector3(cos(b)*sin(end),cos(end),sin(b)*sin(end))*size
			var v4 := Vector3(cos(a)*sin(end),cos(end),sin(a)*sin(end))*size
			quad(p+v1,p+v2,p+v3,p+v4,col,v1+v2+v3+v4)

func sector(p:Vector3,r:float,s:float,a:float,b:float,col:Color) -> void:
	var u := Vector3(cos(a),0,sin(a))
	var v := Vector3(cos(b),0,sin(b))
	quad(p+u*r,p+v*r,p+v*s,p+u*s,col,Vector3.UP)

func ring(p:Vector3,r:float,width:float,col:Color,n:=64) -> void:
	for i in n:
		sector(p,r-width*0.5,r+width*0.5,TAU*i/n,TAU*(i+1)/n,col)
