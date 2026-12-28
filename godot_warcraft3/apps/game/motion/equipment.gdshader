shader_type spatial;
render_mode cull_disabled;
uniform sampler2D bm : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nm : filter_linear_mipmap_anisotropic;
uniform sampler2D pm : filter_linear_mipmap_anisotropic;
uniform sampler2D msk : filter_linear_mipmap_anisotropic;
uniform bool has_bm=false;
uniform bool has_nm=false;
uniform bool has_pm=false;
uniform bool has_msk=false;
uniform bool handle=false;
uniform vec3 steel : source_color = vec3(.45,.56,.67);
uniform vec3 accent : source_color = vec3(.9,.67,.32);

void fragment(){
	vec3 color=handle ? vec3(.085,.04,.018) : steel;
	float roughness=.38;
	float metalness=handle ? .08 : .86;
	if(has_msk && !has_bm) {
		vec3 mask=texture(msk,UV).rgb;
		color=mix(steel,accent,mask.r);
		color=mix(color,vec3(.055,.039,.037),mask.b*(1.-mask.g));
	}
	if(has_bm) {
		color=texture(bm,UV).rgb;
	}
	if(has_pm){
		vec3 p=texture(pm,UV).rgb;
		metalness=p.r;
		roughness=clamp(p.g,.24,.9);
		AO=p.b;
	}
	if(has_nm){
		vec4 n=texture(nm,UV);
		float x=n.r;
		if(x<.01) {x=(n.a>.99)?.5:n.a;}
		NORMAL_MAP=vec3(x,1.-n.g,n.b);
	}
	ALBEDO=color;
	ROUGHNESS=roughness;
	METALLIC=metalness;
}
