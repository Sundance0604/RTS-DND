shader_type spatial;
uniform sampler2D grass : source_color, filter_linear_mipmap;
uniform sampler2D dirt : source_color, filter_linear_mipmap;
uniform float radius;
varying vec2 ground;
void vertex() { ground = VERTEX.xz; }
void fragment() {
	vec2 grid = ground / 1.55;
	float h = fract(sin(dot(floor(grid),vec2(13.61,41.97)))*123.45);
	float variant = floor(h*8.0);
	vec2 tile = vec2(4.0+mod(variant,4.0),floor(variant/4.0));
	vec2 uv = (tile + 0.025 + 0.95*fract(grid))/vec2(8.,4.);
	vec2 dx = dFdx(grid)/vec2(8.,4.);
	vec2 dy = dFdy(grid)/vec2(8.,4.);
	vec3 turf = textureGrad(grass,uv,dx,dy).rgb * vec3(1.2,0.78,0.84);
	vec3 path = textureGrad(dirt,uv,dx,dy).rgb;
	float r = length(ground);
	float n = sin(ground.x*2.1)*cos(ground.y*2.7)+0.45*sin(ground.y*5.0+ground.x);
	float ring = 1.0-smoothstep(0.12,0.85,abs(r-radius+n*0.16));
	float lane = 1.0-smoothstep(0.1,1.65,abs(ground.y+0.5*sin(ground.x)+0.22*n));
	vec3 color = mix(turf,path,0.12+0.62*ring+0.32*lane*(1.0-smoothstep(radius-2.0,radius,r)));
	ALBEDO = color*(1.0+0.055*n)*(1.0-0.44*smoothstep(radius,radius+1.45,r));
	ROUGHNESS = 1.0;
}
