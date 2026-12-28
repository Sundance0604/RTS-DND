shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D bm : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D msk : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 steel : source_color = vec3(.86,.90,1.);
uniform vec3 accent : source_color = vec3(.98,.69,.31);
uniform vec3 leather : source_color = vec3(.42,.21,.18);
uniform float dye_amount = 1.0;
uniform bool preview_untextured = false;

void fragment() {
	vec3 base = texture(bm,UV).rgb;
	vec3 physical = texture(pm,UV).rgb;
	vec3 mask = texture(msk,UV).rgb;
	vec3 metal_dye = mix(accent,steel,smoothstep(.05,.46,mask.b));
	vec3 dyed = mix(leather,metal_dye,smoothstep(.2,.85,mask.g));
	dyed = mix(dyed,accent,smoothstep(.65,.96,mask.r));
	// The brightest painted seams share the same region as the main plate.
	float inlay = smoothstep(.315,.61,base.g)*physical.r;
	dyed = mix(dyed,accent,inlay);
	vec3 albedo = base*mix(vec3(1.),dyed*1.28,dye_amount);
	float metalness = physical.r;
	float roughness = clamp(physical.g+.05,.28,.96);

	// The supplied BC7 normals have constant X (A=1, R=0). Preserve Y/Z.
	// Estimate the missing horizontal slope from neighbouring ridges and albedo.
	vec3 packed_n = texture(nm,UV).rgb;
	float ny = packed_n.g*2.-1.;
	float nz = packed_n.b*2.-1.;
	vec2 dx=vec2(1./float(textureSize(nm,0).x),0.);
	vec2 dy=dx.yx;
	float ridge = texture(nm,UV+dx+dy).g-texture(nm,UV-dx+dy).g
				-texture(nm,UV+dx-dy).g+texture(nm,UV-dx-dy).g;
	float slope = texture(bm,UV-dx).g-texture(bm,UV+dx).g;
	float nx = sqrt(max(0.,1.-ny*ny-nz*nz)) * clamp(5.*slope-4.*ridge,-1.,1.);
	vec3 tangent_n = normalize(vec3(nx,-ny,max(.08,nz)));
	if (preview_untextured) {
		albedo=vec3(.14,.21,.29);
		metalness=.72;
		roughness=.4;
		tangent_n=vec3(0.,0.,1.);
	}
	ALBEDO=albedo;
	NORMAL_MAP=tangent_n*.5+.5;
	METALLIC=metalness;
	ROUGHNESS=roughness;
	AO=preview_untextured?1.:physical.b;
}