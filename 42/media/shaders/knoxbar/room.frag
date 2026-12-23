#version 330 core
// The winter bar's light (the author, 2026-10-31: as well and as properly lit as can be).
// One light: the blizzard's sky, in one direction, let into the room only through the three
// openings of the back wall - the wall, the boards, the door, whatever stands in the way
// throw real shadows, softer the further they fall. The light bouncing off the lit floor is
// a set of weak lamps without shadows. Linear light; the picture is made later (tone.frag).

in vec3 vWorld;
in vec3 vNormal;
in vec2 vUv;
in vec4 vTint;
in vec3 vClassicEye;

out vec4 fragColor;

uniform sampler2D uTexture;
uniform sampler2D uShadow;
uniform mat4 uLightViewProj;
uniform vec3 uLightDir;          // the way the light goes
uniform vec3 uSky;               // its colour
uniform vec2 uSplit;             // where on the wall one opening's light gives way to the next
uniform vec3 uOpenPower;         // the three openings' strength
uniform float uWallZ;            // the back wall's plane
uniform vec3 uShadowScale;       // shadow map's uv per scene unit, x and y; its depth range
uniform vec3 uEye;
uniform float uClock;
uniform float uWickDown;
uniform bool uYard;
uniform vec3 uHemiSky;
uniform vec3 uHemiGround;
uniform vec4 uLampPos[24];       // x y z, reach
uniform vec3 uLampCol[24];
uniform int uLamps;
uniform int uLampsShining;         // the last so many shine on varnish and metal: the garland's
uniform vec3 uSolidWire;
uniform float uEmit;             // what shines by itself: a garland's bulb, lit
uniform int uSearch;             // shadow samples: looking for who's in the way, then softening
uniform int uSoften;

const float GOLDEN = 2.39996323;

float pixelNoise(vec2 p)
{
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// How much of the sky reaches this point: a soft shadow from the one map
float skyVisible(vec3 world, vec3 normal, float cosL)
{
	vec3 p = world + normal * (0.004 + 0.012 * (1.0 - cosL));
	vec3 s = (uLightViewProj * vec4(p, 1.0)).xyz * 0.5 + 0.5;
	// (the map holds exactly what the openings can reach: beyond it there is no light)
	if (s.x <= 0.0 || s.x >= 1.0 || s.y <= 0.0 || s.y >= 1.0 || s.z >= 1.0) return 0.0;
	if (s.z <= 0.0) return 1.0;
	float bias = 0.0005;
	float angle = pixelNoise(gl_FragCoord.xy) * 6.2831853;
	float found = 0.0, sum = 0.0;
	vec2 search = uShadowScale.xy * 0.05;
	for (int i = 0; i < uSearch; i++)
	{
		float a = angle + float(i) * GOLDEN;
		vec2 o = vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / float(uSearch)) * search;
		float d = texture(uShadow, s.xy + o).r;
		if (d < s.z - bias)
		{
			sum += d;
			found += 1.0;
		}
	}
	if (found < 0.5) return 1.0;
	// the sky is wide: the further the shadow falls, the softer
	float dist = (s.z - sum / found) * uShadowScale.z;
	vec2 radius = uShadowScale.xy * clamp(dist * 0.016, 0.003, 0.05);
	float lit = 0.0;
	for (int i = 0; i < uSoften; i++)
	{
		float a = angle + float(i) * GOLDEN;
		vec2 o = vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / float(uSoften)) * radius;
		if (texture(uShadow, s.xy + o).r >= s.z - bias) lit += 1.0;
	}
	return lit / float(uSoften);
}

// (normalize of nothing is undefined: NaN on some cards, and the glow spreads one pixel of it over the
// picture - overhaul, 2026-11-04)
vec3 unit(vec3 v)
{
	float l = length(v);
	return l > 0.000001 ? v / l : vec3(0.0, 1.0, 0.0);
}

// The last row of the fir atlas is glass. Light on other surfaces is
// reflected and subject to the same contact shadows as the rest of the bar.
uniform vec4 uTreeWire;
const vec3 FIR_ORIGIN = vec3(-5.02,.005,-6.94); // kb_fir in KnoxMenuSceneBar

