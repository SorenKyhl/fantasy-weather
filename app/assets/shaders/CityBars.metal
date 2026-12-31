// Appended to Earth.metal when the scene library is compiled. One array
// element per visible city. Dimensions are in the same world as the clouds.
struct Tower {
    float4 axisHeight;
    float4 eastWidth;
    float4 pigmentGlow;
    float4 reference; // normal tick, selection + ring fade, visibility, opponent
};

// One fixed-size record per visible tower. The app sends these together
// with the tower array. Only position, weather and animation controls cross
// the boundary. All local geometry is generated inside Metal.
struct LocalAir {
    float4 levels;  // rain, snow, storm, selection envelope
    float4 flow;    // east/north drift, accumulation, seed
    float4 clock;   // time, flash, strike number, moving particle weight
    float4 style;   // unit, variant, near blend, budget
};

struct BarVertex {
    float4 pos [[position]];
    float3 world;
    float3 normal [[flat]];
    float3 local;
    uint id [[flat]];
    uint part [[flat]];
};

// Counterclockwise chamfered square. The wide and narrow faces have
// different normals, so rotating the globe moves a highlight around each cap.
constant float2 outline[8] = {
    float2(1,-0.78f),float2(1,0.78f),float2(0.78f,1),float2(-0.78f,1),
    float2(-1,0.78f),float2(-1,-0.78f),float2(-0.78f,-1),float2(0.78f,-1)
};
constant uint corners[6] = {0,1,2,2,1,3};
constant uint wall = 0, roof = 1, cage = 2, tick = 3, groundRing = 4;

float2 rotatePlan(float2 p) {
    return float2(0.9063078f*p.x-0.4226183f*p.y,0.4226183f*p.x+0.9063078f*p.y);
}

vertex BarVertex barVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                           constant Frame &f [[buffer(0)]], constant Tower *cities [[buffer(1)]]) {
    Tower bar = cities[iid];
    float3 axis = bar.axisHeight.xyz;
    float3 east = bar.eastWidth.xyz;
    float3 north = cross(axis,east);
    float r = bar.eastWidth.w;
    float3 normal = axis;
    float height = bar.axisHeight.w;
    uint part;
    float2 p;
    if (vid < 48) {
        uint side = vid/6, index = corners[vid%6];
        float2 a = outline[side], b = outline[(side+1)&7];
        float2 dir = rotatePlan(normalize(float2(b.y-a.y,a.x-b.x)));
        normal = east*dir.x+north*dir.y;
        p = (index&1) ? b : a;
        height *= float(index>>1);
        part = wall;
    } else if (vid < 72) {
        uint tri = (vid-48)/3;
        p = (vid%3 == 0) ? float2(0) : outline[(tri+vid%3-1)&7];
        part = roof;
    } else if (vid < 96) {
        uint side = (vid-72)/6, index = corners[vid%6];
        float2 a = sign(outline[side*2]), b = sign(outline[side*2+1]);
        p = (index&1) ? b : a;
        height = bar.reference.x*float(index>>1);
        r *= 1.09f;
        part = cage;
    } else {
        uint index = corners[vid%6];
        p = float2(index&1,index>>1)*2.f-1.f;
        part = vid < 102 ? tick : groundRing;
        height = part == tick ? bar.reference.x : min(0.0027f,mix(0.24f,0.04f,f.comparison.x)*r);
        r *= part == tick ? 1.39f : 2.55f;
    }
    float2 xy = rotatePlan(p)*r;
    float3 world = axis*(1.f+height) + east*xy.x + north*xy.y;
    float3 ray = world - f.eye.xyz;
    float z = dot(ray,f.forward.xyz);
    float2 clip = float2(dot(ray,f.right.xyz),dot(ray,f.up.xyz))*2.f*f.screen.z/f.screen.xy;
    clip += (f.geometry.xy/f.screen.xy-0.5f)*float2(2,-2)*z;

    BarVertex v;
    v.pos = float4(clip,z-clipNear,z);
    if ((part == tick || part == cage) && bar.reference.x <= 0.f) {
        v.pos = float4(2,2,0,1);
    }
    v.world = world;
    v.normal = normal;
    v.local = float3(p,height);
    v.id = iid;
    v.part = part;
    return v;
}

