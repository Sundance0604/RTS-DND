shader_type sky;
// Analytic photographic lights for reflections, independent of the 2D backdrop.
void sky() {
	vec3 d=EYEDIR;
	vec3 light=mix(vec3(.058,.052,.055),vec3(.32,.39,.49),smoothstep(-.2,.68,d.y));
	light+=vec3(2.9,2.54,2.1)*pow(max(0.,dot(d,normalize(vec3(-.8,.58,-.6)))),13.);
	light+=vec3(1.1,1.72,2.36)*pow(max(0.,dot(d,normalize(vec3(.77,.32,.6)))),18.);
	light+=vec3(1.6,1.74,1.89)*smoothstep(.85,.97,d.y);
	light+=vec3(.85,.61,.37)*pow(max(0.,dot(d,normalize(vec3(-.2,-.36,.93)))),16.);
	COLOR=light;
}
