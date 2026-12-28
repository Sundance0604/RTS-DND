shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D bm : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D clea : filter_linear_mipmap_anisotropic;
uniform sampler2D hmvy : filter_linear_mipmap_anisotropic;
uniform sampler2D msk : filter_linear_mipmap_anisotropic;
uniform sampler2D nm : filter_linear_mipmap_anisotropic;
uniform bool male=false;
uniform bool has_mask=true;
uniform bool has_base=false;
uniform sampler2D scales : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform int pattern=0;
#include "skin.gdshaderinc"
uniform vec3 lip_color : source_color=vec3(.616,.299,.315);
uniform vec3 brow_color : source_color=vec3(.217,.139,.103);

float oval(vec2 uv,vec2 center,vec2 radius) {
	return 1.-smoothstep(.26,1.,length((uv-center)/radius));
}

void fragment(){
	// Vanilla Atlas face maps are channel masks. They are not diffuse skin photos.
	vec4 c=texture(clea,UV);
	vec4 detail=texture(hmvy,UV);
	vec3 mask=has_mask ? texture(msk,UV).rgb : vec3(0.);
	vec4 n=texture(nm,UV);
	float brow=smoothstep(.06,.89,c.g);
	float lips=smoothstep(.15,.95,c.b);
	float cavity=1.-c.r;
	vec3 skin=skin_pigment(detail,mask.g,true);
	skin=mix(skin,lip_color,lips*(male ? .27 : .56));
	skin=mix(skin,brow_color,brow);
	vec2 mirrored=vec2(abs(UV.x-.5),UV.y);
	float socket=oval(mirrored,vec2(.13,.234),vec2(.113,.057));
	skin*=mix(vec3(1.),vec3(.72,.72,.79),socket);
	// Estimate oil distribution in Atlas UVs without a dedicated T-zone map.
	float tzone=max(oval(UV,vec2(.5,.148),vec2(.172,.092)),
		oval(UV,vec2(.5,.299),vec2(.071,.157)));
	tzone=max(tzone,oval(UV,vec2(.5,.533),vec2(.075,.054))*.55);
	if (has_base) skin=mix(skin,texture(bm,UV).rgb*.38,mask.r);
	float coverage=0.;
	vec2 slope=vec2(n.a,1.-n.g);
	if (pattern>0) {
		int tile=pattern-1;
		vec2 tile_uv=(clamp(UV,vec2(.001),vec2(.999))+vec2(float(tile%2),float(tile/2)))*.5;
		vec4 scale=texture(scales,tile_uv);
		vec2 bump=texture(relief,tile_uv).rg-.5;
		coverage=smoothstep(.06,.89,scale.a);
		skin=mix(skin,scale.rgb*vec3(.95,.76,.51),coverage);
		slope=clamp(slope+vec2(bump.x,-bump.y)*coverage*.92,vec2(.01),vec2(.99));
	}
	skin_weight=(1.-coverage)*(1.-brow)*(has_base ? 1.-mask.r : 1.);
	ALBEDO=skin*(1.-.36*cavity*skin_weight);
	AO=mix(.15,1.,c.a);
	contact=skin_occlusion(c.a);
	ROUGHNESS=mix(.533-.076*tzone,.387,lips)+.16*cavity+.16*brow+.06*socket;
	ROUGHNESS=mix(ROUGHNESS,.33,coverage);
	METALLIC=.38*coverage;
	SPECULAR=.29+.095*skin_weight+.17*coverage;
	NORMAL_MAP=vec3(slope,n.b);
	NORMAL_MAP_DEPTH=.83+.06*coverage;
}