// HDR target alpha is the emission mask read by extractBloom.
fragment half4 barSolid(BarVertex v [[stage_in]], constant Frame &f [[buffer(0)]],
                        constant Tower *cities [[buffer(2)]],
                        constant LocalAir *air [[buffer(3)]],
                        constant float4 &segment [[buffer(4)]]) {
    Tower b = cities[v.id];
    // Preserve the separation of the blue and cyan pigments in the
    // shoulder of the filmic response. Leave the brightest channel alone.
    float3 pigment = b.pigmentGlow.xyz;
    float3 tint = pigment * mix(0.66f,1.0f,smoothstep(0.33f,0.94f,pigment));
    float glow = b.pigmentGlow.w;
    float3 axis = b.axisHeight.xyz;
    float3 view = normalize(f.eye.xyz-v.world);
    float3 sun = f.sun.xyz;
    float day = smoothstep(-0.12f,0.11f,dot(sun,axis));
    float sunlit = saturate(dot(v.normal,sun))*day;
    float gloss = pow(saturate(dot(v.normal,normalize(sun+view))),44.f)*day;
    float rim = pow(1.f-saturate(dot(view,v.normal)),3.f);
    float t = saturate(v.local.z/b.axisHeight.w);
    float x = min(abs(v.local.x),abs(v.local.y));
    float facet = smoothstep(0.776f,0.780f,x);
    float lid = v.part == roof ? 1.f : 0.f;
    float band = (1.f-lid)*(1.f-smoothstep(0.085f,0.24f,
        (b.axisHeight.w-v.local.z)/b.eastWidth.w));
    // Keep the night face saturated. Grazing sunlight picks out the bevel,
    // with a brighter inlaid band just below the glass cap.
    float light = (0.15f+0.22f*day+0.61f*sunlit+0.13f*rim)*(0.45f+0.65f*t);
    float3 body = tint*light + float3(0.004f,0.009f,0.018f)*(1.f-t);
    body += tint*(0.18f*facet+0.17f*t*t) + 0.33f*gloss;
    // Closely spaced reveals on the facade are visible at the horizon.
    // Attenuate both with projected footprint before they can shimmer.
    float panel = v.local.z/(0.55f*b.eastWidth.w);
    float aa = max(0.01f,0.58f*fwidth(panel));
    float reveal = 1.f-smoothstep(0.075f-aa,0.075f+aa,abs(fract(panel)-0.5f));
    float grooves = smoothstep(2.6f,4.4f,f.clouds.w)*(1.f-smoothstep(0.09f,0.38f,aa));
    body *= 1.f-(1.f-facet)*grooves*reveal*0.24f;
    body += (1.f-facet)*tint*0.095f*smoothstep(0.61f,0.77f,x);
    float3 capColor = mix(tint,float3(1.f),0.12f+0.08f*sunlit);
    capColor *= 0.64f+0.32f*sunlit+glow*2.65f;
    float cap = max(lid,band);
    float3 color = mix(body,capColor,cap);
    float under = (1.f-lid)*(1.f-smoothstep(0.10f,0.32f,
        abs((b.axisHeight.w-v.local.z)/b.eastWidth.w-0.29f)));
    color *= 1.f-0.37f*under;
    color += glow*tint*(0.34f*pow(t,8.f));
    LocalAir w = air[v.id];
    float flash = 0.f;
    if (w.style.y == 1.f && w.levels.w > 0.f) {
        // A film of water reflects a narrow strip of sky and darkens the
        // glass below it. Keep the scoring color and normal tick legible.
        float wet = w.levels.x*w.levels.w;
        glow *= 1.f-0.92f*w.levels.y*w.flow.z;
        float waterline = dot(v.normal,view);
        float streak = sin((v.local.x+v.local.y)*13.f+0.24f*sin(t*7.f-w.clock.x*1.7f));
        float reflection = pow(saturate(1.f-abs(waterline-0.42f)*2.3f),3.f);
        float sheen = wet*(0.27f*reflection + 0.13f*rim + 0.65f*gloss + 0.10f*lid)*
                      (0.66f+0.15f*streak+0.19f*t);
        color = color*(1.f-0.13f*wet) + float3(0.55f,0.79f,1.f)*sheen;
        float3 impact = normalize(b.eastWidth.xyz + 0.06f*axis);
        flash = w.clock.y*(0.030f+0.94f*saturate(dot(v.normal,impact))+0.16f*lid);
        color += flash*float3(0.76f,0.82f,1.38f);
    }
    float emission = glow*(cap+0.24f*pow(t,12.f))+0.35f*flash;
    // The cut lives in radial coordinates on all eight faces. It shares
    // the cap, the planet's lighting, the depth buffer and the bloom pass.
    if (segment.z > 0.f && v.id < 2u) {
        float start = v.id == 0u ? segment.x : segment.y;
        if (start >= 0.f) {
            float cycle = segment.w;
            float feather = max(.00001f,.68f*fwidth(t));
            float height = max(.00001f,1.f-start);
            float progress = saturate((t-start)/height);
            float portion = max(lid,smoothstep(-feather,feather,t-start));
            float width = max(feather,b.eastWidth.w/b.axisHeight.w);
            float dist = (t-start)/width;
            float seamAA = max(.01f,feather/width);
            float stroke = (1.f-lid)*smoothstep(.0f,.013f,start);
            stroke *= smoothstep(.014f,.21f,height*b.axisHeight.w/b.eastWidth.w);
            float bead = stroke*(1.f-smoothstep(.01f,.052f+seamAA,abs(dist-.045f)));
            float inset = stroke*(1.f-smoothstep(.03f,.135f+seamAA,abs(dist+.035f)));
            // A submerged copy of the grooves, two narrow reflections
            // and a bright cut edge give the insert depth as it turns.
            float u = abs(v.local.x) > abs(v.local.y)
                ? v.local.y*sign(v.local.x) : -v.local.x*sign(v.local.y);
            float sparkle = max(.035f,.67f*fwidth(u));
            float streak = 1.f-smoothstep(.005f,.093f+sparkle,abs(u-.51f+.061f*cycle));
            float shoulder = 1.f-smoothstep(.06f,.29f+sparkle,abs(u+.62f));
            float transmission = .28f+.085f*day+.13f*sunlit+.21f*facet+.1f*progress;
            float3 skin = mix(tint,float3(1.f),.018f+.052f*progress);
            float3 glass = .44f*body+skin*transmission*(1.f+.16f*cycle);
            float reflection = .29f*streak+.11f*shoulder+.12f*rim+.24f*gloss+.038f*facet;
            glass += reflection*(.88f+.12f*cycle)*mix(tint,float3(1.f),.62f);
            glass = mix(glass,capColor*(.96f+.121f*cycle),max(lid,band*.59f));
            float3 shaded = mix(.76f*body,glass,portion);
            shaded = shaded*(1.f-.44f*inset) + bead*(.82f+.15f*cycle)*mix(tint,float3(1.f),.43f);
            color = mix(color,shaded,segment.z);
            float gleam = portion*(.16f+.087f*cycle+.25f*cap+.043f*progress);
            emission = mix(emission,gleam+.18f*bead,segment.z);
        }
    }
    return half4(half3(color),half(emission));
}

