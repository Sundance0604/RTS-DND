// Shared by the Atlas head and HUM_F body. Texture masks and MaterialBank
// colours are linear. Only the artist's base complexion is entered in sRGB.
uniform vec3 complexion : source_color=vec3(.737,.554,.477);
uniform float pigment_strength : hint_range(0.,1.5)=1.;
uniform float scatter : hint_range(0.,1.)=.54;
varying float skin_weight;
varying float contact;

float skin_occlusion(float ao) {
	// The custom light function needs its own direct visibility term.
	return mix(.09,1.,ao*ao);
}

// MaterialBank reference tints and amounts (Hearts/SAFT and ABSolutely).
// The mixing curve is a preview approximation. Centre each atlas at its
// neutral skin so that changing a head does not change the neck's undertone.
vec3 skin_pigment(vec4 h, float removal, bool face) {
	vec4 neutral=face ? vec4(.37,.93,.12,.25) : vec4(.34,.89,.15,.22);
	vec4 amount=face ? vec4(1.1,.8,.5,.2) : vec4(.8,.3,.5,.2);
	vec3 blood=face ? vec3(.22714,.01188,.01266) : vec3(.65237,.00902,.00902);
	vec3 melanin=face ? vec3(.31118,.06381,.05112) : vec3(.05819,.01699,.00902);
	vec3 vein=face ? vec3(0.,.42051,.72992) : vec3(0.,.26736,.58597);
	vec3 yellow=face ? vec3(1.,.28882,.06191) : vec3(1.,.79692,.19046);
	vec4 delta=(h-neutral)*amount;
	vec3 tone=complexion;
	tone+=(melanin-complexion)*(delta.g-.5*removal)*.76;
	tone+=(blood-complexion)*delta.r*.96;
	tone+=(vein-complexion)*delta.b*.39;
	tone+=(yellow-complexion)*delta.a*.82;
	return clamp(mix(complexion,tone,pigment_strength),vec3(.008),vec3(1.));
}

// GGX with correlated Smith visibility. Mix a broad lobe with a smaller
// surface highlight without adding the energy of two full reflections.
float skin_lobe(float nh, float nv, float nl, float rough) {
	float a2=pow(rough,4.);
	float d=nh*nh*(a2-1.)+1.;
	float vis=nl*sqrt(nv*nv*(1.-a2)+a2)+nv*sqrt(nl*nl*(1.-a2)+a2);
	return .5*a2/max(d*d*vis,.000001);
}

void light() {
	// Wavelength-dependent wrap keeps the material opaque on D3D12.
	// Only skin scatters. Keep fabric, trim, eyebrows and scales distinct.
	float ndl=dot(NORMAL,LIGHT);
	float nl=max(ndl,0.);
	vec3 wrap=vec3(.42,.21,.145)*scatter*skin_weight;
	vec3 diffuse=max(vec3(ndl)+wrap,vec3(0.))/(1.+wrap);
	vec3 radiance=LIGHT_COLOR*ATTENUATION*contact/PI;
	DIFFUSE_LIGHT+=radiance*diffuse;
	if (nl>0.) {
		vec3 half_dir=normalize(VIEW+LIGHT);
		float nh=clamp(dot(NORMAL,half_dir),0.,1.);
		float nv=max(dot(NORMAL,VIEW),.001);
		float vh=clamp(dot(VIEW,half_dir),0.,1.);
		float broad=skin_lobe(nh,nv,nl,ROUGHNESS);
		float fine=skin_lobe(nh,nv,nl,max(.255,ROUGHNESS*.69));
		vec3 f0=mix(vec3(mix(.012,.026,skin_weight)),ALBEDO,METALLIC);
		vec3 fresnel=mix(f0,vec3(.6),pow(1.-vh,5.));
		SPECULAR_LIGHT+=radiance*SPECULAR_AMOUNT*nl*fresnel*mix(broad,fine,.16*skin_weight);
	}
}