// Sample eight low sockets from fir.py in metres relative to the stand.
// The floor uses its own texture, so use the
// linear glass colours here rather than sampling the fir atlas.
vec3 firSpill(vec3 q, vec3 base, vec3 n, vec3 v, bool floorBoard)
{
    const vec3 lamp[8] = vec3[8](
        vec3(-.113,.573,.688), vec3(.216,.555,.707), vec3(.502,.510,.535),
        vec3(.680,.553,.255), vec3(.707,.657,-.067), vec3(.376,.646,-.589),
        vec3(-.216,.720,-.595), vec3(-.605,.746,.120));
    const vec3 glass[8] = vec3[8](
        vec3(.97,.47,.08), vec3(.055,.68,.23), vec3(.15,.36,.92),
        vec3(.83,.037,.013), vec3(.96,.56,.093), vec3(.91,.60,.16),
        vec3(.97,.47,.08), vec3(.91,.60,.16));
    vec3 incoming = vec3(0.);
    for (int i=0; i<8; ++i) {
        vec3 l = lamp[i]-q;
        float d2 = dot(l,l);
        float falloff = (1.-smoothstep(.42,1.56,d2))/(.12+d2);
        float facing = max(0.,dot(n,l))*inversesqrt(d2+.0001);
        vec3 dye = uTreeWire.x > 0. ? uTreeWire.rgb : glass[i];
        incoming += dye * falloff * facing;
    }
    // Wood catches a faint broad reflection at grazing angles. Preserve
    // shadow under the stand and in the gaps below the wrapping paper.
    float open = floorBoard ? smoothstep(.20,.87,length(q.xz)) : .42+.58*smoothstep(.0,.21,q.y);
    vec3 surface = base + (floorBoard ? .026*pow(1.-clamp(dot(n,v),0.,1.),2.) : .006);
    return uTreeWire.w * incoming * surface * open * (floorBoard ? .054 : .033);
}

vec3 firLight(vec3 p, vec3 base, vec3 n, vec3 v)
{
    if (uTreeWire.w <= .0) return vec3(0.);
    vec3 q = p-FIR_ORIGIN;
    bool tree = vTint.a >= -.13 && vTint.a <= -.12;
    if (!tree) {
        // Only the floor material within reach of the tree.
        if (abs(vTint.a-.12)>.001 || abs(q.y)>.002 || dot(q.xz,q.xz)>3.25 || n.y<.96)
            return vec3(0.);
        return firSpill(q,base,n,v,true);
    }
    if (q.y < .43 && vUv.y >= .50 && vUv.y < .75)
        return firSpill(q,base,n,v,false);
    bool solid = uTreeWire.x > .0;
    float power = uTreeWire.w;
    if (vUv.y > .875) {
        vec3 glass = solid ? uTreeWire.rgb : textureLod(uTexture,vUv,0.).rgb;
        float core = pow(max(.0, dot(n,v)), 4.);
        return power * (glass*(1.15 + 3.19*core) + .29*core);
    }
    // Estimate the nearest three sockets on the winding, including sag.
    if (q.y < .26 || q.y > 2.26) return vec3(0.);
    vec2 d = q.xz - vec2(.042*(q.y+.031-.32),0.);
    float a = atan(d.x, d.y+.00001);
    float phase = (a+.18)/6.2831853;
    float turn = round((q.y-.512-.061*cos(3.*a+.44))/.3536 - phase);
    int nearest = int(floor((turn+phase)*13.6+.5));
    vec3 bounce = vec3(0.);
    bool ornament = vUv.y >= .375 && vUv.y < .50;
    for (int j=-1; j<=1; ++j) {
        int i = nearest+j;
        if (i<0 || i>=60) continue;
        float angle = float(i)*(6.2831853/13.6)-.18;
        float y = .543+.026*float(i)+.061*cos(3.*angle+.44);
        float radius = .791-.383*(y-.398)+.017*sin(5.*angle);
        vec3 l = vec3(radius*sin(angle)+.042*(y-.32), y-.031, radius*cos(angle))-q;
        float dist2 = dot(l,l);
        float falloff = (1.-smoothstep(.007,.027,dist2))/(1.+455.*dist2);
        // Wrapped diffuse for the sprays and a soft reflection on tin and glass.
        float diffuse = max(0.,.12+.88*dot(n,l)*inversesqrt(dist2+.0001));
        int tile = (i*3+i/11)%8;
        vec3 dye = solid ? uTreeWire.rgb : textureLod(uTexture,vec2(float(tile)+.5,7.5)/8.,3.).rgb;
        float glint = ornament ? pow(max(0.,dot(n,unit(v+unit(l)))),14.) : 0.;
        bounce += dye * falloff * (base * diffuse + .24*glint);
    }
    return power * bounce * .55;
}

