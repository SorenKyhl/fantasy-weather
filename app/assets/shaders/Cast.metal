// Same projection, color space and clipping convention as PlanetOutput.
// glTF uses a right-handed frame with its front facing positive local Z.
struct CastVertex {
    packed_float3 position;
    packed_float3 normal;
    float2 uv;
    uchar4 joints, weights, color, surface;
};

struct CastFrame {
    float4x4 model;
    float4 expression;
    float4 mesh;             // vertex count, morph count, animation time, glimmer
    float4 bake;             // sample, next sample, interpolation, texture width
    float4 detail;           // fill, heat, snow, rain
    float4 accent;           // gaze x and y, score clock, reserved
};

struct ToyFragment {
    float4 clip [[position]];
    float3 normal, world, local;
    float2 uv;
    half4 color, surface;
};

constant bool bakedCast [[function_constant(8)]];

float4 castProject(float3 world, constant Frame &f) {
    float3 ray = world-f.eye.xyz;
    float z = dot(ray,f.forward.xyz);
    float2 clip = float2(dot(ray,f.right.xyz),dot(ray,f.up.xyz))*2.f*f.screen.z/f.screen.xy;
    clip += (f.geometry.xy/f.screen.xy-0.5f)*float2(2,-2)*z;
    return float4(clip,z-clipNear,z);
}

vertex ToyFragment castVertex(uint i [[vertex_id]], constant Frame &f [[buffer(0)]],
                              device const CastVertex *mesh [[buffer(1)]],
                              constant CastFrame &c [[buffer(2)]],
                              constant float4x4 *bones [[buffer(3)]],
                              device const packed_float3 *deltas [[buffer(4)]],
                              texture2d_array<half,access::read> motion [[texture(4),function_constant(bakedCast)]],
                              texture2d_array<half,access::read> normals [[texture(5),function_constant(bakedCast)]]) {
    CastVertex v = mesh[i];
    float3 p = v.position;
    float3 n = v.normal;
    if (bakedCast) {
        uint2 texel = uint2(i%uint(c.bake.w),i/uint(c.bake.w));
        uint a = uint(c.bake.x), b = uint(c.bake.y);
        p = mix(float3(motion.read(texel,a).xyz),float3(motion.read(texel,b).xyz),c.bake.z);
        n = mix(float3(normals.read(texel,a).xyz),float3(normals.read(texel,b).xyz),c.bake.z);
    } else {
        for (uint k = 0; k < uint(c.mesh.y); ++k)
            p += c.expression[k]*float3(deltas[k*uint(c.mesh.x)+i]);
        float4 w = float4(v.weights)/255.f;
        float4x4 m = bones[v.joints.x]*w.x;
        if (v.weights.y) m += bones[v.joints.y]*w.y;
        if (v.weights.z) m += bones[v.joints.z]*w.z;
        if (v.weights.w) m += bones[v.joints.w]*w.w;
        // An inactive accessory collapses before normal evaluation. The
        // primitive lies entirely beyond the near plane, with no fragments.
        if (m[3].w == 0.f) {
            ToyFragment hidden = {};
            hidden.clip = float4(0,0,-1,1);
            return hidden;
        }
        p = (m*float4(p,1)).xyz;
        // Inverse transpose, without a reciprocal. The final normal is
        // normalized and squash-and-stretch scales are positive.
        float3 a = m[0].xyz, b = m[1].xyz, d = m[2].xyz;
        n = float3x3(cross(b,d),cross(d,a),cross(a,b))*n;
    }
    float3 world = (c.model*float4(p,1)).xyz;
    ToyFragment o;
    o.clip = castProject(world,f);
    o.normal = normalize((c.model*float4(n,0)).xyz);
    o.local = p;
    o.world = world;
    o.uv = v.uv;
    o.color = half4(v.color)/255.h;
    o.surface = half4(v.surface)/half4(255.h,255.h,1.h,255.h);
    return o;
}

float3 castAxes(float3 v, constant Frame &f) {
    return float3(dot(v,f.right.xyz),dot(v,f.up.xyz),-dot(v,f.forward.xyz));
}

