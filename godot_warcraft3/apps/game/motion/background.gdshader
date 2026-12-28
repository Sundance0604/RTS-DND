shader_type canvas_item;
void fragment(){
	vec2 p=(UV-vec2(.5,.445))*vec2(1.77778,1.);
	vec3 color=vec3(.017,.035,.056)+exp(-6.*dot(p,p))*vec3(.194,.292,.328);
	float r=length(p);
	float lines=1.-smoothstep(.0002,.0015,abs(r-.369));
	float ticks=step(.998,cos(atan(p.y,p.x)*96.))*(1.-smoothstep(.001,.006,abs(r-.36)));
	color+=vec3(.46,.368,.26)*.51*(lines+ticks);
	color+=.015*(fract(sin(dot(floor(UV*vec2(1600,900)),vec2(34.1,17.3)))*4513.)-.5);
	COLOR=vec4(color,1.);
}
