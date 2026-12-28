shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 steel : source_color = vec3(0.34,0.45,0.55);
uniform vec3 edging : source_color = vec3(0.86,0.58,0.25);
uniform vec3 leather : source_color = vec3(0.29,0.13,0.08);
uniform vec3 cloth : source_color = vec3(0.03,0.29,0.34);
uniform vec3 stone : source_color = vec3(0.1,0.9,0.95);
uniform float polish = 0.55;
varying vec3 pos;
varying flat int kind;

void vertex(){
	pos = VERTEX;
	kind = int(COLOR.r*255.0+0.5);
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031,0.1030,0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise3(vec3 p){
	vec3 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec2 v = vec2(0.,1.);
	return mix(
		mix(mix(hash(i), hash(i+v.yxx),f.x),mix(hash(i+v.xyx), hash(i+v.yyx),f.x),f.y),
		mix(mix(hash(i+v.xxy), hash(i+v.yxy),f.x),mix(hash(i+v.xyy), hash(i+v.yyy),f.x),f.y),f.z);
}
void fragment(){
	vec3 c = steel;
	if(kind==1) c = edging;
	if(kind==2) c = vec3(.038,.05,.073);
	if(kind==3) c = leather;
	if(kind==4) c = cloth;
	if(kind==5) c = vec3(.052,.041,.039);
	if(kind==6) c = vec3(.56,.261,.145);
	if(kind==7) c = vec3(.068,.033,.019);
	if(kind==8) c = vec3(.006,.008,.012);
	if(kind==9) c = stone;
	if(kind==10) c = vec3(.67,.71,.76);
	if(kind==11) c = vec3(.28,.068,.043);
	bool metal = kind<=2 || kind==10;
	float fleck = noise3(pos*3.5);
	float marbling = noise3(pos*.38);
	float grain = noise3(pos*vec3(.27,6.,.34));
	float rim = pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
	ROUGHNESS = .74;
	if(metal){
		METALLIC = .72;
		ROUGHNESS = clamp(.53-polish*.36 + .16*(marbling-.5)+.09*(grain-.5),.14,.68);
		vec3 r = reflect(-VIEW,NORMAL);
		float band = smoothstep(.24,.62,r.y)*.38+smoothstep(.65,.9,r.y)*.36;
		band += pow(max(0.,dot(r,normalize(vec3(-.88,.22,.44)))),14.)*.96;
		band += pow(max(0.,dot(r,normalize(vec3(.9,.28,.21)))),24.)*.62;
		band += .16*smoothstep(.75,1.,-r.y);
		EMISSION = c*(.05+band*(.36+polish)+rim*.48);
		c *= .82+.14*grain+.18*marbling+.08*fleck;
	}else if(kind==9){
		ROUGHNESS=.16;
		EMISSION = stone*(.56+rim);
	}else{
		if(kind==3) ROUGHNESS=.53;
		if(kind==6) ROUGHNESS=.6;
		c *= .76+.22*fleck+.26*marbling;
		if(kind==4 || kind==5){
			c *= .96+.04*sin(pos.y*22.)*sin(pos.x*25.);
			EMISSION = c*rim*.4;
		}
	}
	ALBEDO = c;
}