// An elongated, rounded softbox in the reflected direction. The short
// feather at its boundary broadens with the material's roughness.
float castBox(float3 r, float3 axis, float2 extent, float rough) {
    float3 u = normalize(cross(float3(0,1,0),axis));
    float3 v = cross(axis,u);
    float2 h = abs(float2(dot(r,u),dot(r,v)))/extent;
    float edge = powr(max(dot(h*h,h*h),0.000001f),0.25f);
    return (1.f-smoothstep(0.72f-rough,1.25f+rough,edge))*smoothstep(0.2f,0.63f,dot(r,axis));
}

fragment half4 castFragment(ToyFragment v [[stage_in]], constant Frame &f [[buffer(0)]],
                            constant CastFrame &c [[buffer(5)]],
                            texture2d<float> night [[texture(3)]]) {
    float3 n = normalize(castAxes(v.normal,f));
    float3 eye = normalize(castAxes(f.eye.xyz-v.world,f));
    float3 r = reflect(-eye,n);
    float3 source = castAxes(f.sun.xyz,f);
    float3 root = normalize(c.model[3].xyz);
    constexpr sampler city(filter::linear,address::repeat,mip_filter::linear);
    float cityLight = night.sample(city,lonLat(root),level(3.f)).x;
    float day = smoothstep(-0.12f,0.29f,dot(root,f.sun.xyz));
    float3 flashAt = root-f.flash.xyz;
    float flash = f.weather.y*f.flash.w*exp(-210.f*dot(flashAt,flashAt));
    float rough = float(v.surface.x), coat = float(v.surface.y);
    float3 base = float3(v.color.rgb);
    float nv = saturate(dot(n,eye));
    float wrap = v.surface.z == 1.h ? 0.32f : 0.09f;
    float3 key = normalize(float3(-0.45,0.76,0.78));
    float3 fill = normalize(float3(0.89,0.36,0.42));
    float broad = saturate((dot(n,key)+wrap)/(1.f+wrap));
    float side = saturate((dot(n,fill)+wrap)/(1.f+wrap));
    float3 light = float3(0.17f,0.19f,0.34f)+float3(1.68f,1.62f,1.51f)*broad;
    light += float3(0.55f,0.49f,0.54f)*side;
    light += day*float3(0.58f,0.48f,0.40f)*saturate(dot(n,source));
    light += float3(0.45f,0.27f,0.1f)*(1.f-day)*cityLight*saturate(-n.y);
    light += float3(0.44f,0.72f,1.25f)*flash;
    float sweep = sin(c.mesh.z*1.12f);
    float box = castBox(r,normalize(float3(-0.68f+0.19f*sweep,0.68f,0.37f)),float2(.34f,.16f),rough);
    float strip = castBox(r,normalize(float3(.93f,.33f,-.3f)),float2(.13f,.43f),rough);
    float fresnel = powr(1.f-nv,4.f);
    float3 gloss = (box*2.4f+strip*1.82f)*float3(.97f,.99f,1.f)*coat;
    gloss += (0.16f+coat)*0.58f*fresnel*float3(.52f,.72f,1.1f);
    float3 rgb = base*light*float(v.surface.w)+gloss;
    float glint = c.mesh.w*box;
    return half4(half3(rgb+glint*1.25f),half(glint));
}

#ifdef CAST_STUDY
struct LayerVertex {
    float4 clip [[position]];
    float2 uv;
};

vertex LayerVertex castLayerVertex(uint i [[vertex_id]],constant Frame &f [[buffer(0)]],
                                    constant float4 &bounds [[buffer(5)]]) {
    float2 st = float2(i&1u,i>>1u);
    float2 pixel = bounds.xy+st*bounds.zw;
    return {float4((pixel/f.screen.xy-0.5f)*float2(2,-2),0,1),st};
}

struct LayerOutput {
    half4 color [[color(0)]];
    float depth [[depth(any)]];
};