float contour(float distance, float halfWidth, float aa) {
    return 1.f-smoothstep(halfWidth-aa,halfWidth+aa,abs(distance));
}

// Premultiplied, depth-tested reference cage and soft contact. Only RGB
// is blended. The post pass still sees the solid caps' original emission.
fragment half4 barReference(BarVertex v [[stage_in]], constant Tower *cities [[buffer(2)]]) {
    Tower b = cities[v.id];
    float3 tint = b.pigmentGlow.xyz;
    float selected = step(0.5f,b.reference.y);
    float2 xy = abs(v.local.xy);
    float alpha;
    float3 color;
    if (v.part == groundRing) {
        float r = length(xy);
        float aa = max(0.006f,0.6f*fwidth(r));
        // Teal #00CEB8 and neutral white, compensated for ACES exposure.
        // A dark underlay separates the team color from day clouds.
        float3 team = mix(float3(0.f,0.3714f,0.2491f),float3(1.65f),b.reference.w);
        float edge = contour(r-0.695f,0.071f+0.02f*selected,aa);
        float outer = selected*contour(r-0.90f,0.032f,aa);
        float rim = contour(r-0.695f,0.134f+0.11f*selected,aa);
        float line = max(edge,outer);
        alpha = max(0.60f*(1.f-smoothstep(0.43f,0.85f,r)),max(0.82f*rim,line));
        color = mix(float3(0.001f,0.003f,0.008f),team,line);
        alpha *= saturate(1.f-abs(b.reference.y-selected));
    } else {
        float top = b.reference.x;
        float z = (top-v.local.z)/b.eastWidth.w;
        float zAA = max(0.006f,0.7f*fwidth(z));
        float border;
        if (v.part == tick) {
            // Floating inset ring, readable even directly over the station.
            float r = max(xy.x,xy.y);
            border = contour(r-0.80f,0.067f,max(0.008f,fwidth(r)*0.64f));
            alpha = border*0.96f;
        } else {
            float dist = 1.f-min(xy.x,xy.y);
            float rail = contour(dist,0.104f,max(0.008f,fwidth(dist)*0.58f));
            border = contour(z,0.21f,zAA);
            float empty = smoothstep(0.f,0.065f,(v.local.z-b.axisHeight.w)/b.eastWidth.w);
            alpha = max(0.89f*border,empty*(0.040f+0.32f*rail));
            float shade = contour(z-0.26f,0.19f,zAA);
            alpha = max(alpha,shade*0.54f);
            border *= 1.f-0.18f*shade;
        }
        float3 line = float3(0.96f,1.10f,1.30f)*(1.f+0.25f*selected);
        color = mix(v.part == cage && z < 0.51f ? float3(0.002f,0.008f,0.027f)
                                                : mix(tint,line,0.38f),line,border);
    }
    alpha *= b.reference.z;
    return half4(half3(color*alpha),half(alpha));
}

