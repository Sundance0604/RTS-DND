shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec3 hue : source_color;
uniform float age=0.;
uniform bool slash=false;
void fragment(){
	vec2 xy=(UV-.5)*2.;
	float d=length(xy);
	float theta=atan(xy.y,xy.x+.00001);
	float f=1.-pow(1.-age,3.);
	float ring=abs(d-.1-.8*f);
	float aa=max(.003,fwidth(d));
	float thin=1.-smoothstep(.007,.012+aa,ring);
	float wave=exp(-ring*19.);
	float rune=exp(-abs(d-.71)*36.)*smoothstep(.48,.58,cos(16.*theta-3.*age));
	float petal=exp(-abs(d-.48-.14*cos(6.*theta+age*4.))*56.);
	float light=.24*exp(-d*d*2.8)+thin*.8+wave*.55;
	if(slash){
		light*=smoothstep(-.48,.52,cos(theta-4.6*age+1.9))*1.5;
	}else{
		light+=.4*rune+.26*petal;
	}
	ALBEDO=mix(hue,vec3(1.),.32*thin);
	ALPHA=clamp(light*(1.-age*age),0.,1.);
}