fragment LayerOutput castLayerFragment(LayerVertex v [[stage_in]],texture2d<half> layer [[texture(0)]],
                                       depth2d<float> distances [[texture(1)]]) {
    constexpr sampler nearest(filter::nearest,address::clamp_to_edge);
    half4 color = layer.sample(nearest,v.uv);
    if (color.a<0.5h) discard_fragment();
    float d = distances.sample(nearest,v.uv);
    float z = 0.9f/(9.f-8.9f*d);
    return {half4(color.rgb,0),1.f-clipNear/max(z,clipNear)};
}
#endif

// Project the baked tangent normal onto the deformed surface. The
// derivatives follow the UV seams, including mirrored charts and blinking.
float3 castNormal(ToyFragment v, float2 map) {
    float3 a = dfdx(v.world), b = dfdy(v.world);
    float2 u = dfdx(v.uv), w = dfdy(v.uv);
    float3 n = normalize(v.normal);
    float3 h = cross(b,n), k = cross(n,a);
    float3 t = h*u.x+k*w.x, y = h*u.y+k*w.y;
    float s = copysign(1.f,dot(cross(a,b),n));
    t *= s*rsqrt(max(dot(t,t),1.e-30f));
    y *= s*rsqrt(max(dot(y,y),1.e-30f));
    return normalize(n*sqrt(max(.04f,1.f-dot(map,map)))+map.x*t+map.y*y);
}