// The street has its own daylight, attenuated by the storm.
vec3 street(vec3 p, vec3 n, vec3 base, float distanceM)
{
	float daylight = 0.21 + 0.53 * max(0.0, dot(n, normalize(vec3(-0.4, 0.83, -0.37))));
	vec3 c = base * vec3(0.67, 0.82, 0.94) * daylight;
	if (base.b > 0.64)
	{
		// Thin wind-scoured streaks in the snow crust and the shadow from the eaves.
		float scud = sin(29.0 * p.z - 1.8 * p.x + 2.5 * sin(p.x + p.z));
		float ice = sin(4.0 * p.z - p.x + 0.9 * sin(p.z * 7.0));
		c *= (0.95 + 0.055 * ice + 0.022 * scud) * mix(0.49, 1.0, smoothstep(8.0, 10.1, -p.z));
	}
	float wind = sin(0.56 * p.x + 0.81 * p.z - uClock * 1.7 + 0.4 * sin(p.x * 2.4 - uClock));
	float clarity = exp(-distanceM * (0.048 + 0.005 * wind));
	clarity *= 1.0 - 0.38 * smoothstep(10.0, 27.0, distanceM);
	return mix(vec3(0.264, 0.337, 0.410) + 0.008 * wind, c, clarity);
}

void main()
{
	vec4 tex = texture(uTexture, vUv);
	if (tex.a < 0.5) discard;
	vec3 albedo = tex.rgb * vTint.rgb;
    if (uSolidWire.r > 0. && uEmit > 0.) albedo = uSolidWire * max(albedo.r,max(albedo.g,albedo.b));

	vec3 toEye = uEye - vWorld;
	vec3 view = unit(toEye);
	vec3 normal = unit(vNormal);
	if (dot(normal, view) < 0.0) normal = -normal;
	vec3 metres = vWorld * 1.22;
	if (uYard)
	{
		// The outdoor fog is already in this sample (tone.frag).
		fragColor = vec4(street(metres, normal, albedo, length(toEye) * 1.22), 0.25);
		return;
	}

	vec3 toSky = -uLightDir;
	float cosL = max(dot(normal, toSky), 0.0);
	vec3 light = mix(uHemiGround, uHemiSky, 0.5 * normal.y + 0.5);
	vec3 shine = vec3(0.0);
	// The two worn table tops, below the map and cards. Rings left by glasses,
	// and bands of grain following the planks across the varnish.
	if (abs(metres.y - 0.815) < 0.0007 && normal.y > 0.96)
	{
		vec2 local = metres.xz - (metres.x < 0.0 ? vec2(-1.244, -4.967) : vec2(2.256, -4.267));
		if (dot(local, local) < 0.335)
		{
			float grain = local.y + 0.003 * sin(local.x * 17.0 + local.y * 19.0) + 0.002 * sin(local.x * 8.0);
			float pores = sin(grain * 530.0 + 1.8 * sin(grain * 90.0)) * sin(grain * 264.0);
			float seam = smoothstep(0.0, 0.022, abs(fract(local.y * 5.0 + 0.5) - 0.5));
			float ring = min(abs(length(local - vec2(-0.177, 0.325)) - 0.044),
				abs(length(local - vec2(0.276, -0.216)) - 0.036));
			float worn = mix(0.63, 1.0, smoothstep(0.0004, 0.004, ring));
			albedo *= vec3(1.0, 0.86, 0.77) * worn * (0.76 + 0.24 * seam) * (1.0 + 0.125 * pores);
		}
	}
	// Reflected sky on the two returns, the dark face of the counter and
	// the rafters. The centre of the original composition keeps its old values.
	float sides = smoothstep(3.9, 5.85, abs(metres.x));
	float back = smoothstep(1.16, 3.58, metres.z);
	float rail = (1.0 - smoothstep(0.94, 1.09, metres.y)) * (1.0 - smoothstep(0.62, 1.48, abs(metres.z - 0.8)));
	float roof = smoothstep(2.62, 3.18, metres.y);
	float bounce = max(max(sides, back), max(rail, roof * 0.55));
	vec3 inward = unit(vec3(-metres.x, 1.35 - metres.y, -2.0 - metres.z));
	float wrap = 0.33 + 0.67 * max(dot(normal, inward), 0.0);
	// Light pools between the beam ends. Upper edges and the kickboards sit in shade.
	wrap *= 0.85 + 0.15 * cos(2.4166 * (metres.z - 0.3)) * sides;
	wrap *= 0.58 + 0.42 * smoothstep(0.0, 0.65, metres.y);
	// Legacy has no probe volume. The wall return cannot reach the full
	// depth of the crown or the parcels sheltered by the lower branches.
	if (abs(vTint.a+.125) < .005) {
		float outer = smoothstep(.32,.68,length(metres.xz-FIR_ORIGIN.xz)+.30*metres.y);
		float access = mix(.22,.62,outer);
		light *= access;
		bounce *= access*.46;
	}
	light += vec3(0.19, 0.276, 0.342) * bounce * wrap;
	// Worn runners and boards reflect the cold spill below the tables. Break
	// up the shadow at the foot of the bar and around the two table pedestals.
	if (metres.y < 0.02) {
		vec2 foot = abs(metres.xz - vec2(0.19, 0.84)) - vec2(3.50, 0.33);
		float contact = length(max(foot, vec2(0)));
		contact = min(contact, min(length(metres.xz - vec2(-1.25, -5.0)), length(metres.xz - vec2(2.25, -4.30))) - 0.31);
		contact = min(contact, min(5.86 - abs(metres.x), min(4.08 - metres.z, metres.z + 7.99)));
		contact = min(contact, length(metres.xz-FIR_ORIGIN.xz)-.50);
		light *= 0.39 + 0.61 * smoothstep(0.0, 0.42, contact);
	}
	// The flame is behind the lamp's glass. Keep its guard and cap dark.
	vec3 lamp = metres - vec3(-1.52, 1.164, 4.03);
	if (dot(lamp, lamp) < 0.012 && tex.r > 0.82 && tex.g > 0.46)
		shine += vec3(3.2, 1.25, 0.24) * (1.0 + 0.055 * sin(uClock * 5.2)) * (1.0 - .95*uWickDown)
			* (1.0 - smoothstep(0.017, 0.123 - .074*uWickDown, abs(lamp.y + .048*uWickDown)));
	// Honey-coloured spill on the two uprights and the underside of the lowest shelf.
	if (metres.z > 3.78 && abs(lamp.x) < 1.1)
		light += vec3(0.82, 0.30, 0.058) / (1.0 + 7.5 * dot(lamp, lamp)) * (0.96 + 0.04 * sin(uClock * 5.2))
			* smoothstep(3.78, 4.0, metres.z) * (1.0 - smoothstep(0.78, 1.1, abs(lamp.x))) * (1.0 - .94*uWickDown);

	if (cosL > 0.0)
	{
		float visible = skyVisible(vWorld, normal, cosL);
		if (visible > 0.0)
		{
			// which opening it came through: where the ray back crosses the wall
			float back = (uWallZ - vWorld.z) / uLightDir.z;
			float x = vWorld.x + uLightDir.x * back;
			float power = x < uSplit.x ? uOpenPower.x : (x < uSplit.y ? uOpenPower.y : uOpenPower.z);
			vec3 sun = uSky * power * visible;
			light += sun * cosL;
			if (vTint.a > 0.0)
			{
				// (varnish, glass, metal: the only things that shine back at the sky)
				vec3 h = unit(toSky + view);
				float power2 = mix(16.0, 180.0, vTint.a);
				shine += sun * cosL * vTint.a * pow(max(dot(normal, h), 0.0), power2) * (power2 + 8.0) / 25.0 * 0.04;
			}
		}
	}

	for (int i = 0; i < uLamps; i++)
	{
		vec3 toLamp = uLampPos[i].xyz - vWorld;
		float d = length(toLamp);
		float fall = 1.0 - d / uLampPos[i].w;
		if (fall <= 0.0) continue;
		float cosLamp = max(dot(normal, toLamp) / max(d, 0.001), 0.0);
		light += uLampCol[i] * fall * fall * cosLamp;
		if (i >= uLamps - uLampsShining && vTint.a > 0.0 && cosLamp > 0.0)
		{
			vec3 h = unit(toLamp / max(d, 0.001) + view);
			float power2 = mix(16.0, 180.0, vTint.a);
			shine += uLampCol[i] * fall * fall * cosLamp * vTint.a * pow(max(dot(normal, h), 0.0), power2) * (power2 + 8.0) / 25.0 * 0.5;
		}
	}

	// (alpha 0: this one is the room's, in linear light. The heroes the game draws into the
	// same frame leave their own 1 and their ready picture colours)
	vec3 result = albedo * (light + uEmit) + shine + firLight(metres,albedo,normal,view);
	// Legacy has no reflection pass. Use the same smooth, view-relative
	// bead profile as the winter shader with a soft window catchlight.
	if (dot(vClassicEye,vClassicEye) > 1e-10) {
		vec3 n = unit(vClassicEye);
		vec3 right = unit(cross(abs(view.y)<.98 ? vec3(0,1,0) : vec3(1,0,0), view));
		vec2 disc = vec2(dot(n,right),dot(n,cross(view,right)));
		float front = smoothstep(.05,.38,dot(n,view));
		vec2 delta = (disc-vec2(-.30,.42))/vec2(.18,.15);
		float spot = exp(-dot(delta,delta));
		float bounce = smoothstep(.04,.82,-disc.y);
		float exposure = clamp(dot(uHemiSky+light,vec3(.21,.72,.07))*1.6,.24,1.);
		result += front*exposure*(vec3(.67,.58,.45)*spot + vec3(.052,.026,.012)*bounce);
	}
	// Snow inside the doorway needs a softer shoulder than the brass and glass.
	if (metres.z < -5.85 && metres.y < 0.59 && tex.b > 0.86 && tex.g > 0.72)
		result /= 1.0 + 0.87 * max(result.r, max(result.g, result.b));
	fragColor = vec4(result, 0.0);
}