// A comparison level on a sphere follows the great circle, at the same
// radius at every sample. Stroke width lives in pixels, depth in world space.
struct DuelLine {
    float4 summit, tangent, extensionBase, style;
};

struct DuelVertex {
    float4 pos [[position]];
    float along;
    float side;
    float3 strength;
    uint ghost [[flat]];
};

vertex DuelVertex levelVertex(uint i [[vertex_id]], uint instance [[instance_id]],
                              constant Frame &f [[buffer(0)]], constant DuelLine &l [[buffer(4)]]) {
    float u = float(i/2u)/96.f;
    float sign = (i&1u) ? 1.f : -1.f;
    float progress = l.style.x;
    float angle = l.tangent.w*(2.f*u*progress-1.f);
    float3 n = cos(angle)*l.summit.xyz+sin(angle)*l.tangent.xyz;
    float3 tangent = cos(angle)*l.tangent.xyz-sin(angle)*l.summit.xyz;
    float3 world = n*(1.f+l.summit.w);
    if (instance == 1u) {
        tangent = l.extensionBase.xyz;
        world = tangent*(1.f+mix(l.extensionBase.w,l.summit.w,u));
    }
    float3 ray = world-f.eye.xyz;
    float z = dot(ray,f.forward.xyz);
    float2 p = float2(dot(ray,f.right.xyz),dot(ray,f.up.xyz));
    float2 d = float2(dot(tangent,f.right.xyz),dot(tangent,f.up.xyz))*z - p*dot(tangent,f.forward.xyz);
    float2 offset = float2(-d.y,d.x)*rsqrt(max(1.e-12f,dot(d,d)));
    float width = instance == 1u ? l.style.y*f.screen.z/z : (5.6f-0.7f*l.style.w)*f.forward.w;
    float2 clip = (p*f.screen.z + offset*sign*width*z)*2.f/f.screen.xy;
    clip += (f.geometry.xy/f.screen.xy-0.5f)*float2(2,-2)*z;
    return {float4(clip,z-clipNear,z),u,sign,l.style.xzw,instance};
}

fragment half4 levelFragment(DuelVertex v [[stage_in]]) {
    float r = abs(v.side);
    float end = smoothstep(0.f,0.035f,min(v.along,1.f-v.along));
    float progress = v.strength.x, wide = v.strength.z;
    float alpha;
    if (v.ghost == 1u) {
        float aa = max(0.001f,fwidth(v.side));
        float outline = smoothstep(1.f-3.7f*aa,1.f-aa,r)*(1.f-smoothstep(1.f-aa,1.f,r));
        // Let the extension lose its hard sides on longer spans. Preserve
        // the cap and the true intersection with the end of the guide.
        float wash = mix(0.014f,0.012f*(1.f-smoothstep(0.36f,1.f,r)),wide);
        alpha = (wash+mix(0.054f,0.008f,wide)*outline)*smoothstep(0.72f,1.f,progress);
    } else {
        float aa = 0.52f*fwidth(v.side);
        float core = 1.f-smoothstep(0.185f-aa,0.185f+aa,r);
        // The radius stays exact. On a long great circle, leave a trace
        // of light at the crown rather than closing a bright arch.
        float x = 2.f*v.along*progress-1.f;
        float shoulder = smoothstep(0.06f,0.94f,abs(x));
        float weight = mix(1.f,0.10f+0.76f*shoulder,wide);
        alpha = (0.49f*core+0.065f*exp(-5.f*r*r))*smoothstep(0.f,0.08f,progress)*weight;
    }
    alpha *= end*v.strength.y;
    return half4(half3(float3(0.74f,0.94f,1.14f)*alpha),half(alpha));
}


// Composited after tone mapping. Only the four tight rectangles are
// sampled. Their letterforms stay at display resolution during motion.
struct DuelQuad { float4 rect, uv; };
struct DuelText {
    float4 pos [[position]];
    float2 uv;
};

vertex DuelText duelTextVertex(uint vid [[vertex_id]], uint row [[instance_id]],
                                constant DuelQuad *quads [[buffer(1)]]) {
    DuelQuad q = quads[row];
    float2 st = float2(vid&1u,vid>>1);
    float2 p = q.rect.xy+st*q.rect.zw;
    return {float4((p-.5f)*float2(2,-2),0,1),q.uv.xy+st*q.uv.zw};
}

fragment half4 duelTextFragment(DuelText v [[stage_in]], texture2d<half> ink [[texture(0)]],
        constant Frame &f [[buffer(0)]],constant float &alpha [[buffer(1)]],
        depth2d<float, access::read> mask [[texture(2),function_constant(behindCast)]]) {
    if (behindCast && castCovers(v.pos.xy,f,mask)) discard_fragment();
    constexpr sampler linear(filter::linear,address::clamp_to_edge);
    return ink.sample(linear,v.uv)*half(alpha);
}