fragment half4 vinylFragment(ToyFragment v [[stage_in]], constant Frame &f [[buffer(0)]],
                             constant CastFrame &c [[buffer(5)]],
                             texture2d<float> night [[texture(3)]],
                             texture2d<half> albedo [[texture(9)]],
                             texture2d<half> surface [[texture(10)]]) {
    constexpr sampler tile(filter::linear,mip_filter::linear,max_anisotropy(4),address::clamp_to_edge);
    constexpr sampler city(filter::linear,address::repeat,mip_filter::linear);
    int kind = int(v.surface.z+.5h);
    float2 uv = v.uv;
    if (kind == 4) {
        float2 chart = float2(v.color.rg);
        float2 pupil = clamp(chart-c.accent.xy*float2(.059f,-.081f),.01f,.99f);
        uv += (pupil-chart)*float2(v.color.ba);
    }
    float3 base = float3(albedo.sample(tile,uv).rgb);
    float3 grain = float3(surface.sample(tile,uv).rgb);
    // Aim the softboxes at the face even at the very top of a phone.
    // The solar vector remains in world space when the actor turns.
    float3 axis = normalize(f.eye.xyz-c.model[3].xyz-f.up.xyz*length(c.model[0].xyz));
    float3 right = normalize(cross(f.up.xyz,axis));
    float3x3 studioAxes = transpose(float3x3(right,cross(axis,right),axis));
    float3 n = studioAxes*castNormal(v,grain.xy*2.f-1.f);
    float3 eye = normalize(studioAxes*(f.eye.xyz-v.world));
    float3 r = reflect(-eye,n);
    float3 sun = studioAxes*f.sun.xyz;
    float3 root = normalize(c.model[3].xyz);
    float cityLight = night.sample(city,lonLat(root),level(3.f)).x;
    float day = smoothstep(-.14f,.24f,dot(root,f.sun.xyz));
    float3 at = root-f.flash.xyz;
    float flash = f.weather.y*f.flash.w*exp(-210.f*dot(at,at));

    // Softbox, bounce card, sky wrap, then light from the planet.
    float rough = grain.z, coat = float(v.surface.y), ao = float(v.surface.w);
    float nv = saturate(dot(n,eye));
    bool soft = kind == 1 || kind == 9 || kind == 12 || kind == 24;
    float wrap = soft ? .36f : .13f;
    float broad = saturate((dot(n,normalize(float3(.51,.74,.88)))+wrap)/(1.f+wrap));
    float fill = saturate((dot(n,normalize(float3(-.84,.50,.25)))+wrap)/(1.f+wrap));
    float3 bounce = float3(.129f,.152f,.276f)+float3(.037f,.048f,.132f)*saturate(-n.y);
    float3 studio = bounce + float3(1.48f,1.37f,1.32f)*broad*broad + float3(.31f,.38f,.66f)*fill;
    float3 direct = float3(.39f,.33f,.286f)*saturate(dot(n,sun))*day;
    direct += float3(.53f,.28f,.123f)*(1.f-day)*cityLight*saturate(-n.y);
    direct += float3(.57f,.88f,1.57f)*flash;
    float3 light = (studio+direct)*ao;
    if (soft) {
        light += float3(.092f,.062f,.07f)*saturate(.8f-nv)*saturate(n.z);
        light *= mix(float3(.78f,.84f,1.f),float3(1.f),ao);
    }
    if (soft) {
        // White vinyl scatters warm light from the key, with cooler fill
        // in the small cavities between lobes and under the headband.
        light *= float3(.585f,.615f,.781f);
        light *= .643f+.357f*smoothstep(-.72f,.47f,n.y);
        light *= mix(.62f,1.f,smoothstep(.53f,1.f,ao));
    }
    float3 body = base*light;
    float sweep = sin(1.08f*c.mesh.z);
    float box = castBox(r,normalize(float3(.66f+.25f*sweep,.76f,.58f)),
                        float2(.29f,.155f),rough*.64f);
    float strip = castBox(r,normalize(float3(-.91f,.36f,-.27f)),float2(.21f,.51f),rough*.69f);
    float fresnel = powr(1.f-nv,3.6f);
    float wet = c.detail.w;
    if (kind == 1 && wet > 0.f) {
        body *= mix(float3(1.f),float3(.72f,.76f,.88f),wet);
        coat += .19f*wet;
    }
    float3 gloss = (box*2.3f+strip*1.52f)*float3(1.f,.997f,.99f)*coat;
    gloss += (.18f+coat)*fresnel*float3(.24f,.34f,.83f);
    gloss += .96f*coat*powr(saturate(-.876f*r.x+.473f*r.y),17.f);
    if (soft) {
        float rim = powr(1.f-nv,2.5f);
        gloss += .57f*rim*float3(.52f,.69f,.91f);
        gloss += .32f*smoothstep(.58f,.86f,-n.x)*smoothstep(.03f,.48f,n.y);
        body *= mix(.733f,1.f,smoothstep(.118f,.428f,v.local.y));
    }
    gloss += (.12f+wet*.52f)*coat*powr(saturate(r.y+.18f),4.f);
    float emission = 0.f;
    if (kind == 2) { // loops of the terry band
        body = base*(float3(.174f,.389f,.365f)+light*float3(.41f,.61f,.48f))*ao;
        gloss *= .58f;
    } else if (kind == 3) { // brow and lash
        gloss *= .19f;
        body += float3(.005f,.006f,.012f);
    } else if (kind == 4) { // polished eye
        body = base*(.37f+.70f*light);
        gloss *= .059f;
        float sparkle = 1.f-smoothstep(.054f,.122f,rough);
        gloss += 2.05f*sparkle;
        emission = .023f*sparkle;
        if (c.detail.z > .01f) {
            float2 q = float2(v.color.rg)-float2(v.local.x<0.f ? .641f : .36f,.626f);
            float d = min(abs(q.y),abs(.866f*abs(q.x)-.5f*abs(q.y)));
            float star = (1.f-smoothstep(.011f,.021f,d))*(1.f-smoothstep(.068f,.111f,length(q)));
            gloss += star*c.detail.z*float3(.80f,1.02f,1.42f);
            emission += .08f*star*c.detail.z;
        }
    } else if (kind == 5) {
        body = base*mix(float3(1.02f,.69f,.68f),float3(1.2f,.39f,.28f),c.detail.y)
               *(.58f+.31f*light);
        gloss *= .66f;
    } else if (kind == 6) {
        body = base*(.47f+.16f*light);
        gloss *= .028f;
    } else if (kind == 12 || kind == 19) {
        float2 cell = uv*3400.f;
        float3 id = randomCell(floor(cell));
        float bright = smoothstep(.89f,.99f,id.z)*powr(saturate(cos(c.mesh.z*3.4f+id.x*6.28f)),9.f);
        bright *= saturate(1.32f-length(fwidth(cell))*.39f);
        emission = bright*.52f;
        body = base*(.25f+light*.66f) + bright*1.86f;
    } else if (kind == 13 || kind == 20 || kind == 21) {
        body = base*(.23f+light*.45f);
        gloss *= .52f;
        gloss += float3(.36f,.51f,.74f)*powr(1.f-nv,3.f);
        if (kind != 20) {
            body += float3(.038f,.062f,.12f)*saturate(-r.y);
            gloss += 1.3f*powr(saturate(dot(r,normalize(float3(-.57,.78,.22)))),13.f);
        }
    } else if (kind == 14) {
        body = float3(1.51f,.41f,.009f)*(.20f+.57f*light);
        body *= .62f+.38f*nv;
    } else if (kind == 15) {
        body = mix(float3(1.77f,.553f,.037f),float3(1.57f,.084f,.021f),n.y*.5f+.5f);
        emission = .056f;
    } else if (kind == 16) {
        gloss *= .22f;
        body = base*(.27f+light*.48f);
    } else if (kind == 24) {
        float t = smoothstep(.185f,.435f,v.local.y)*(1.f-smoothstep(.45f,.68f,v.local.y));
        body *= mix(float3(1.f),float3(.47f,.49f,.66f),t);
    } else if (kind == 17 || kind == 18) {
        body = base*(.25f+.53f*light);
    }
    float score = c.mesh.w;
    // A sharp moving cross on the curved highlight. Keep its core
    // resolved and send only the short score impulse through bloom.
    float2 point = abs(r.xy-float2(-.48f+.52f*cos(2.7f*c.mesh.z),.42f));
    float2 width = max(fwidth(r.xy),float2(.023f));
    float2 lines = 1.f-smoothstep(float2(0.f),width,point);
    float sparks = dot(lines,1.f-smoothstep(float2(.043f),float2(.29f),point.yx))*saturate(r.z);
    float shine = score*(box+strip*.36f+sparks);
    float3 result = body+gloss+shine*2.1f;
    return half4(half3(result),half(saturate(emission+shine)));
}

