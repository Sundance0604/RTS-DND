shader_type canvas_item;
float hash(vec2 p){
	vec3 q=fract(vec3(p.xyx)*.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float n(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
float arc(float r, float size, float width){
	return 1.-smoothstep(width,width+.0015,abs(r-size));
}
void fragment(){
	vec2 p = (UV-vec2(.5,.447))*vec2(1.77778,1.);
	float radius=length(p);
	float a=atan(p.y,p.x);
	vec2 q=p*5.;
	float cloud=n(q)*.56+n(q*2.5)*.29+n(q*7.)*.11+n(q*18.)*.04;
	float glow=exp(-dot(p,p)*6.)*(.55+.87*cloud);
	vec3 col=vec3(.025,.044,.065)+vec3(.16,.275,.307)*glow;
	col+=vec3(.16,.126,.084)*exp(-26.*dot(p+vec2(.15,.2),p+vec2(.15,.2)));
	float rings=arc(radius,.367,.0001)+arc(radius,.354,.0001)+.45*arc(radius,.28,.0001);
	rings+=step(.989,cos(a*80.))*arc(radius,.361,.0025);
	col+=vec3(.76,.60,.36)*rings*.23;
	vec2 cell=floor(p*43.);
	float speck=hash(cell);
	col+=vec3(.93,.74,.4)*step(.938,speck)*(1.-smoothstep(0.,.072,length(fract(p*43.)-vec2(speck*.7,hash(cell+3.)))))*glow;
	col*=1.-smoothstep(.73,1.18,UV.y)*.89;
	col+=(hash(floor(UV*vec2(1440.,810.)))-.5)*.019;
	COLOR=vec4(col,1.);
}
