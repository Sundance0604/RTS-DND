shader_type spatial;
uniform vec3 iris : source_color=vec3(.245,.344,.295);
void fragment(){
	vec2 p=UV-vec2(.5,.50);
	float d=length(p);
	float angle=atan(p.y,p.x);
	float radial=.7+.13*sin(angle*57.+3.*sin(19.*angle))+.17*sin(82.*angle+74.*d);
	vec3 pigment=iris*radial+vec3(.09,.038,.008)*(1.-smoothstep(.048,.095,d));
	pigment=mix(pigment,vec3(.009,.014,.012),smoothstep(.107,.135,d));
	pigment=mix(vec3(.002),pigment,smoothstep(.051,.057,d));
	vec3 white=vec3(.41,.36,.344)*mix(1.,.32,smoothstep(.13,.31,d));
	float lid=mix(.19,1.,smoothstep(-.071,.059,p.y));
	ALBEDO=mix(pigment,white,smoothstep(.127,.144,d))*lid;
	// Place a soft glint within the exposed iris, including on hooded eyes.
	float glint=1.-smoothstep(.012,.038,length(p-vec2(-.047,-.027)));
	EMISSION=vec3(.83,.91,1.)*glint*smoothstep(.78,.95,NORMAL.z);
	ROUGHNESS=.24;
	SPECULAR=.375;
}
