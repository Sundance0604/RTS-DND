shader_type spatial;
render_mode cull_disabled;
uniform sampler2D wear : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 finish : source_color;
uniform bool shield_face=false;
uniform bool visor=false;
uniform bool enamel=false;
varying vec3 local;

void vertex(){
	local=VERTEX;
	if(visor){
		VERTEX.x*=.86+.18*local.y;
		VERTEX.z+=.3*abs(local.x);
		VERTEX.y-=.16*(1.-abs(local.x));
	}
}

void fragment(){
	// Reuse a patch of brushed steel from the breastplate on the small fittings.
	vec2 st=fract(UV*vec2(3.,1.));
	float patina=texture(wear,vec2(.164,.15)+st*vec2(.087,.17)).g;
	vec3 tint=finish;
	float edge=0.;
	if(shield_face){
		vec2 p=local.xz/.205;
		float r=length(p);
		float a=atan(p.y,p.x);
		float sector=abs(fract(a*1.27323954+.5)-.5)*2.;
		float tip=mix(.78,.96,.5+.5*cos(a*4.));
		float spoke=r+sector*.46-tip;
		float rim=abs(r-.942);
		float ring=abs(r-.5);
		// Eight polished points, a fine border and a second engraved ring.
		float seam=min(min(abs(spoke-.076),rim),ring);
		float gilt=max(1.-smoothstep(.005,.02,seam),1.-smoothstep(-.01,.01,spoke));
		vec3 brass=mix(vec3(.15,.065,.022),vec3(.71,.45,.19),step(.5,fract(a*1.27323954)));
		tint=mix(vec3(.043,.067,.099),brass,gilt);
		edge=1.-smoothstep(0.,.024,abs(spoke));
		patina=texture(wear,vec2(.18,.18)+vec2(sector,r)*vec2(.09,.25)).g;
	}
	if(visor){
		vec2 p=vec2(abs(local.x),local.y);
		float line=abs(p.y-.49+.63*p.x);
		edge=1.-smoothstep(.015,.05,line);
		tint=mix(tint,vec3(.6,.37,.14),edge);
	}
	ALBEDO=tint*clamp(patina*3.2,.18,1.45);
	ROUGHNESS=clamp(.55-patina*.51-.14*edge,.22,.64);
	METALLIC=.88;
	if(enamel){
		METALLIC=.5;
		ROUGHNESS=.19;
		EMISSION=tint*.28;
	}
}