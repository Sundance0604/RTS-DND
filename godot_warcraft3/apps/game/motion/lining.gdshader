shader_type spatial;
render_mode cull_disabled;
uniform vec3 fabric : source_color = vec3(.08,.12,.17);
void fragment(){
	float weave=sin(UV.x*2700.)*cos(UV.y*2900.);
	ALBEDO=fabric*(.96+.04*weave);
	ROUGHNESS=.78;
	METALLIC=0.;
	RIM=.2;
	RIM_TINT=.7;
}
