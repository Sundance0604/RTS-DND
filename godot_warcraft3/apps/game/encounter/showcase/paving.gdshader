shader_type spatial;
render_mode cull_disabled;
varying vec2 p;
uniform float radius=8.78;
float hash(vec2 x){
	vec3 z=fract(x.xyx*vec3(.1031,.1030,.0973));
	z+=dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
float noise(vec2 x){
	vec2 i=floor(x),f=fract(x);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
float line(float x,float width,float aa){return 1.-smoothstep(width,width+aa,abs(x));}
void vertex(){ p=VERTEX.xz; }
void fragment(){
	float r=length(p);
	float a=atan(p.y,p.x+.00001);
	float aa=max(.007,length(fwidth(p))*.55);
	float stain=noise(p*.53)*.47+noise(p*1.9)*.3+noise(p*5.2)*.16+noise(p*17.)*.07;
	float grit=noise(p*42.);
	vec2 q=mat2(vec2(.866,.5),vec2(-.5,.866))*p;
	float ring=floor(r/.64);
	if(r<2.68 || abs(r-radius)<.6){
		float n=r<2.68?max(8.,(ring+1.)*8.):64.;
		q=vec2((a/TAU+.5)*n+mod(ring,2.)*.5,r/.64);
	}else{
		q/=vec2(1.17,.76);
		q.x+=mod(floor(q.y),2.)*.5;
	}
	vec2 id=floor(q);
	vec2 edge=.5-abs(fract(q)-.5);
	float d=min(edge.x,edge.y)+.021*(grit-.5)+.026*(stain-.5);
	float crack=smoothstep(.003,.027+aa,d);
	float moss=smoothstep(.56,.83,stain+(1.-crack)*.11+smoothstep(7.6,10.,r)*.24);
	vec3 slab=mix(vec3(.153,.195,.195),vec3(.36,.343,.277),hash(id)*.42+stain*.44);
	slab*=.68+.52*stain+.1*grit;
	slab*=.91+.09*smoothstep(.019,.054,d);
	slab=mix(vec3(.068,.084,.067),slab,.35+.65*crack);
	slab=mix(slab,vec3(.075,.138,.075)*(.55+stain),moss);
	float rim=abs(r-radius);
	float inner=abs(r-2.16);
	float border=max(line(rim,.32,aa),line(inner,.18,aa));
	slab*=1.-.39*border;
	float bronze=max(line(rim-.27,.012,aa),line(inner-.154,.01,aa));
	float motif=abs(fract(a*12./TAU+.5)-.5);
	bronze=max(bronze,line(inner+motif*.24-.135,.011,aa));
	float petal=abs(fract(a*8./TAU+.5)-.5);
	bronze=max(bronze,line(r-1.72+petal*2.3,.016,aa));
	bronze=max(bronze,line(r-.53,.024,aa));
	bronze=max(bronze,line(r-.39,.01,aa));
	bronze*=.78;
	slab=mix(slab,vec3(.54,.345,.127)*(.59+stain),bronze);
	slab*=1.-.56*smoothstep(radius+.22,radius+3.8,r);
	ALBEDO=slab;
	METALLIC=bronze*.55;
	ROUGHNESS=.81-.37*bronze;
	NORMAL_MAP=vec3(.5+.135*(1.-crack)*sign(.5-fract(q))+.025*(grit-.5),1.);
}
