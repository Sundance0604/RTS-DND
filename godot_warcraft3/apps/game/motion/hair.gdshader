shader_type spatial;
render_mode cull_disabled;

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_atlas=false;
uniform vec3 base_color : source_color=vec3(.192,.122,.095);
uniform vec3 glint_color : source_color=vec3(.695,.505,.391);
varying float highlight;
varying vec3 direction;

float hash(float x) {
	x=fract(x*.1031);
	x*=x+33.33;
	return fract(x*(x+x));
}

void fragment() {
	// Longitudinal fibres and short flyaways live in each card's local UVs.
	float t=UV2.y;
	float seed=COLOR.a;
	float u=UV2.x+.021*sin(11.*t+seed*57.)+.008*sin(t*21.+seed*38.);
	float x=UV.x*1150.+seed*91.+sin(t*12.+seed*31.)*1.1;
	float band=hash(floor(x*.27)+17.);
	float strand=hash(floor(x)+23.);
	float fine=1.-smoothstep(.58,2.5,fwidth(x));
	float fibre=mix(.5,strand,fine);
	float edges=1.-smoothstep(.19,.52,abs(u-.5));
	float end=1.-smoothstep(.64+.21*band,1.,t);
	float density=edges*end*smoothstep(-.011,.07,t);
	float opacity=density*mix(.06,1.,band*.26+fibre*.74);
	float depth=mix(.61,1.26,band);
	float root=t;
	if (has_atlas) {
		vec4 masks=texture(atlas,UV);
		opacity=masks.a;
		depth=mix(.5,1.2,masks.g);
		root=masks.b;
		fibre=masks.r;
	}
	if (opacity<.32) discard;
	highlight=(fibre-.5)*.32+(seed-.5)*.16;
	NORMAL=FRONT_FACING ? NORMAL : -NORMAL;
	direction=BINORMAL;
	ALBEDO=base_color*mix(.55,1.15,smoothstep(.01,.56,root))*depth
		*mix(.5,1.68,fibre)*mix(.62,1.28,seed);
	ROUGHNESS=.52;
	SPECULAR=.106;
}

float lobe(vec3 dir,vec3 h,vec3 offset,float power) {
	float c=dot(normalize(dir+offset),h);
	return pow(max(0.,1.-c*c),power);
}

void light() {
	vec3 h=normalize(VIEW+LIGHT);
	float facing=dot(NORMAL,LIGHT);
	vec3 radiance=LIGHT_COLOR*ATTENUATION/PI;
	vec3 dir=normalize(direction);
	float diffuse=.28+.72*max(facing,0.);
	DIFFUSE_LIGHT+=radiance*diffuse;
	float broad=lobe(dir,h,NORMAL*(.18+highlight),18.);
	float sheen=lobe(dir,h,NORMAL*(-.075+highlight),72.);
	SPECULAR_LIGHT+=radiance*(.16+.84*max(facing,0.))*
		(glint_color*broad*.118+vec3(1.,.89,.81)*sheen*.039);
}