struct ShadowVertex {
    float4 clip [[position]];
    float2 disc;
};

vertex ShadowVertex contactVertex(uint i [[vertex_id]], constant float4 &bounds [[buffer(5)]]) {
    float2 uv = 2.f*float2(i&1u,i>>1u)-1.f;
    float2 q = bounds.xy+bounds.zw*uv;
    return {float4((q-.5f)*float2(2,-2),0,1),uv};
}

struct ShadowOutput {
    half4 color [[color(0)]];
    float depth [[depth(any)]];
};

fragment ShadowOutput contactFragment(ShadowVertex v [[stage_in]],
                                      constant Frame &f [[buffer(0)]],
                                      constant float4 &options [[buffer(5)]]) {
    float z = 0.f;
    if (options.y>0.5f) {
        float2 p = (v.clip.xy-f.geometry.xy)/f.screen.z;
        float3 d = normalize(f.forward.xyz+f.right.xyz*p.x-f.up.xyz*p.y);
        float t = -dot(f.eye.xyz,d);
        float h = t*t-dot(f.eye.xyz,f.eye.xyz)+1.f;
        if (h<0.f || t<0.f) discard_fragment();
        float depth = dot(d,f.forward.xyz)*(t-sqrt(h));
        z = 1.f-clipNear/max(clipNear,depth*.996f);
    }
    float2 distance = float2(abs(v.disc.x)-.38f,v.disc.y);
    float body = .42f*exp(-3.6f*dot(v.disc,v.disc));
    float shoes = .57f*exp(-dot(distance*distance,float2(15.f,7.f)));
    float shadow = (body+shoes*options.z)*options.x*(1.f-smoothstep(.78f,1.f,length(v.disc)));
    return {half4(0.h,0.h,0.h,half(shadow)),z};
}
