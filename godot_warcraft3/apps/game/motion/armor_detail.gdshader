shader_type spatial;
render_mode cull_disabled;

// Sindae swatches are repeating micro-detail, not baked UVs for a specific suit.
uniform sampler2D bm : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dye : source_color=vec3(1.);
uniform vec3 trim : source_color=vec3(1.);
uniform vec3 leather : source_color=vec3(1.);
uniform int finish=0; // plate, leather, cloth, trim, mail
uniform bool plain=false;
uniform bool hidden_skirt=false;

void fragment() {
	if(hidden_skirt)discard;
	vec2 st=UV*(finish==2 ? 3. : 2.);
	vec3 pigment=texture(bm,st).rgb;
	vec3 spec=texture(pm,st).rgb;
	vec4 normal=texture(nm,st);
	float grain=dot(pigment,vec3(.299,.587,.114));
	vec3 tone=dye;
	bool neutral=all(greaterThan(dye,vec3(.99)));
	vec3 edge=neutral ? vec3(.83,.46,.136) : trim;
	float metal=.88;
	float rough=.36;
	float relief=.16;
	if(finish==1){
		tone=neutral ? vec3(.105,.043,.022) : leather*.41;
		metal=.045;rough=.45;relief=.55;
	}else if(finish==2){
		tone=neutral ? vec3(.096,.041,.068) : dye*.31;
		metal=0.;rough=.73;relief=.68;
	}else if(finish==3){
		tone=edge;metal=.85;rough=.32;
	}else{
		tone=neutral ? vec3(.21,.24,.26) : mix(dye,vec3(.25),.18)*.71;
		if (COLOR.a<.21)tone*=.69;
	}
	float detail=.56+.91*grain;
	if (finish==4) {
		// Interlocked rows are attenuated outside portrait range.
		vec2 p=UV*148.;
		float visible=1.-smoothstep(.23,.63,length(fwidth(p)));
		p.x+=.5*mod(floor(p.y),2.);
		vec2 u=fract(p)-.5;
		float ring=1.-smoothstep(.04,.176,abs(length(u*vec2(1.,.8))-.31));
		detail*=mix(.64,.27+.84*ring,visible);
		rough+=.09;
	}
	// Geometry-aware piping and fittings stay fixed under skeletal animation.
	float mm=COLOR.r*80.;
	float aa=clamp(.45*fwidth(mm),.25,2.);
	float piping=1.-smoothstep(1.45-aa,1.45+aa,mm);
	float seam=1.-smoothstep(.42-aa,.42+aa,abs(mm-5.5));
	float fitting=1.-smoothstep(.17,.39,COLOR.b);
	float gilt=max(fitting,max(piping,.79*seam));
	if(finish==1)gilt*=.72;
	float crease=smoothstep(.49,.89,COLOR.g);
	float worn=1.-smoothstep(.15,.51,COLOR.g);
	float variation=mix(.77,1.,smoothstep(.02,.56,COLOR.a));
	float recess=1.-.55*crease;
	float ridge=1.-smoothstep(1.2,2.7,abs(mm-3.));
	// Repeating two-tone brocade for cloth. Suppress sub-pixel lines.
	if (finish==2) {
		vec2 lattice=UV*33.;
		float scale=1.-smoothstep(.15,.55,length(fwidth(lattice)));
		vec2 pattern=cos(6.28318*lattice);
		float motif=1.-smoothstep(.06,.24,abs(pattern.x+pattern.y));
		detail*=.92+.32*motif*scale;
	}
	detail*=1.+worn*.55-.49*ridge;
	tone=mix(tone*detail,edge*(.58+.39*grain),gilt);
	metal=mix(metal,.78,gilt);
	rough=mix(rough,.3,gilt)-.06*worn;
	vec2 xy=vec2(normal.a,1.-normal.g);
	NORMAL_MAP=vec3(xy,1.);
	NORMAL_MAP_DEPTH=plain ? 0. : relief;
	ALBEDO=plain ? vec3(.14,.21,.29) : tone*variation*recess;
	METALLIC=plain ? .72 : metal;
	ROUGHNESS=plain ? .4 : clamp(rough+.17*(spec.g-.45)+.12*(.4-grain),.2,.88);
	AO=plain ? 1. : mix(.86,1.,spec.b)*recess;
}
