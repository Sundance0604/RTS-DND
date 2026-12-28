shader_type spatial;
render_mode cull_disabled;
uniform sampler2D bm : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D pm : filter_linear_mipmap_anisotropic;
uniform sampler2D nm : filter_linear_mipmap_anisotropic;
uniform sampler2D msk : filter_linear_mipmap_anisotropic;
uniform bool masked=false;
uniform vec3 trim : source_color = vec3(1.);
uniform vec3 leather : source_color = vec3(1.);
uniform vec3 dye : source_color = vec3(1.);
uniform bool plain;
uniform bool hidden_skirt;
void fragment(){
	if(hidden_skirt) discard;
	vec3 physical=texture(pm,UV).rgb;
	vec4 normal=texture(nm,UV);
	float x=normal.r<.01 ? (normal.a>.99 ? .5 : normal.a) : normal.r;
	NORMAL_MAP=plain ? vec3(.5,.5,1.) : vec3(x,1.-normal.g,normal.b);
	vec3 tint=dye;
	if(masked){
		vec3 m=texture(msk,UV).rgb;
		tint=mix(vec3(1.),mix(mix(dye,trim,m.r),leather,m.b),.6);
	}
	ALBEDO=plain ? vec3(.14,.21,.29) : texture(bm,UV).rgb*tint;
	METALLIC=plain ? .72 : physical.r;
	ROUGHNESS=plain ? .4 : clamp(physical.g,.23,.96);
	AO=plain ? 1. : physical.b;
}
