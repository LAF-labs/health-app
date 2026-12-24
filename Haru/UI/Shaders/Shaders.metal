// Real-time visuals ported from the design canvas WebGL shaders:
// the glass water vessel, the moon, and the glass heart.
// Used from SwiftUI through `colorEffect` (iOS 17+).

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// ---------------------------------------------------------------- shared

// `scripts/watch/render.py` defines WATCH: on a wrist-sized picture the hard ends of a reflection and
// the ripples read as corners, so its frames get wider, calmer versions of them.
#ifdef WATCH
constant float SOFT = 3.;            // feather of the big lights
constant float RIPPLE = .3;          // height of the resting waves
#else
constant float SOFT = 1.;
constant float RIPPLE = 1.;
#endif

static float hash3(float3 p) {
    p = fract(p * .3183099 + .1); p *= 17.;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
static float noise3(float3 x) {
    float3 i = floor(x), f = fract(x); f = f * f * (3. - 2. * f);
    return mix(mix(mix(hash3(i), hash3(i + float3(1, 0, 0)), f.x), mix(hash3(i + float3(0, 1, 0)), hash3(i + float3(1, 1, 0)), f.x), f.y),
               mix(mix(hash3(i + float3(0, 0, 1)), hash3(i + float3(1, 0, 1)), f.x), mix(hash3(i + float3(0, 1, 1)), hash3(i + float3(1, 1, 1)), f.x), f.y), f.z);
}
static float fbm(float3 p, int octaves) {
    float a = .5, s = 0.;
    for (int i = 0; i < octaves; i++) { s += a * noise3(p); p = p * 2.03 + float3(1.7, 9.2, 3.1); a *= .5; }
    return s;
}
static float fbm(float3 p) { return fbm(p, 5); }
static float2x2 rot(float a) { float c = cos(a), s = sin(a); return float2x2(float2(c, -s), float2(s, c)); }
static float3 tone(float3 c) { c = 1. - exp(-max(c, float3(0.)) * 1.15); return pow(c, float3(1. / 2.2)); }
static half4 outColor(float3 col, float alpha) {
    alpha = clamp(alpha, 0., 1.);
    return half4(half3(clamp(col, 0., 1.) * alpha), half(alpha));
}

// ---------------------------------------------------------------- water

// `up` points away from gravity in the vessel's own frame; `across` and `depth` span the resting
// surface, and `level` is how far along `up` that surface sits.
struct WaterU { float3 up; float3 across; float3 depth; float2 pose; float4 ripple; float phase; float energy; float level; };

// The vessel is a droplet with one smooth wall from its round belly to its soft tip: at height y the
// radius squared is k (y - bottom)(top - y)(reach - y), a single curve with no seam to catch the light.
// The inner wall is a second such curve, fitted to sit one glass thickness inside the outer one.
// The same numbers are in `Drop` in FluidSim.swift.
constant float4 OUTER = float4(-1.66, 1.58, 2.08, 0.1874);     // bottom, top, reach, k
constant float4 INNER = float4(-1.607, 1.527, 1.902, 0.1960);
constant float IOR = 1.49;
constant float WATER = 1.333;

static float3x3 rx(float a) { float c = cos(a), s = sin(a); return float3x3(float3(1, 0, 0), float3(0, c, s), float3(0, -s, c)); }
static float3x3 rz(float a) { float c = cos(a), s = sin(a); return float3x3(float3(c, s, 0), float3(-s, c, 0), float3(0, 0, 1)); }

/// Radius squared of a wall at a height, and how fast it changes with height.
static float wallSq(float4 w, float y) { return w.w * (y - w.x) * (w.y - y) * (w.z - y); }
static float wallSlope(float4 w, float y) {
    return w.w * (3. * y * y - 2. * (w.x + w.y + w.z) * y + w.x * w.y + w.x * w.z + w.y * w.z);
}
/// Negative inside the wall.
static float wallAt(float4 w, float3 o, float3 d, float t) {
    float3 p = o + d * t;
    return dot(p.xz, p.xz) - wallSq(w, p.y);
}
/// One crossing of the wall between a point outside (`a`) and a point inside (`b`).
static float crossing(float4 w, float3 o, float3 d, float a, float b) {
    for (int i = 0; i < 5; i++) {
        float m = (a + b) * .5;
        if (wallAt(w, o, d, m) > 0.) a = m; else b = m;
    }
    float t = (a + b) * .5;
    for (int i = 0; i < 3; i++) {
        float3 p = o + d * t;
        float slope = 2. * dot(p.xz, d.xz) - wallSlope(w, p.y) * d.y;
        if (abs(slope) > .00001) t = clamp(t - wallAt(w, o, d, t) / slope, min(a, b), max(a, b));
    }
    return t;
}
constant float MISS = 1e4;
/// Where a ray enters a wall of the droplet, or leaves it (`side` 0 or 1). No caller needs both, and
/// finding one is most of the work of a pixel.
static float vessel(float3 o, float3 d, float4 w, float side) {
    float miss = side < .5 ? MISS : -MISS;
    // Only between the wall's bottom and top, and near the vessel.
    float near = -dot(o - float3(0., (w.x + w.y) * .5, 0.), d);
    float ta = near - 2.2, tb = near + 2.2;
    if (abs(d.y) > .00001) {
        float t1 = (w.x - o.y) / d.y, t2 = (w.y - o.y) / d.y;
        ta = max(ta, min(t1, t2)); tb = min(tb, max(t1, t2));
    } else if (o.y <= w.x || o.y >= w.y) return miss;
    if (ta >= tb) return miss;
    // Along the ray the wall's equation is a cubic; the deepest point inside is where its slope is zero.
    float s1 = w.x + w.y + w.z, s2 = w.x * w.y + w.x * w.z + w.y * w.z;
    float a3 = -w.w * d.y * d.y * d.y;
    float a2 = dot(d.xz, d.xz) - w.w * (3. * o.y - s1) * d.y * d.y;
    float a1 = 2. * dot(o.xz, d.xz) - w.w * (3. * o.y * o.y - 2. * s1 * o.y + s2) * d.y;
    float tm = (ta + tb) * .5;
    if (abs(a3) > .000001) {
        float disc = a2 * a2 - 3. * a3 * a1;
        if (disc >= 0.) {
            float s = sqrt(disc), r1 = clamp((-a2 - s) / (3. * a3), ta, tb), r2 = clamp((-a2 + s) / (3. * a3), ta, tb);
            tm = wallAt(w, o, d, r1) < wallAt(w, o, d, r2) ? r1 : r2;
        }
    } else if (abs(a2) > .000001) tm = clamp(-a1 / (2. * a2), ta, tb);
    if (wallAt(w, o, d, tm) >= 0.) return miss;
    return crossing(w, o, d, side < .5 ? ta : tb, tm);
}
static float3 normalAt(float3 p, float4 w) { return normalize(float3(2. * p.x, -wallSlope(w, p.y), 2. * p.z)); }
/// Inner radius of the droplet at a height.
static float dropRadius(float y) { return sqrt(max(0., wallSq(INNER, y))); }
static float panel(float3 d, float3 center, float2 size, float feather) {
    float3 z = normalize(center), x = normalize(cross(float3(0., 1., 0.), z)), y = cross(z, x);
    float facing = dot(d, z);
    float2 q = float2(dot(d, x), dot(d, y)) / max(.001, facing);
    // Round all the way, so a light's reflection ends in a curve instead of a straight cut.
    float r = min(size.x, size.y);
    float2 e = abs(q) - size + r;
    float edge = length(max(e, float2(0.))) + min(max(e.x, e.y), 0.) - r;
    return (1. - smoothstep(-feather, feather, edge)) * step(.001, facing);
}
/// A long, narrow light that thins and dims to nothing at both ends: with ends of its own, its image in
/// the curved glass stops short with corners. The first size is always the long half, `along` its direction.
static float strip(float3 d, float3 center, float3 along, float2 size, float feather) {
    float3 z = normalize(center), y = normalize(along - z * dot(along, z)), x = cross(y, z);
    float facing = dot(d, z);
    float2 q = float2(dot(d, y), dot(d, x)) / max(.001, facing);
    float reach = q.x / size.x, left = max(0., 1. - reach * reach);
    return smoothstep(-feather, feather, size.y * left - abs(q.y)) * left * left * step(.001, facing);
}
/// The lights around the vessel. `thin` dims the two hairline strip lights: near the tip their
/// reflections shrink under a pixel and would break into dots.
/// Kept out of line: copied into its callers, it takes the GPU driver over twice as long to prepare
/// the shader when the app first shows it, and draws no faster.
static __attribute__((noinline)) float3 studio(float thin, float3 d) {
    d = normalize(d);
    float3 c = float3(.00045, .0008, .0021);
    c += float3(.0012, .0025, .006) * pow(max(0., d.y * .5 + .5), 2.);
    float key = panel(d, float3(-.85, .75, .20), float2(.56, .50), .11 * SOFT);
    float3 keyColor = mix(float3(5.5, 7., 10.), float3(12., 13.5, 15.), smoothstep(.28, .92, d.y));
    c += keyColor * key;
    c += float3(.8, 1.05, 1.6) * pow(max(0., dot(d, normalize(float3(-.65, .72, .30)))), 4.);
    c += float3(.09, .14, .27) * panel(d, float3(-.73, .58, .54), float2(.55, .72), .16 * SOFT);
    c += thin * float3(2.0, 3.35, 5.1) * strip(d, float3(-.60, .02, -.80), float3(0., 1., 0.), float2(2.3, .012), .008);
    c += float3(.32, .58, 1.25) * strip(d, float3(-.95, .02, -.28), float3(0., 1., 0.), float2(2.2, .070), .045);
    c += thin * float3(3.8, 5.1, 6.9) * strip(d, float3(.64, .05, -.77), float3(0., 1., 0.), float2(2.3, .014), .008);
    c += float3(.50, .74, 1.25) * strip(d, float3(.95, .08, -.25), float3(0., 1., 0.), float2(1.9, .080), .045);
    c += float3(.51, .38, .92) * strip(d, float3(.14, .91, -.39), float3(1., 0., 0.), float2(.75, .030), .022);
    c += float3(.70, 1.4, 2.7) * strip(d, float3(.04, -.88, .45), float3(1., 0., 0.), float2(1.0, .10), .06 * SOFT);
    c += float3(.15, .34, .57) * strip(d, float3(-.10, .27, -.96), float3(1., 0., 0.), float2(1.5, .10), .08);
    return c;
}
/// What a ray sees leaving the glass: the lights through the wall, easing into their mirror image as
/// the ray nears the angle where it can no longer leave (a hard switch there draws a jagged, fringed line).
static float3 spectral(float thin, float3 d, float3 n, float eta) {
    float cosine = dot(n, d);
    float leaves = 1. - eta * eta * (1. - cosine * cosine);
    // Only rays near that angle see both, so only they look at the lights twice.
    float through = smoothstep(0., .12, leaves);
    float3 seen = studio(thin, through > 0. ? refract(d, n, eta) : reflect(d, n));
    if (through > 0. && through < 1.) seen = mix(studio(thin, reflect(d, n)), seen, through);
    return seen;
}
static float wave(float2 p, WaterU u) {
    float amp = .017 + u.energy * .035;
    float h = u.level;
    h += sin(p.x * 4.1 + p.y * 2.0 - u.phase * 2.) * amp * RIPPLE;
    h += sin(p.x * 8.0 - p.y * 3.8 + u.phase * 3.) * .007 * RIPPLE;
    float r = length(p - u.ripple.xy);
    h += sin(r * 15. - u.ripple.z * 8.) * exp(-r * 2.2 - u.ripple.z * 1.65) * u.ripple.w * .055;
    return h;
}
static float3 waterNormal(float2 p, WaterU u) {
    float e = .006;
    return normalize(float3(wave(p - float2(e, 0.), u) - wave(p + float2(e, 0.), u), 2. * e,
                            wave(p - float2(0., e), u) - wave(p + float2(0., e), u)));
}
/// Height of a point above the water surface, measured against gravity.
static float above(float3 p, WaterU u) { return dot(p, u.up) - wave(float2(dot(p, u.across), dot(p, u.depth)), u); }
static float3 surfaceNormal(float3 p, WaterU u) {
    float3 n = waterNormal(float2(dot(p, u.across), dot(p, u.depth)), u);
    return u.across * n.x + u.up * n.y + u.depth * n.z;
}
/// The lowest the water can sit along `up`: the belly's underside, or the tip once the vessel is over.
static float dropFloor(WaterU u) {
    // The belly is close to a ball of radius .98 centred at -.56.
    return min(-.56 * u.up.y - .98, INNER.y * u.up.y);
}
static float schlick(float cosine, float iorA, float iorB) {
    float f = (iorA - iorB) / (iorA + iorB); f *= f;
    return f + (1. - f) * pow(1. - clamp(cosine, 0., 1.), 5.);
}
static float3 waterVolume(float3 behind, float dist, float3 p, WaterU u) {
    float3 transmission = exp(-float3(2.5, .83, .17) * dist);
    float3 scattered = float3(.0004, .006, .064) * (1. - exp(-dist * 1.7));
    float bowl = 1. - smoothstep(-1.58, -1.12, p.y);
    float focus = pow(max(0., -normalAt(p, INNER).y), 5.);
    float ripple = .65 + .35 * sin(p.x * 7. + u.phase * 2. + sin(p.z * 5. - u.phase));
    float3 caustic = float3(.001, .070, .30) * bowl * (.2 + focus * .8) * ripple;
    return behind * transmission + scattered + caustic;
}
static float3 backWall(float thin, float3 p, float3 dir, float medium, float3x3 toWorld) {
    float3 n = normalAt(p, INNER);
    float3 dg = refract(dir, -n, medium / IOR);
    if (dot(dg, dg) < .001) return studio(thin, toWorld * reflect(dir, -n)) * .8;
    float3 start = p + dg * .001;
    float3 outP = start + dg * max(0., vessel(start, dg, OUTER, 1.));
    float3 outN = normalAt(outP, OUTER);
    float3 col = spectral(thin, toWorld * dg, toWorld * (-outN), IOR);
    float f = schlick(abs(dot(dg, outN)), IOR, 1.);
    float3 bounce = reflect(dg, -outN);
    col = mix(col, studio(thin, toWorld * bounce) * .78, f * .68);
    col += studio(thin, toWorld * reflect(dir, -n)) * schlick(abs(dot(dir, n)), medium, IOR) * .55;
    return col * float3(.96, .985, 1.);
}
static float3 bubbles(float3 origin, float3 direction, float lengthToWall, WaterU u) {
    float3 col = float3(0.);
    for (int i = 0; i < 4; i++) {
        float fi = float(i), t = fract(u.phase / 6.2831853 + fi * .247);
        float x = sin(fi * 11.3 + 2.) * .52 + sin(u.phase + fi * 2.) * .025;
        float3 rise = u.up * mix(dropFloor(u) + .3, u.level - .04, t);
        float narrow = min(1., dropRadius(rise.y));
        float3 center = rise + (u.across * x + u.depth * (.22 + sin(fi * 3.7) * .25)) * narrow;
        float r = .010 + fract(fi * .382) * .006;
        float3 v = center - origin; float along = dot(v, direction);
        float dist = length(v - direction * along);
        float ring = exp(-pow((dist - r) / .003, 2.));
        float fade = smoothstep(0., .12, t) * (1. - smoothstep(.80, 1., t));
        float wet = 1. - smoothstep(-.02, .01, above(center, u));
        float visible = step(0., along) * step(along, lengthToWall);
        col += float3(.035, .12, .24) * ring * fade * wet * visible;
    }
    return col;
}

[[ stitchable ]] half4 waterGlass(float2 position, half4 color, float2 size,
                                  float3 up, float2 pose, float4 ripple, float phase, float energy, float level) {
    float3 across = normalize(cross(up, float3(0., 0., 1.)));
    WaterU u = { up, across, cross(across, up), pose, ripple, phase, energy, level };
    float2 frag = float2(position.x, size.y - position.y);
    float2 uv = (frag / size * 2. - 1.) * float2(size.x / size.y, 1.) * 1.74;
    float3x3 toLocal = rz(pose.x) * rx(pose.y);
    float3x3 toWorld = rx(-pose.y) * rz(-pose.x);
    float3 baseDir = normalize(float3(0., -.105, -1.));
    float3 screenUp = normalize(float3(0., 1., -.105));
    float3 ro = toLocal * (float3(0., .525, 5.) + float3(uv.x, 0., 0.) + screenUp * uv.y);
    float3 rd = toLocal * baseDir;
    float outer = vessel(ro, rd, OUTER, 0.);
    if (outer > 100.) return half4(0);
    float3 p = ro + rd * outer, n = normalAt(p, OUTER);
    float nv = max(0., dot(n, -rd));
    // Toward the tip the wall turns so fast that hairline lights and edge glints fall under a pixel.
    float thin = p.y < 0. ? 1. : smoothstep(.15, .6, sqrt(max(0., wallSq(OUTER, p.y))));
    float fresnel = schlick(nv, 1., IOR);
    float3 reflected = studio(thin, toWorld * reflect(rd, n));
    float3 dg = refract(rd, n, 1. / IOR);
    float3 glassStart = p + dg * .0006;
    float inner = vessel(glassStart, dg, INNER, 0.);
    float3 through = float3(.006, .012, .024);
    float frontDist = 10., backDist = 10., wet = 0.;
    float3 liquidGlint = float3(0.);
    if (inner > 0. && inner < 100.) {
        float3 start = glassStart + dg * inner;
        float3 ni = normalAt(start, INNER);
        frontDist = above(start, u);
        wet = 1. - smoothstep(-.004, .004, frontDist);
        float medium = mix(1., WATER, wet);
        float3 d = refract(dg, ni, IOR / medium);
        if (dot(d, d) > .01) {
            start += d * .001;
            float dist = max(0., vessel(start, d, INNER, 1.));
            float3 end = start + d * dist;
            backDist = above(end, u);
            float crossed = step(0., -frontDist * backDist);
            float waterDistance = dist * wet;
            float3 initialDir = d;
            float initialLength = dist;
            if (crossed > .5) {
                float lo = 0., hi = dist;
                // Halving alone leaves steps, which the surface's reflections show as jagged lines:
                // the last tries aim straight at the crossing.
                float atLo = frontDist, atHi = backDist;
                for (int j = 0; j < 6; j++) {
                    float mid = j < 3 ? (lo + hi) * .5 : lo + (hi - lo) * clamp(atLo / (atLo - atHi), .02, .98);
                    float at = above(start + d * mid, u);
                    if (at * frontDist > 0.) { lo = mid; atLo = at; } else { hi = mid; atHi = at; }
                }
                float surfaceT = lo + (hi - lo) * clamp(atLo / (atLo - atHi), 0., 1.);
                // Seen through the rippled surface, the hairline lights would break into dots.
                float fine = 0.;
                float3 s = start + d * surfaceT;
                float3 wn = surfaceNormal(s, u) * (wet > .5 ? -1. : 1.);
                float sf = schlick(max(0., dot(-d, wn)), medium, wet > .5 ? 1. : WATER);
                float3 reflectedWater = toWorld * reflect(d, wn);
                float3 sr = studio(fine, reflectedWater) * .12 + float3(.12, .285, .46) * (.75 + .25 * sin(s.x * 2.3 + phase));
                float3 next = refract(d, wn, wet > .5 ? WATER : 1. / WATER);
                if (dot(next, next) < .001) { next = reflect(d, wn); sf = .95; }
                float nextMedium = wet > .5 ? 1. : WATER;
                float3 nextStart = s + next * .001;
                float nextLen = max(0., vessel(nextStart, next, INNER, 1.));
                end = nextStart + next * nextLen;
                waterDistance = wet > .5 ? surfaceT : nextLen;
                float3 waterPoint = wet > .5 ? s : end;
                through = backWall(fine, end, next, nextMedium, toWorld);
                through = waterVolume(through, waterDistance, waterPoint, u);
                if (wet < .5) {
                    through = mix(through, sr, sf);
                    through += float3(.018, .042, .075) * (1. - sf);
                } else through = mix(through, sr, sf * .5);
            } else {
                through = backWall(thin, end, d, medium, toWorld);
                if (wet > .01) through = waterVolume(through, waterDistance, end, u);
            }
            through += bubbles(start, initialDir, initialLength, u);
            float frontLine = exp(-abs(frontDist) * 130.);
            float backLine = exp(-abs(backDist) * 125.);
            liquidGlint = float3(.34, .66, 1.05) * frontLine * .9 + float3(.10, .24, .45) * backLine * .48;
            liquidGlint += float3(.004, .025, .07) * exp(-abs(frontDist) * 29.);
            float fi = schlick(abs(dot(dg, ni)), IOR, medium);
            through = mix(through, studio(thin, toWorld * reflect(dg, ni)), fi * .65);
        } else through = studio(thin, toWorld * reflect(dg, ni));
    } else {
        float3 back = glassStart + dg * max(0., vessel(glassStart, dg, OUTER, 1.));
        through = spectral(thin, toWorld * dg, toWorld * (-normalAt(back, OUTER)), IOR);
    }
    float3 col = through * (1. - fresnel) + reflected * fresnel + liquidGlint * (1. - fresnel);
    float rim = pow(1. - nv, 5.);
    float edge = exp(-pow((nv - .145) / .064, 2.));
    float innerEdge = exp(-pow((nv - .29) / .043, 2.));
    col += float3(.030, .055, .11) * rim;
    col += float3(.32, .46, .68) * edge * (.6 + .4 * abs(n.x)) * (.35 + .65 * thin);
    col += float3(.15, .055, .20) * thin * edge * smoothstep(.1, 1.2, p.y) * (1. - smoothstep(-.8, .1, p.x));
    col += float3(.024, .045, .080) * innerEdge;
    float sideSoft = pow(abs(n.x), 7.) * (1. - smoothstep(.8, 1.5, p.y));
    float leftStrip = exp(-pow((n.x + .845) / .024, 2.));
    float rightStrip = exp(-pow((n.x - .935) / .015, 2.));
    col += float3(.020, .06, .14) * sideSoft;
    col += float3(.12, .22, .40) * leftStrip * (1. - smoothstep(.65, 1.3, p.y));
    col += float3(.22, .39, .60) * rightStrip;
    float bottom = pow(max(0., -n.y), 5.);
    float edgeBand = exp(-pow((nv - .31) / .050, 2.));
    float focusBand = exp(-pow((nv - .49 - .018 * sin(p.x * 4. + phase * 2.)) / .042, 2.));
    // The light pooled in the belly belongs to water resting there: it fades as the vessel turns over.
    float settled = smoothstep(0., .6, up.y);
    col += float3(.10, .60, 1.55) * bottom * (.14 + edgeBand * .8 + focusBand * .9) * settled;
    col += float3(.08, .22, .42) * pow(max(0., -n.y), 12.) * (.5 + .5 * cos(p.x * 4.)) * settled;
    // The bands of light on the floor bend with the belly: level ones end in corners against its curve.
    float focalY = p.y + .72 - .42 * p.x * p.x;
    float causticA = exp(-pow((focalY + .72 + .024 * cos(p.x * 5. + phase * 2.)) / .06, 2.));
    float causticB = exp(-pow((focalY + .84 + .013 * sin(p.x * 7. - phase * 3.)) / .023, 2.));
    col += float3(.13, .50, 1.10) * (causticA + causticB * .85) * (1. - smoothstep(.15, .95, abs(p.x))) * settled;
    col += float3(.0002, .005, .033) * wet * pow(clamp(-above(p, u) / (level - dropFloor(u) + .03), 0., 1.), 2.);
    col += float3(.055, .025, .10) * thin * rim * smoothstep(.4, 1.5, p.y);
    col = 1. - exp(-max(col, float3(0.)) * 1.18);
    col = pow(col, float3(1. / 2.2));
    float alpha = smoothstep(.0, .075, nv);
    return outColor(col, alpha);
}

// ---------------------------------------------------------------- moon

static float crater(float3 p, float3 c, float r) {
    float d = length(p - c) / r;
    return smoothstep(1., .75, d) * (-.6) + smoothstep(1.25, 1., d) * smoothstep(.8, 1., d) * .9;
}
static float moonHeight(float3 p) {
    float h = fbm(p * 2.4) * .9 + fbm(p * 9., 3) * .18;   // finer grain than this is under a pixel
    h += crater(p, normalize(float3(.35, .45, .82)), .16) * .22 + crater(p, normalize(float3(-.5, -.2, .84)), .11) * .2 + crater(p, normalize(float3(.1, -.62, .78)), .2) * .18;
    h += crater(p, normalize(float3(-.25, .6, .75)), .08) * .2 + crater(p, normalize(float3(.62, -.15, .77)), .07) * .2 + crater(p, normalize(float3(-.05, .05, 1.)), .06) * .16;
    return h;
}
static float3 tilted(float3 q, float2 tilt) {
    q.xz = rot(tilt.x * .22) * q.xz; q.yz = rot(-tilt.y * .22) * q.yz; return q;
}

[[ stitchable ]] half4 moon(float2 position, half4 color, float2 size, float time, float phase, float2 tilt) {
    float2 frag = float2(position.x, size.y - position.y);
    float2 uv = (frag / size * 2. - 1.) * float2(size.x / size.y, 1.);
    float R = .7, r = length(uv);
    float pa = acos(clamp(2. * phase - 1., -1., 1.));
    float3 L = float3(sin(pa), 0., cos(pa)); L.xy = rot(.42) * L.xy;
    float halo = exp(-max(r - R, 0.) * 5.5) * .34 * phase + exp(-max(r - R, 0.) * 22.) * .3 * phase;
    float3 col = float3(.62, .58, 1.);
    float alpha = halo * smoothstep(R - .01, R + .01, r) * smoothstep(1., .78, r);
    // The disc covers the stars behind it.
    if (r > R - .01) for (int i = 0; i < 9; i++) {
        float2 sp = float2(hash3(float3(float(i), 1., 7.)), hash3(float3(float(i), 5., 3.))) * 2. - 1.;
        sp *= float2(size.x / size.y, 1.) * .98; sp -= tilt * .03;
        float tw = .55 + .45 * sin(time * (.7 + hash3(float3(float(i))) * 1.6) + float(i) * 2.1);
        float s = exp(-dot(uv - sp, uv - sp) * (2600. + 1800. * hash3(float3(float(i), 2., 2.)))) * tw * step(R + .08, length(sp));
        col = mix(col, float3(.92, .9, 1.), s / (alpha + s + .0001)); alpha = max(alpha, s);
    }
    if (r < R + .01) {
        float3 n = float3(uv / R, sqrt(max(0., 1. - r * r / (R * R))));
        float3 q = tilted(n, tilt);
        float e = .012, h0 = moonHeight(q);
        float3 tx = normalize(cross(float3(0., 1., 0.), n) + float3(.0001)), ty = cross(n, tx);
        float3 qx = tilted(n + tx * e, tilt), qy = tilted(n + ty * e, tilt);
        float3 bn = normalize(n - (tx * (moonHeight(qx) - h0) + ty * (moonHeight(qy) - h0)) / e * .05);
        float maria = smoothstep(.38, .62, fbm(q * 1.7 + 3.));
        float alb = mix(.5, 1., maria) * (.88 + .24 * fbm(q * 6.));
        float nl = dot(bn, L), term = smoothstep(-.04, .16, dot(n, L));
        float3 lit = float3(.96, .94, 1.) * alb * term * (.55 + .6 * max(nl, 0.)) * 1.35;
        float3 night = float3(.05, .05, .12) * alb + float3(.07, .06, .16) * pow(1. - n.z, 2.);
        float3 c = tone(lit + night);
        float edge = smoothstep(R + .006, R - .006, r);
        col = mix(col, c, edge); alpha = mix(alpha, 1., edge);
    }
    return outColor(col, alpha);
}

// ---------------------------------------------------------------- heart

// Soft enough that no reflection ends on the crease and the liquid fills the tip without a speck.
constant float4 HEART = float4(.0065, .055, .075, .285);   // crease, tip, swell of the sides, lobes apart
constant float SKIN = .012;          // glass between the heart's outside and what fills it

struct HeartU { float time; float fill; float beat; float wave; };

static float sdRC(float3 p, float3 a, float3 b, float r1, float r2) {
    float3 ba = b - a; float l2 = dot(ba, ba), rr = r1 - r2, a2 = l2 - rr * rr, il2 = 1. / l2;
    float3 pa = p - a; float y = dot(pa, ba), z = y - l2; float3 xx = pa * l2 - ba * y; float x2 = dot(xx, xx), y2 = y * y * l2, z2 = z * z * l2;
    float k = sign(rr) * rr * rr * x2;
    if (sign(z) * a2 * z2 > k) return sqrt(x2 + z2) * il2 - r2;
    if (sign(y) * a2 * y2 < k) return sqrt(x2 + y2) * il2 - r1;
    return (sqrt(x2 * a2 * il2) + y * rr) * il2 - r1;
}
static float heartBody(float3 p, float R) {
    float swell = (p.y + .2) / .34;
    p.x /= 1. + HEART.z * exp(-swell * swell);
    p.x = sqrt(p.x * p.x + HEART.x); p.z *= 1.22;
    return sdRC(p, float3(HEART.w, .24, 0.), float3(0., -.62, 0.), .33, HEART.y) * .78 - (R - .27);
}
static float3 xf(float3 p, HeartU u) {
    float sc = 1. + u.beat * .02; p /= sc;
    p.xz = rot(sin(u.time * .55) * .16) * p.xz; p.yz = rot(.1) * p.yz; return p;
}
static float hOuter(float3 p, HeartU u) { return heartBody(xf(p, u), .27); }
static float hLiq(float3 p, HeartU u) {
    float3 q = xf(p, u);
    float lvl = mix(-.62, .58, u.fill) + sin(q.x * 7. + u.time * 1.7) * .012 * RIPPLE * (1. + u.beat) + sin(q.z * 9. - u.time * 1.3) * .008 + sin(q.x * 15. - u.time * 2.6) * .004;
    return max(heartBody(q, .27) + SKIN, p.y - lvl);
}
static float3 nO(float3 p, HeartU u) {
    float2 e = float2(.002, 0.);
    return normalize(float3(hOuter(p + e.xyy, u) - hOuter(p - e.xyy, u), hOuter(p + e.yxy, u) - hOuter(p - e.yxy, u), hOuter(p + e.yyx, u) - hOuter(p - e.yyx, u)));
}
static float3 nL(float3 p, HeartU u) {
    float2 e = float2(.003, 0.);
    return normalize(float3(hLiq(p + e.xyy, u) - hLiq(p - e.xyy, u), hLiq(p + e.yxy, u) - hLiq(p - e.yxy, u), hLiq(p + e.yyx, u) - hLiq(p - e.yyx, u)));
}
static float3 env(float3 d) {
    float3 c = float3(.02, .025, .045) * (.6 + .4 * d.y);
    c += float3(11., 11., 12.) * smoothstep(.9, .975, dot(d, normalize(float3(-.55, .7, .45))));
    c += float3(3., 2.6, 2.8) * smoothstep(.95, .992, dot(d, normalize(float3(.8, .25, .5))));
    c += float3(1.2, .5, .5) * smoothstep(.2, 1., -d.y) * .25;
    c += float3(.5, .55, .8) * pow(max(0., dot(d, normalize(float3(.1, .9, .3)))), 4.) * .6;
    return c;
}

[[ stitchable ]] half4 glassHeart(float2 position, half4 color, float2 size, float time, float fill, float beat, float wavePhase) {
    HeartU u = { time, fill, beat, wavePhase };
    float2 frag = float2(position.x, size.y - position.y);
    float2 uv = (frag / size * 2. - 1.) * float2(size.x / size.y, 1.);
    if (dot(uv, uv) >= 1.) return half4(0);   // past the glow
    float3 ro = float3(0., 0., 3.4), rd = normalize(float3(uv, -3.4));
    float3 L = normalize(float3(-.55, .7, .45));
    float fade = smoothstep(1., .78, length(uv));
    float3 red = float3(1., .16, .22);
    float t = 2.4, o = 9.; bool hit = false;
    for (int i = 0; i < 64; i++) {
        float d = hOuter(ro + rd * t, u); o = min(o, d);
        if (d < .0015) { hit = true; break; }
        if (t > 4.6) break;
        t += d * .9;
    }
    o = max(o, 0.);
    float glow = (exp(-o * (9. - beat * 2.)) * (.14 + beat * .12) * (.3 + .7 * fill) + exp(-o * 40.) * .16) * fade;
    float wv = exp(-pow((o - wavePhase * .3) / .007, 2.)) * (1. - wavePhase) * .12 * fade * step(.001, o);
    float3 col = red; float alpha = max(glow, wv);
    if (hit) {
        float3 p = ro + rd * t, n = nO(p, u);
        float nv = max(dot(n, -rd), 0.);
        float F = .04 + .96 * pow(1. - nv, 5.);
        float lit = smoothstep(0., .15, abs(xf(p, u).x));   // no light on the crease itself
        float3 refl = env(reflect(rd, n)) * lit;
        float3 rr = refract(rd, n, 1. / 1.33);
        float thick = 0.; bool lh = false; float3 lp = p;
        for (int i = 0; i < 30; i++) {
            float3 q = p + rr * (.03 + float(i) * .04);
            if (hOuter(q, u) > 0.) break;
            float ld_ = hLiq(q, u);
            if (ld_ < .02) {
                if (!lh && ld_ < 0.) { lh = true; lp = q; }
                thick += .04 * smoothstep(.02, -.02, ld_);
            }
        }
        float3 inner = float3(.5, .01, .02) * .1 * pow(1. - nv, 2.); float aIn = .06;
        if (lh) {
            float3 ln = nL(lp, u);
            float scat = 1. - exp(-thick * 2.4);
            float ld = .3 + .7 * max(dot(ln, L), 0.);
            float3 deep = float3(.4, .0, .008), bright = float3(1., .02, .04);
            float3 body_ = mix(bright, deep, smoothstep(.15, 1.1, thick));
            float w = fbm(float3(lp.xy * 3., time * .25) + fbm(float3(lp.xy * 4., -time * .18)));
            inner = body_ * scat * ld * (1.45 + beat * .3);
            inner += float3(1., .08, .06) * pow(smoothstep(.45, .8, w), 2.) * (.14 + beat * .12) * scat;
            inner += float3(1., .06, .05) * exp(-thick * 5.) * .3;
            float lf = .02 + .98 * pow(1. - max(dot(-rr, ln), 0.), 5.);
            inner += env(reflect(rr, ln)) * lf * .45;
            inner += float3(1., .12, .1) * smoothstep(.75, .98, ln.y) * .3;
            aIn = clamp(scat * 1.5 + .3, 0., 1.);
        }
        float3 c = inner * (1. - F) + refl * F;
        float sp = pow(max(dot(reflect(rd, n), L), 0.), 70.) * lit; c += float3(1., .96, .95) * sp * 1.4;
        c += float3(1., .03, .05) * pow(1. - nv, 3.) * .25;
        float a = clamp(aIn + F * 1.4 + dot(refl * F, float3(.3)) + sp, 0., 1.);
        c = tone(c * 1.1);
        float edge = smoothstep(0., .25, nv);
        col = mix(col, c, a); alpha = max(alpha, a * mix(.6, 1., edge));
    }
    return outColor(col, alpha);
}
