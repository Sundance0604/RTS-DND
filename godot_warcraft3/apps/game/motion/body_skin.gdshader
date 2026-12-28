shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D clea : filter_linear_mipmap_anisotropic;
uniform sampler2D hmvy : filter_linear_mipmap_anisotropic;
uniform sampler2D nm : filter_linear_mipmap_anisotropic;
#include "skin.gdshaderinc"
uniform vec3 fabric : source_color=vec3(.12,.19,.27);
uniform vec3 trim : source_color=vec3(.88,.68,.35);
uniform bool base_layer=false;

void fragment(){
	// UV2 contains bind-pose metres. Garment edges move with the skin, even
	// where the artist's primary UVs cross islands or the pose twists.
	float x=abs(UV2.x);
	float y=UV2.y;
	float arm=x-mix(.213,.128,smoothstep(1.32,1.50,y));
	float collar=y-1.453-.035*smoothstep(.01,.087,x);
	float waist=y-1.066-.035*smoothstep(.01,.147,x);
	float opening=min(max(collar,arm),y-1.03);
	if(base_layer) {
		// Continuous opaque fabric across the torso and pelvis. The cut is
		// defined in rest space so the shorts stay put during lunges.
		float neckline=min(y-1.45-.057*smoothstep(.0,.105,x),.079-x);
		float armhole=x-mix(.21,.126,smoothstep(1.32,1.51,y));
		float hem=1.201+.009*smoothstep(.04,.16,x)-y;
		waist=y-1.079-.015*smoothstep(.025,.17,x);
		float leg=.739+.018*smoothstep(.05,.165,x)-y;
		opening=max(max(neckline,armhole),max(min(hem,waist),leg));
	}
	float aa=max(fwidth(opening),.00055);
	float exposed=smoothstep(-aa,aa,opening);
	float border=1.-smoothstep(.0015-aa,.0015+aa,abs(opening+.006));
	float band=1.-smoothstep(.014-aa,.014+aa,abs(opening+.014));
	float weave=sin(UV.x*2400.)*cos(UV.y*2600.);
	float thread=1.-smoothstep(.001,.003+aa,abs(x-.066-.023*cos(y*19.)));
	vec3 base=mix(fabric,vec3(.022,.028,.043),smoothstep(.01,.055,-waist));
	vec3 cloth=base*(.92+.05*weave+.18*thread)*(1.-.45*band);
	if(base_layer) {
		vec3 knit=mix(vec3(.025,.030,.041),fabric,.48);
		float elastic=1.-smoothstep(.024-aa,.024+aa,abs(waist+.024));
		cloth=knit*(1.+.04*weave-.32*max(band,elastic)+.22*border);
		border=0.;
	}
	// DXT5nm uses AG for tangent X/Y. CLEA alpha carries skin occlusion.
	vec4 c=texture(clea,UV);
	vec4 h=texture(hmvy,UV);
	vec4 n=texture(nm,UV);
	float cavity=1.-c.r;
	vec3 skin=skin_pigment(h,0.,false)*(1.-.36*cavity);
	skin_weight=exposed;
	ALBEDO=mix(mix(cloth,trim,border*.86),skin,exposed);
	ROUGHNESS=mix(.78-.46*border,.605+.14*cavity,exposed);
	SPECULAR=mix(.23,.385,exposed);
	METALLIC=.65*border*(1.-exposed);
	AO=mix(1.,mix(.15,1.,c.a),exposed);
	contact=skin_occlusion(mix(1.,c.a,exposed));
	NORMAL_MAP=vec3(n.a,1.-n.g,n.b);
	NORMAL_MAP_DEPTH=.76*exposed;
}
