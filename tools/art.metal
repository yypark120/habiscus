// Path tracer for Habiscus's creatures (distance fields) and grass (triangles).
#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal; using namespace raytracing;

struct Params { int w, h, kind, asleep, night, spp, seed, backdrop; float tris; int layer; }; // layer: 0 whole picture, 1 grass and shadow, 2 creature alone, 3 grass in front of the creature
struct Hit { float t; float3 p, n, alb; float rough, sss, spec; int what; }; // what: 0 none 1 creature 2 grass 3 ground
struct Ctx { int kind; bool asleep; float3 eye[2]; };

static uint pcg(thread uint& s) { s = s * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
static float rnd(thread uint& s) { return float(pcg(s) >> 8) / 16777216.0; }
static float h1(float3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
static float vn(float3 x) { float3 i = floor(x), f = fract(x); f = f*f*(3-2*f);
    return mix(mix(mix(h1(i), h1(i+float3(1,0,0)), f.x), mix(h1(i+float3(0,1,0)), h1(i+float3(1,1,0)), f.x), f.y),
               mix(mix(h1(i+float3(0,0,1)), h1(i+float3(1,0,1)), f.x), mix(h1(i+float3(0,1,1)), h1(i+float3(1,1,1)), f.x), f.y), f.z); }
static float fbm(float3 p) { return .5*vn(p) + .27*vn(p*2.1) + .15*vn(p*4.3) + .08*vn(p*8.9); }
static float3 srgb(uint h) { float3 c = float3((h>>16)&255, (h>>8)&255, h&255) / 255.0; return pow(c, 2.2); }

static float smin(float a, float b, float k) { float h = max(k - abs(a-b), 0.0) / k; return min(a,b) - h*h*h*k/6.0; }
static float smax(float a, float b, float k) { return -smin(-a, -b, k); }
static float ell(float3 p, float3 r) { float k0 = length(p/r), k1 = length(p/(r*r)); return k0 * (k0 - 1.0) / max(k1, 1e-4); }
static float cap(float3 p, float3 a, float3 b, float ra, float rb) { float3 pa = p-a, ba = b-a; float h = saturate(dot(pa,ba)/dot(ba,ba)); return length(pa - ba*h) - mix(ra, rb, h); }
static float cone(float3 p, float r1, float r2, float h) { float b = (r1-r2)/h, a = sqrt(1-b*b); float2 q = float2(length(p.xz), p.y); float k = dot(q, float2(-b,a));
    if (k < 0) return length(q) - r1; if (k > a*h) return length(q - float2(0,h)) - r2; return dot(q, float2(a,b)) - r1; }

// Body without limbs or eyes. mat: 0 skin, 1 leafy or cap part, 2 stem, 5 flower face
static float torso(float3 p, int kind, thread int& mat) {
    mat = 0; float d, e;
    if (kind == 0) { // drop, tip leaning over
        float3 q = p; float u = max(p.y - 1.0, 0.0); q.x -= 0.17*u*u; q.z += 0.05*u*u; d = cone(q - float3(0,.80,0), .50, .035, 1.18) * .92;
    } else if (kind == 1) { // acorn
        d = ell(p - float3(0,.80,0), float3(.55,.55,.53)); d = smin(d, length(p - float3(0,.28,0)) - .05, .18);
        float3 q = p - float3(.01,1.03,0); q.y += .05*q.x; float ang = atan2(q.z,q.x);
        float scale = .010 * sin(ang*17 + floor(q.y*11)*1.57) * sin(q.y*34);
        e = smax(ell(q, float3(.655,.47,.64)) - scale, -(q.y + .05 + .02*sin(ang*3)), .09);
        if (e < d) { d = e; mat = 1; }
        e = smin(cap(p, float3(0,1.42,0), float3(.03,1.60,0), .065, .045), cap(p, float3(.03,1.60,0), float3(.11,1.70,.02), .045, .055), .03);
        if (e < d) { d = e; mat = 2; }
    } else if (kind == 2) { // hibiscus: face, five wide ruffled petals, long stamen, small green body
        d = cone(p - float3(0,.42,0), .20, .11, .46);
        float3 c = p - float3(.02,1.34,.02); e = ell(c, float3(.36,.35,.32));
        if (e < d) { d = e; mat = 5; }
        float a = atan2(c.y,c.x) - 1.5708, id0 = round(a/1.2566371);
        for (int k = -1; k <= 1; k++) { float id = id0 + k, t = id*1.2566371 + 1.5708, v = fmod(id + 10.0, 5.0);
            float2 q = float2(cos(t)*c.x + sin(t)*c.y, -sin(t)*c.x + cos(t)*c.y); float2 m = q - float2(.50,0); float w = atan2(m.y, m.x);
            float rim = .350 + .05*cos(w) + .016*sin(w*9 + v*2) + .010*sin(w*15 + v), out = smoothstep(.35,.85,q.x);
            float z = -.07 - .17*smoothstep(-.12,-.40,c.y)*smoothstep(.45,.10,abs(c.x)) + .15*out - .30*out*out + .26*q.y + .045*out*sin(q.y*15 + v*1.7) - .03*cos(q.y*40)*smoothstep(.06,.0,abs(q.y)) * .3;
            e = smax(length(m*float2(1,.96)) - rim, abs(c.z - z) - mix(.032, .014, out), .02) * .42; if (e < d) { d = e; mat = 1; } }
        // The stamen: a long curved column with pollen along it and five tips
        const float3 st[4] = { float3(.02,1.62,.24), float3(.05,1.76,.44), float3(.11,1.93,.56), float3(.20,2.09,.60) };
        for (int i = 0; i < 3; i++) { e = cap(p, st[i], st[i+1], .036 - .004*i, .032 - .004*i); if (e < d) { d = smin(d, e, .01); mat = 6; } }
        for (int i = 0; i < 12; i++) { float u = .28 + .058*i, g = i*2.4; float k = u*3; int j = min(int(k), 2); float3 o = mix(st[j], st[j+1], k - j);
            e = length(p - o - float3(cos(g)*.072, sin(g)*.040, sin(g)*.060)) - .034; if (e < d) { d = e; mat = 7; } }
        for (int i = 0; i < 5; i++) { float g = i*1.2566; e = length(p - st[3] - float3(.02 + cos(g)*.055, .035 + sin(g)*.05, .01)) - .027; if (e < d) { d = e; mat = 8; } }
    } else if (kind == 3) { // pear
        float3 q = p; q.x += .06*sin(p.y*2.2); d = ell(q - float3(0,.80,0), float3(.53,.52,.51)); d = smin(d, length(q - float3(.03,1.42,0)) - .25, .55);
        e = min(cap(p, float3(-.02,1.62,0), float3(0,1.80,0), .035, .030), cap(p, float3(0,1.80,0), float3(.06,1.93,.01), .030, .045));
        if (e < d) { d = e; mat = 2; }
        float3 l = p - float3(.02,1.78,.02); float an = .45; l = float3(cos(an)*l.x + sin(an)*l.y, -sin(an)*l.x + cos(an)*l.y, l.z);
        float u = saturate(l.x/.58); float y = l.y - .16*sin(u*2.7) - .25*l.z*l.z; float wd = .19*pow(sin(pow(u,.75)*3.14159), .8);
        e = max(max(abs(l.z - .05*sin(u*3)) - wd, abs(y) - .010), max(-l.x, l.x - .58)) * .55; if (e < d) { d = e; mat = 1; }
    } else if (kind == 4) { // rock
        float3 q = p - float3(0,.80,0); 
        const float4 cut[13] = { float4(.10,.12,1,.47), float4(-.85,.25,.62,.52), float4(.90,-.05,.50,.53), float4(.45,.85,.45,.47), float4(-.35,.95,.30,.46), float4(.15,-.75,.70,.47),
            float4(-.70,-.65,.35,.52), float4(.75,-.70,.10,.54), float4(0,-1,0,.46), float4(0,.2,-1,.48), float4(-1,0,-.3,.57), float4(1,.45,-.2,.55), float4(.1,1,-.3,.50) };
        d = -9; for (int i = 0; i < 13; i++) d = smax(d, dot(q, normalize(cut[i].xyz)) - cut[i].w, .035);
        d += (fbm(q*3.2) - .5)*.075 + (vn(q*11) - .5)*.014; d *= .85;
        const float3 f[17] = { float3(0.030,1.180,0.000), float3(-0.020,1.320,0.004), float3(-0.035,1.460,0.008), float3(-0.020,1.580,0.012), float3(-0.020,1.620,0.016), float3(0.030,1.735,0.020), float3(0.134,1.791,0.024), float3(0.243,1.773,0.028), float3(0.313,1.697,0.032), float3(0.321,1.601,0.036), float3(0.273,1.527,0.040), float3(0.196,1.502,0.044), float3(0.126,1.526,0.048), float3(0.091,1.583,0.052), float3(0.098,1.642,0.056), float3(0.135,1.678,0.060), float3(0.180,1.682,0.064) };
        e = 9; for (int i = 0; i < 16; i++) e = smin(e, cap(p, f[i], f[i+1], .056 - .0018*i, .0542 - .0018*i), .012);
        if (e < d) { d = e; mat = 1; }
    } else { // aubergine
        float3 q = p; float u = p.y - .7; q.x += .10*u*u - .03; d = cone(q - float3(0,.72,0), .42, .25, .86);
        float a = atan2(q.z,q.x); float lobe = pow(abs(cos(a*2.5 + .5)), .8); float edge = 1.66 - .34*lobe - .03*sin(a*3);
        e = max(d - .028 - .02*lobe*smoothstep(1.55,1.3,q.y), edge - q.y) * .7; if (e < d) { d = e; mat = 1; }
        e = smin(cap(p, float3(-.06,1.78,0), float3(-.07,1.94,0), .075, .055), cap(p, float3(-.07,1.94,0), float3(-.16,2.06,.02), .055, .065), .04);
        if (e < d) { d = e; mat = 1; }
    }
    return d;
}
static float3 untilt(float3 p, int kind, bool asleep) {
    const float lean[6] = { .05, -.06, .07, -.04, .05, -.05 }; float a = lean[kind] * (asleep ? 2.4 : 1.0);
    if (asleep) p.y += .26; return float3(cos(a)*p.x + sin(a)*p.y, -sin(a)*p.x + cos(a)*p.y, p.z);
}
static float map(float3 w, thread const Ctx& c, thread int& mat) {
    float far = length(w - float3(0,1.05,0)) - 1.45; if (far > .4) { mat = 0; return far; }
    float3 p = untilt(w, c.kind, c.asleep); float d = torso(p, c.kind, mat); int m2 = 0;
    // Limbs grow out of the body
    const float hip[6] = { .17, .19, .09, .19, .21, .15 }, sh[6] = { .40, .46, .13, .42, .44, .34 }, shy[6] = { .78, .72, .74, .72, .74, .84 };
    const float4 hand[6] = { float4(.66,.42,.60,.98), float4(.72,.44,.74,.46), float4(.46,.44,.44,.98), float4(.68,.40,.66,.46), float4(.72,.46,.74,.40), float4(.56,.46,.60,.52) };
    float limb = 9; int k = c.kind;
    for (int i = 0; i < 2; i++) { float s = i ? 1 : -1; float f = i ? .03 : -.02;
        limb = min(limb, smin(cap(p, float3(s*hip[k],.44,.02), float3(s*(hip[k]+.02),.05,.03+f), .060, .036), ell(p - float3(s*(hip[k]+.035),.035,.09+f), float3(.062,.036,.100)), .05));
        float2 hp = i ? hand[k].zw : hand[k].xy; if (c.asleep) hp = float2(sh[k]+.20, .40);
        float3 a = float3(s*sh[k]*.80, shy[k], .08), b = float3(s*hp.x, hp.y, .17), e = (a+b)*.5 + float3(s*.07, hp.y > .8 ? -.10 : .05, .04);
        limb = min(limb, smin(smin(cap(p, a, e, .046, .034), cap(p, e, b, .034, .024), .03), length(p-b) - .034, .03)); }
    if (mat == 0 || limb < d) { float j = smin(d, limb, mat == 0 ? .13 : .01); if (limb < d) mat = 0; d = j; }
    // Eyes seated in a soft rim of skin
    for (int i = 0; i < 2; i++) { float3 e = c.eye[i]; 
        if (!c.asleep) { float rim = length(p - e - float3(0,.008,-.036)) - .133; if (mat == 0 || mat == 5) d = smin(d, rim, .07); else if (rim < d) { d = rim; mat = k == 2 ? 5 : 0; }
            float b = length(p - e) - .122; if (b < d) { d = b; m2 = 3 + i*10; } }
        else { float3 q = p - e; float crease = abs(q.y + .030 + .55*q.x*q.x*-1.0 + .012); float lid = length(q) - .124 + .012*smoothstep(.016,.0,crease)*step(0.0,q.z);
            float was = d; d = smin(d, lid, .05); if (lid < was && (mat == 1)) mat = k == 2 ? 5 : 0; if (lid < .004 && crease < .010 && q.z > .03) m2 = 4; } }
    if (m2) mat = m2; return d;
}
static float3 nrm(float3 p, thread const Ctx& c) { int m; float2 e = float2(1,-1)*.0012; return normalize(e.xyy*map(p+e.xyy,c,m) + e.yyx*map(p+e.yyx,c,m) + e.yxy*map(p+e.yxy,c,m) + e.xxx*map(p+e.xxx,c,m)); }

static void skin(float3 w, thread const Ctx& c, int mat, thread Hit& h) {
    float3 p = untilt(w, c.kind, c.asleep); float soft = fbm(p*2.6), fine = fbm(p*13); h.sss = 1; h.spec = 1; h.rough = .34;
    const uint col[6] = { 0x1668D8, 0xB85A1C, 0x458E28, 0x86BC1C, 0x33373F, 0x5A1C90 }; float3 a = srgb(col[c.kind]);
    if (c.kind == 0) { a = mix(a, srgb(0x6FD0FF), smoothstep(1.2,2.0,p.y)*.55 + smoothstep(.55,.25,p.y)*.35); h.rough = .16; }
    if (c.kind == 1) { a *= .72 + .6*fbm(float3(p.x*9,p.y*1.2,p.z*9)); a = mix(a, srgb(0xE9B06C), smoothstep(.55,.2,p.y)*.5); h.rough = .30; h.sss = .5; }
    if (c.kind == 3) { a = mix(a, srgb(0xD6DE4A), smoothstep(.45,.7,soft)*.7); a = mix(a, srgb(0x6E8B1C), smoothstep(.72,.82,vn(p*34))*.30); h.rough = .32; }
    if (c.kind == 4) { a *= .55 + .9*fine; a = mix(a, srgb(0x6E7480), smoothstep(.56,.7,fbm(p*5+9))*.5); h.sss = 0; h.rough = .62; if (fbm(p*4 + 3) + .35*p.y > 1.03) { a = srgb(0x4A6030)*(.6+.8*fine); h.rough = .95; } }
    if (c.kind == 5) { a *= .75 + .5*fbm(float3(p.x*7,p.y*.8,p.z*7)); a = mix(a, srgb(0xA86BD0), smoothstep(.55,.25,p.y)*.4); h.rough = .15; }
    a *= .88 + .24*soft;
    if (mat == 1) { h.rough = .5;
        if (c.kind == 1) { a = srgb(0x5B3419)*(.55+.9*fine); h.sss = 0; h.rough = .7; }
        else if (c.kind == 2) { float3 q = p - float3(.02,1.34,.02); float r = length(q.xy), t = atan2(q.y,q.x); a = mix(srgb(0xE8305A), srgb(0xFF7C8E), smoothstep(.55,.95,r)); // dark throat, paler rim, fine veins
            a = mix(srgb(0x6E0A30), a, smoothstep(.38,.62,r + .025*sin(t*25))) * (.84 + .32*vn(float3(t*16, r*2, 1))); h.rough = .42; }
        else { a = mix(srgb(0x2F7D26), srgb(0x79B945), fbm(p*float3(5,2,5))*1.1); if (c.kind == 3) { h.rough = .38; } } }
    if (mat == 2) { a = srgb(0x6A4526)*(.6+.8*fbm(p*float3(14,4,14))); h.sss = 0; h.rough = .8; }
    if (mat == 5) { a = mix(srgb(0xD21F52), srgb(0xF4557C), soft*.9); a *= .9+.2*vn(p*30); h.rough = .4; }
    if (mat == 6) { a = srgb(0xFFC9B8); h.rough = .4; } if (mat == 7) { a = srgb(0xFFCB1E)*(.85+.3*fine); h.rough = .6; } if (mat == 8) { a = srgb(0xC4123E); h.rough = .35; }
    if (mat == 3 || mat == 13) { float3 e = c.eye[mat == 13]; float3 g = normalize(float3(mat == 13 ? .10 : -.10, .05, 1)); float k = dot(normalize(p - e), g); a = mix(float3(.86,.85,.80), float3(.004), smoothstep(.845,.865,k)); h.sss = 0; h.rough = .06; }
    if (mat == 4) { a *= .10; h.sss = 0; }
    h.alb = clamp(a, .002, .92);
}

// n is the time of day: 0 midday, 1 night, 2 morning, 3 evening
static float3 sunDir(int n) { return normalize(n == 2 ? float3(-.78,.46,.42) : n == 3 ? float3(.80,.42,.40) : float3(-.55,.78,.42)); }
static float3 sunCol(int n) { if (n == 2) return float3(1.0,.74,.54)*4.9; if (n == 3) return float3(1.0,.62,.30)*5.6; return n ? float3(.50,.72,1.15)*1.15 : float3(1.0,.88,.66)*5.2; }
static float3 sky(float3 d, int n) { float t = saturate(d.y*.5+.5);
    if (n > 1) return mix(n == 2 ? float3(.17,.15,.10) : float3(.15,.10,.09), n == 2 ? float3(.56,.52,.66) : float3(.46,.34,.56), smoothstep(.35,.9,t)) + (n == 2 ? float3(.34,.30,.34) : float3(.30,.20,.26)) * smoothstep(.75,.98,dot(d, normalize(float3(n == 2 ? .55 : -.55,.55,.63)))) * .8;
    float3 c = n ? mix(float3(.02,.045,.04), float3(.10,.19,.34), t) : mix(float3(.13,.17,.07), float3(.42,.56,.74), smoothstep(.35,.9,t));
    c += (n ? float3(.10,.16,.24) : float3(.5,.48,.42)) * smoothstep(.75,.98,dot(d, normalize(float3(.55,.55,.63)))) * .8; return c; } // soft fill on the right

static Hit trace(ray r, primitive_acceleration_structure as, device const packed_float3* vb, device const packed_float3* cb, thread const Ctx& c, bool tris, bool ground) {
    Hit h; h.t = 1e9; h.what = 0; h.rough = 1; h.sss = 0; h.spec = 0;
    if (tris) { intersector<triangle_data> it; auto x = it.intersect(r, as);
        if (x.type == intersection_type::triangle) { h.t = x.distance; h.what = 2; uint i = x.primitive_id*3; float3 a = vb[i], b = vb[i+1], q = vb[i+2]; h.n = normalize(cross(b-a, q-a));
            float2 uv = x.triangle_barycentric_coord; h.alb = float3(cb[i])*(1-uv.x-uv.y) + float3(cb[i+1])*uv.x + float3(cb[i+2])*uv.y; h.spec = .5; h.rough = .45; } }
    if (ground && r.direction.y < -1e-4) { float t = -r.origin.y / r.direction.y; if (t > r.min_distance && t < h.t) { h.t = t; h.what = 3; h.n = float3(0,1,0); h.alb = float3(.05,.085,.022); h.spec = 0; h.rough = 1; } }
    if (c.kind >= 0) { float3 o = r.origin - float3(0,1.05,0); float b = dot(o, r.direction), q = dot(o,o) - 1.9*1.9, D = b*b - q;
        if (D > 0) { float t = max(r.min_distance, -b - sqrt(D)), end = min(h.t, -b + sqrt(D)); int m;
            for (int i = 0; i < 140 && t < end; i++) { float d = map(r.origin + r.direction*t, c, m); if (d < .0009) { h.t = t; h.what = 1; break; } t += d*.85; }
            if (h.what == 1) { float3 p = r.origin + r.direction*h.t; map(p, c, m); h.n = nrm(p, c); skin(p, c, m, h); 
                if (m == 0 || m == 5) { float3 g = float3(vn(p*46), vn(p*46+31), vn(p*46+67)) - .5; h.n = normalize(h.n + g*(c.kind == 4 ? .5 : .05)); } } } }
    h.p = r.origin + r.direction*h.t; if (h.what != 1 && dot(h.n, r.direction) > 0) h.n = -h.n; return h;
}
static bool blocked(float3 p, float3 d, primitive_acceleration_structure as, thread const Ctx& c, bool tris, bool ground) {
    if (tris) { intersector<triangle_data> it; it.accept_any_intersection(true); if (it.intersect(ray(p, d, .002, 200), as).type != intersection_type::none) return true; }
    if (ground && d.y < 0 && p.y > 0) return true;
    if (c.kind >= 0) { float t = .004; int m; for (int i = 0; i < 90 && t < 4; i++) { float e = map(p + d*t, c, m); if (e < .0006) return true; t += max(e*.85, .002); } } return false;
}
static float3 onb(float3 n, float3 v) { float s = n.z >= 0 ? 1 : -1, a = -1/(s+n.z), b = n.x*n.y*a; return v.x*float3(1+s*n.x*n.x*a, s*b, -s*n.x) + v.y*float3(b, s+n.y*n.y*a, -n.y) + v.z*n; }
static float3 cosd(float3 n, thread uint& s) { float a = rnd(s)*6.2831853, u = rnd(s); return onb(n, float3(cos(a)*sqrt(u), sin(a)*sqrt(u), sqrt(1-u))); }
static float3 ball(thread uint& s) { float z = rnd(s)*2-1, a = rnd(s)*6.2831853, r = sqrt(1-z*z); return float3(r*cos(a), r*sin(a), z); }

// Out-of-focus meadow behind the hill
static float3 distance_view(float2 uv, int n) {
    float y = uv.y; float3 top = n ? float3(.010,.022,.055) : float3(.62,.80,.80), mid = n ? float3(.030,.065,.085) : float3(.92,.90,.62), low = n ? float3(.010,.035,.028) : float3(.24,.40,.10);
    if (n == 2) { top = float3(.56,.68,.88); mid = float3(1.0,.64,.44); low = float3(.30,.38,.17); } if (n == 3) { top = float3(.56,.42,.66); mid = float3(1.0,.50,.24); low = float3(.20,.22,.07); }
    float3 c = mix(top, mid, smoothstep(.0,.30,y)); c = mix(c, low, smoothstep(.24,.44,y + .05*(vn(float3(uv.x*5,2,3))-.5)));
    for (int i = 0; i < 26; i++) { float3 k = float3(i, 4.2, 1.7); float2 o = float2(h1(k), .20 + .25*h1(k+5)); float r = .018 + .035*h1(k+9); float2 q = (uv - o)*float2(1,1.18); 
        c += (n == 2 ? float3(.34,.24,.20) : n == 3 ? float3(.42,.24,.06) : n ? float3(.02,.06,.07) : float3(.30,.34,.10)) * smoothstep(r, r*.45, length(q)) * (.06 + .26*h1(k+3)); } return c;
}

kernel void render(constant Params& P [[buffer(0)]], device float4* acc [[buffer(1)]], primitive_acceleration_structure as [[buffer(2)]],
                   device const packed_float3* vb [[buffer(3)]], device const packed_float3* cb [[buffer(4)]], uint2 g [[thread_position_in_grid]]) {
    uint s = (g.x + g.y*P.w)*9781u + P.seed*6271u + 77u; pcg(s); pcg(s);
    Ctx c; c.kind = P.backdrop ? -1 : P.kind; c.asleep = P.asleep; int n = P.night; bool tris = P.tris > 0, ground = !P.backdrop;
    if (c.kind >= 0) { const float ex[6] = { .25,.27,.19,.27,.24,.215 }, ey[6] = { .98,.79,1.37,.94,.86,1.14 };
        for (int i = 0; i < 2; i++) { float3 p = float3(i ? ex[c.kind] : -ex[c.kind], ey[c.kind] + (i ? .012 : 0), 1.2); int m; for (int k = 0; k < 60; k++) p.z -= torso(p, c.kind, m)*.8; c.eye[i] = p - float3(0,0,.045); } }
    float3 sun = sunDir(n), E = sunCol(n); float4 sum = 0;
    for (int it = 0; it < P.spp; it++) {
        float2 uv = (float2(g) + float2(rnd(s), rnd(s))) / float2(P.w, P.h); ray r;
        if (P.backdrop) { float pitch = -.2234, hf = tan(.20944); float3 o = float3(0,12,33), f = float3(0,sin(pitch),-cos(pitch)), u = float3(0,cos(pitch),sin(pitch));
            float3 d = normalize(f + float3(1,0,0)*(uv.x*2-1)*hf*P.w/P.h + u*(1-uv.y*2)*hf); float3 fp = o + d*(41/dot(d,f)); float a = rnd(s)*6.28318, q = sqrt(rnd(s))*.42; o += float3(1,0,0)*cos(a)*q + u*sin(a)*q; r = ray(o, normalize(fp-o), .01, 400);
        } else { float pitch = -.28; float3 f = float3(0,sin(pitch),-cos(pitch)), u = float3(0,cos(pitch),sin(pitch)), o = float3(0,.98,0) - f*40; float hf = 1.42/40;
            r = ray(o, normalize(f + float3(1,0,0)*(uv.x*2-1)*hf + u*(1-uv.y*2)*hf), .01, 400); }
        float3 L = 0, T = 1; float alpha = 1; bool stop = false;
        for (int b = 0; b < 5 && !stop; b++) {
            Hit h;
            if (b == 0 && P.layer) { Ctx none = c; none.kind = -1; // the camera skips the other layers; light still meets everything
                h = trace(r, as, vb, cb, P.layer == 2 ? c : none, P.layer != 2 && tris, ground);
                if (P.layer == 2 && h.what != 1) { alpha = 0; break; }
                if (P.layer == 3) { bool front = h.what == 2 && h.p.z > .12; if (front) { Hit k = trace(r, as, vb, cb, c, false, false); front = k.what != 1 || k.t > h.t; } if (!front) { alpha = 0; break; } }
            } else h = trace(r, as, vb, cb, c, tris, ground);
            if (h.what == 0) { if (b == 0) { if (P.backdrop) L = distance_view(uv, n); else alpha = 0; } else L += T*sky(r.direction, n); break; }
            float3 sd = normalize(sun + ball(s)*.05);
            if (b == 0 && h.what == 3) { // only its shadow is kept
                float k = .5*blocked(h.p + float3(0,.003,0), sd, as, c, tris, false) + .5*blocked(h.p + float3(0,.003,0), cosd(h.n, s), as, c, tris, false);
                alpha = k*.80*smoothstep(1.35,.55,length(h.p.xz*float2(1,.8))); L = (n == 1 ? float3(.002,.006,.008) : float3(.010,.018,.005)); break; }
            float3 v = -r.direction; float nv = saturate(dot(h.n, v)); float F = h.spec*(.04 + .96*pow(1-nv,5)*(1-h.rough*.8));
            // Sun glint
            if (h.spec > 0) { float3 hv = normalize(v+sd); float a = max(h.rough*h.rough, .004), nh = saturate(dot(h.n,hv)), D = a*a/(3.14159*pow(nh*nh*(a*a-1)+1,2)); float nl = dot(h.n,sd);
                if (nl > 0 && !blocked(h.p + h.n*.003, sd, as, c, tris, ground)) L += T*E*min(D*.04*h.spec/(4*max(nv,.15)), 6.0)*(nl > 0 ? 1 : 0)*.6; }
            if (rnd(s) < F) { float3 d = normalize(reflect(r.direction, h.n) + ball(s)*h.rough*h.rough); if (dot(d,h.n) < 0) break; r = ray(h.p + h.n*.003, d, .002, 400); continue; }
            float3 p = h.p, N = h.n;
            if (h.what == 1 && h.sss > 0 && rnd(s) < h.sss) { // light wanders through the flesh
                float3 A = h.alb, al = 1 - exp(-5.09406*A + 2.61188*A*A - 4.31805*A*A*A); float3 q = p - N*.004; float3 d = -cosd(N, s); int m; bool out = false; float3 W = 1;
                for (int k = 0; k < 140; k++) { float3 q2 = q - d*log(max(rnd(s),1e-6))*.015; if (map(q2, c, m) > 0) { float3 lo = q, hi = q2; for (int j = 0; j < 9; j++) { float3 md = (lo+hi)*.5; if (map(md,c,m) > 0) hi = md; else lo = md; } p = hi; N = nrm(p, c); out = true; break; }
                    q = q2; W *= al; d = ball(s); if (max3(W.x,W.y,W.z) < .01) break; }
                if (!out) break; T *= W;
            } else T *= h.alb;
            float nl = dot(N, sd); float3 o = p + N*.004;
            if (h.what == 2) { float k = abs(nl)*(nl > 0 ? .75 : .65); if (!blocked(p + (nl > 0 ? N : -N)*.003, sd, as, c, tris, ground)) L += T*E*k/3.14159*1.5; if (rnd(s) < .4) { N = -N; } o = p + N*.003; }
            else if (nl > 0 && !blocked(o, sd, as, c, tris, ground)) L += T*E*nl/3.14159*1.5;
            r = ray(o, cosd(N, s), .002, 400);
        }
        L = min(L, 6.0); sum += float4(L*alpha, alpha);
    }
    acc[g.x + g.y*P.w] += sum;
}
