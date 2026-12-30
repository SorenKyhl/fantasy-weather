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
    if (v.surface.z == 54) {
        // City shower. Fold a tiny solid drop into its own centre at
        // both ends so no streak jumps as the phase wraps.
        bool snow = v.surface.x > 72;
        float a = fract(float(v.color.w)/255.f+c.mesh.z*(snow ? .54f : 1.72f));
        float size = smoothstep(.015f,.193f,min(a,1.f-a));
        p -= (1.f-size)*(float3(v.color.rgb)-128.f)/3200.f;
        p.xy += snow ? float2(.031f*sin(a*5.2f+c.mesh.z),.15f*(.5f-a))
                     : float2(-.042f,-.195f)*(a-.5f);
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

// Stable, local-space powder. The micro crystals disappear before the
// spacing falls below a pixel. An isolated glint blooms during a sweep.
float2 castIceDust(float3 point, float time, float count) {
    float3 p = float3(dot(point,float3(.536f,.793f,-.290f)),
                      dot(point,float3(-.723f,.213f,-.657f)),
                      dot(point,float3(-.459f,.562f,.683f)))*count;
    p += .21f*sin(p.zxy*1.39f+.85f*p.yzx);
    float pixel = max(length(dfdx(p)),length(dfdy(p)));
    float resolved = 1.f-smoothstep(.37f,1.21f,pixel);
    float3 cell = floor(p);
    float3 seed = randomCell(cell.xy+float2(79.f,157.f)*cell.z);
    float3 delta = fract(p)-(.207f+.586f*seed);
    float bead = (1.f-smoothstep(.042f,.211f,dot(delta,delta)))*resolved;
    float twinkle = powr(saturate(cos(2.58f*time+seed.z*6.283f)),7.f);
    return float2(bead*(seed.x+.29f),bead*twinkle*smoothstep(.27f,.75f,seed.y));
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
        float bright = c.mesh.w*smoothstep(.89f,.99f,id.z)*powr(saturate(cos(c.mesh.z*3.4f+id.x*6.28f)),9.f);
        bright *= saturate(1.32f-length(fwidth(cell))*.39f);
        emission = bright*.52f;
        body = base*(.25f+light*.66f) + bright*1.86f;
        if (c.accent.w > .5f) {
            float2 small = castIceDust(v.local,c.mesh.z,98.f);
            float2 large = castIceDust(v.local,c.mesh.z,56.f);
            float sugar = .33f*large.x+.59f*small.x;
            float fleck = (.21f+.79f*c.mesh.w)*(.76f*large.y+small.y);
            float blue = smoothstep(-.92f,.58f,n.y)*(.3f+.7f*ao);
            body = base*(.24f+.48f*light);
            body *= mix(float3(.446f,.563f,1.04f),float3(1.f,1.03f,1.29f),blue);
            body += float3(.013f,.059f,.363f)*saturate(.68f-n.y)*ao;
            body *= .88f+.49f*sugar;
            gloss = (.108f*gloss+.196f*sugar+2.36f*fleck)*float3(.86f,.93f,1.f);
            emission = .38f*fleck;
        }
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
    if (kind >= 25 && kind <= 35) {
        // The two softboxes separate a very thin coat from rounded edges.
        float kicker = castBox(r,normalize(float3(.84f,.46f,.35f)),float2(.115f,.336f),rough);
        float wide = castBox(r,normalize(float3(-.56f+.17f*sweep,.772f,.26f)),
                             float2(.293f,.106f),rough*.47f);
        float catchLight = castBox(r,normalize(float3(-.91f,.27f,-.27f)),float2(.089f,.265f),rough);
        float vert = castBox(r,normalize(float3(.78f,-.09f,.63f)),float2(.061f,.69f),rough);
        float kick = powr(saturate(dot(r,normalize(float3(-.82f,.25f,.27f)))),61.f);
        float reflected = 1.32f*wide + 1.52f*kicker + .99f*catchLight + .51f*kick;
        float edge = powr(1.f-nv,2.64f);
        float spot = powr(saturate(dot(r,normalize(float3(-.833f,.14f,.53f)))),86.f);
        float back = smoothstep(-.72f,.62f,n.y);
        float dome = powr(saturate(dot(r,normalize(float3(-.54f,.71f,.53f)))),8.f);
        gloss = coat*(reflected+.39f*edge);
        gloss += .063f*powr(saturate(r.y+.04f),7.f);
        if (kind == 25 || kind == 33) {
            float power = kind == 25 ? 1.f : .16f+.84f*c.detail.x;
            float layer = .57f+.43f*nv;
            body = base*float3(2.67f,.745f,.552f)*(.30f+.62f*light)*power;
            body *= float3(layer,layer*layer,.76f+.28f*nv);
            float trim = smoothstep(.41f,.87f,nv)*(1.f-smoothstep(.9f,.996f,nv));
            float tape = castBox(r,normalize(float3(-.65f,-.01f,.74f)),
                                 float2(.058f,.65f),rough*.61f);
            gloss *= .39f+.61f*back;
            gloss += coat*(.282f*tape+.318f*vert)*smoothstep(-.42f,.36f,v.local.y-1.12f);
            gloss += .19f*dome;
            gloss *= .87f;
            gloss += .112f*spot*back;
            gloss *= float3(1.f,.973f,.74f);
            gloss += float3(.123f,.086f,.00057f)*trim;
            if (kind == 33) {
                // Honey-colored vinyl brightens toward the middle of
                // each rounded facet and goes amber around the edges.
                float face = smoothstep(.73f,.998f,nv);
                body *= float3(.89f,.65f+.27f*face,.64f)*(.51f+.51f*back);
                gloss *= .46f+.49f*back;
                gloss += .82f*coat*(tape+.6f*vert)*back;
                gloss += .088f*dome;
                body += float3(.383f,.027f,.001f)*powr(c.detail.x,2.f);
                emission = .023f*c.detail.x + c.mesh.w;
            }
        } else if (kind == 26) {
            gloss *= .273f;
            body *= float3(.82f,.94f,.74f);
            gloss += float3(.028f,.032f,.047f)*saturate(n.y+.179f);
            // Move a slim card across the raised marks at the contact
            // beat. The dark graduations stay legible on either side.
            float dash = v.local.x+.337f*v.local.y;
            float center = mix(-.49f,.96f,c.accent.z);
            float width = max(.064f,1.2f*fwidth(dash));
            float streak = c.mesh.w*(1.f-smoothstep(.013f,width,abs(dash-center)));
            gloss += streak*float3(1.91f,1.45f,.75f);
            emission += .63f*streak;
        } else if (kind == 27) {
            // The back wall is the first clear primitive. Opaque drops,
            // liquid and ticks have already written the common depth.
            if (dot(n,eye)<=0.f) discard_fragment();
            float x = abs(n.x);
            float film = 1.f-smoothstep(.041f,.082f,abs(x-.794f));
            float stripe = 1.f-smoothstep(.008f,.031f,abs(x-.93f));
            float ribbon = 1.f-smoothstep(.003f,.021f,abs(x-.68f));
            float rim = powr(1.f-nv,1.49f);
            float fade = smoothstep(.171f,.279f,v.local.y);
            if (v.color.a < .5h) {
                float3 frost = mix(float3(.85f,.947f,1.04f),float3(.125f,.50f,.91f),x*x);
                return half4(half3(frost*(.87f+.22f*light)),half(.437f+.246f*x));
            }
            float sheen = .211f*film+.393f*stripe+.061f*ribbon;
            float under = smoothstep(-.026f,.022f,.254f+1.236f*c.detail.x-v.local.y);
            float3 edgeTint = mix(float3(.15f,.37f,.73f),float3(.004f,.074f,.336f),under);
            float darkLine = 1.f-smoothstep(.006f,.027f,abs(v.local.y-.191f));
            float clear = .016f+.511f*rim+.78f*(1.f-fade)+.37f*darkLine;
            edgeTint = mix(float3(.006f,.041f,.19f),edgeTint,fade);
            edgeTint *= 1.f-.6f*darkLine;
            float highlight = .43f*reflected+.135f*vert+.411f*edge+sheen;
            highlight *= .48f+.52f*fade;
            highlight += .23f*powr(abs(n.y),6.f);
            float3 color = edgeTint*(.406f+.361f*light)+highlight*float3(1.3f,1.52f,1.92f);
            return half4(half3(color),half(saturate(clear+.87f*highlight)));
        } else if (kind == 32) {
            // A broad sweep over the storm cloud. Let the secondary lobe
            // catch only the side of the box, keeping the belly dark.
            body = base*(.221f+.482f*light);
            body += float3(.137f,.021f,.001f)*saturate(-n.y)*(.06f+c.mesh.w);
            float plume = castBox(r,normalize(float3(-.41f+.235f*sweep,.882f,-.28f)),
                                  float2(.43f,.139f),rough);
            float side = castBox(r,normalize(float3(.93f,.332f,.129f)),float2(.093f,.394f),rough);
            gloss = float3(.826f,.89f,1.f)*(.218f*wide+.943f*side+.89f*plume+.206f*catchLight);
            gloss += float3(.032f,.047f,.068f)*fresnel+.003f*saturate(n.y);
            gloss += .005f*castBox(r,normalize(float3(.0f,.58f,.86f)),float2(.94f,.504f),.07f);
            gloss *= (.16f+.84f*back);
            body *= float3(.76f,.767f,.722f);
            body += float3(.006f,.008f,.011f)*back;
            gloss += .024f*powr(saturate(dot(r,normalize(float3(.11f,.88f,.34f)))),3.f);
        } else {
            float rim = powr(1.f-nv,1.71f);
            float wrap = .39f+.61f*nv;
            body = base*(.241f+.681f*light);
            if (kind == 28) {
                float wave = powr(saturate(-n.y+.14f),2.6f);
                float glint = castBox(r,normalize(float3(-.78f,.04f,.57f)),float2(.082f,.51f),rough);
                float pool = 1.f-smoothstep(.175f,.244f,v.local.y);
                float wall = (1.f-pool)*(1.f-smoothstep(.21f,.50f,abs(n.y)));
                body *= float3(.32f,.511f,1.48f)*(.19f+.81f*wrap);
                body *= 1.f-.469f*pool;
                gloss *= 1.f-.912f*pool-.524f*wall;
                gloss += (1.f-pool)*.123f*dome;
                body += float3(.002f,.082f,.287f)*wave;
                gloss += (.38f*rim+.116f*wave)*float3(.14f,.52f,1.04f);
                gloss += (.149f*vert+.147f*glint)*(1.f-.78f*wall);
                gloss += powr(saturate(dot(r,normalize(float3(.49f,.73f,-.105f)))),24.f)*.267f;
            } else if (kind == 30) {
                body *= float3(1.78f,.824f,.826f)*(.61f+.39f*nv);
                gloss *= float3(.84f,.74f,.62f);
                gloss += float3(.38f,.32f,.27f)*vert*smoothstep(.372f,.89f,v.local.y);
                gloss += .079f*dome;
            } else if (kind == 35) {
                body = base*float3(.36f,.44f,.474f)*(.29f+.47f*light);
                gloss = .256f*gloss+.47f*vert+.013f;
            } else if (kind == 29) {
                // A bright outer bevel and a darker middle like an
                // inclusion seen through the far side of the ice.
                float2 ice = castIceDust(v.local,c.mesh.z,81.f);
                float glint = 1.f-smoothstep(.002f,.022f,abs(grain.z-.175f));
                float clear = smoothstep(.41f,.93f,nv);
                body *= float3(.21f,.33f,.991f)*(.24f+.59f*clear);
                body += float3(.011f,.037f,.194f)*powr(1.f-abs(r.y),3.f);
                gloss *= .46f;
                gloss += float3(.224f,.368f,.584f)*(.18f*glint+.69f*rim+.63f*ice.x);
                gloss += .139f*vert+.944f*ice.y;
                float bevel = powr(saturate(1.f-abs(nv-.692f)),19.f);
                gloss += bevel*.35f+powr(saturate(n.y),9.f)*.18f;
            } else {
                body *= float3(.47f,.71f,1.29f)*wrap;
                gloss += float3(.137f,.294f,.589f)*rim;
                if (kind == 31) {
                    float2 ice = castIceDust(v.local,c.mesh.z,126.f);
                    gloss += .161f*vert+.133f*ice.x+.69f*ice.y;
                } else if (kind == 34) {
                    gloss += .16f*dome+.17f*edge;
                    body *= 1.24f;
                    gloss += .084f;
                }
            }
        }
    }
    float score = c.mesh.w;
    if (kind >= 36 && kind <= 45) {
        // A soft ceiling and two long cards, with a much smaller eye light.
        // Keep the fill cool at the bottom of each portrait and let the
        // atmosphere, night side and lightning adjust the key.
        float key = saturate(dot(n,normalize(float3(-.47f,.74f,.75f)))*.76f+.24f);
        float tape = castBox(r,normalize(float3(-.53f+.17f*sweep,.79f,.18f)),
                             float2(.29f,.125f),rough);
        float side = castBox(r,normalize(float3(.86f,.38f,-.28f)),float2(.12f,.35f),rough);
        float edge = powr(1.f-nv,3.f);
        float scatter = saturate(.44f+.56f*n.y);
        float3 softbox = float3(.108f,.093f,.146f)+key*key*float3(.636f,.565f,.54f)+.163f*light;
        softbox *= (.16f+.84f*ao)*(.61f+.39f*scatter);
        body = base*softbox;
        float gleam = .286f*tape+.224f*side+.064f*box+.131f*strip;
        gleam += .048f*powr(saturate(.7f*r.x+.59f*r.y+.355f),5.f);
        float rim = edge*saturate(n.y+.59f);
        gloss = coat*(gleam+float3(.12f,.17f,.25f)*rim);
        if (kind == 36 || kind == 45) {
            float snow = smoothstep(.60f,.88f,min(base.r,min(base.g,base.b)));
            body *= mix(float3(.74f,.93f,.98f),float3(1.21f,1.27f,1.41f),snow);
            body += snow*float3(.042f,.035f,.068f)*ao;
            body *= mix(float3(1.f),float3(1.064f,1.003f,.985f)*(.78f+.33f*scatter),snow);
            float pearl = exp(-16.f*max(0.f,1.f-dot(r,normalize(float3(-.80f,.55f,-.12f)))));
            float bright = exp(-75.f*max(0.f,1.f-dot(r,normalize(float3(.49f,.91f,.34f)))));
            float dark = 1.f-smoothstep(.13f,.36f,max(max(base.r,base.g),base.b));
            float pigment = (1.f-dark)*(1.f-snow);
            body = body*(1.f+.32f*dark)+dark*base*.097f;
            body = mix(body,base*(.147f+.907f*softbox)*float3(.87f,.91f,.85f),pigment);
            body *= (1.f+.23f*key)*powr(ao,1.16f);
            float overhead = powr(saturate(dot(r,normalize(float3(-.38f,.834f,.47f)))),28.f);
            float wall = powr(saturate(dot(r,normalize(float3(.773f,.557f,-.21f)))),34.f);
            gloss = gloss*mix(.56f,.129f,dark)+coat*(.174f*pearl+.19f*bright+.097f*wall+.122f*overhead);
            gloss += .26f*coat*snow*powr(saturate(-.89f*r.x+.49f*r.y),71.f);
            gloss += float3(.33f,.48f,.72f)*edge*saturate(n.y+.55f);
            gloss += dark*float3(.19f,.094f,.024f)*edge*saturate(-n.y+.2f);
            gloss += coat*(.19f+.81f*snow)*.427f*edge*float3(.79f,.89f,1.f);
            gloss += coat*.06f*powr(saturate(r.y),4.f)*float3(.98f,.98f,1.f);
            gloss *= powr(ao,2.f);
            if (kind == 45) {
                float shut = smoothstep(.45f,.92f,c.expression.x);
                body = mix(body,float3(.006f,.004f,.009f),shut);
                gloss *= 1.f-shut;
            }
        } else if (kind == 37 || kind == 41) {
            body *= float3(.60f,.55f,.58f);
            gloss *= kind == 41 ? .64f : .06f;
            if (kind == 41) {
                body += float3(.008f,.005f,.005f);
                gloss += .21f*powr(saturate(.27f*r.x+.83f*r.y+.53f*r.z),19.f);
            }
        } else if (kind == 38) {
            float2 xy = float2(v.color.rg);
            float2 d = xy-float2(.641f+.038f*sweep,.26f);
            float pupil = length((xy-.5f)*2.f);
            float fleck = 1.f-smoothstep(.117f,.168f,length(d));
            fleck += .51f*(1.f-smoothstep(.021f,.073f,length(xy-float2(.293f,.66f))));
            float flare = exp(-19.f*dot(d,d));
            body = base*(.22f+.49f*xy.y+.06f*light)*(1.f-.53f*smoothstep(.67f,.969f,pupil));
            gloss = (1.f-c.expression.x)*float3(1.7f*fleck+.041f*flare+.003f*gleam);
        } else if (kind == 39) {
            float t = smoothstep(.47f,1.07f,2.f*length(float2(v.color.rg)-.5f));
            body = mix(base*float3(1.28f,.57f,.57f),float3(.64f,.591f,.69f),t*.86f)*(.78f+.23f*light);
            gloss *= .32f;
            float spec = length(float2(v.color.rg)-float2(.685f,.287f));
            gloss += .207f*(1.f-smoothstep(.027f,.114f,spec));
            if (base.b < .132f) {
                body = base*float3(1.23f,.67f,.58f)*(.67f+.28f*light);
                gloss *= .37f;
            }
        } else if (kind == 40) {
            float warmth = .72f+.28f*ao;
            body = base*(.188f+1.033f*softbox)*float3(3.32f,1.075f,.53f)*warmth*ao;
            gloss = coat*(.833f*gleam*float3(1.f,1.f,.74f)+.29f*rim);
            gloss += coat*1.21f*castBox(r,normalize(float3(-.62f+.12f*sweep,.614f,-.52f)),float2(.36f,.091f),rough);
            gloss += coat*float3(.34f,.31f,.24f)*powr(saturate(dot(r,normalize(float3(-.65f,.81f,.2f)))),88.f);
        } else if (kind == 42) {
            // A broad reflection on the top of each rounded sunglass.
            float2 xy = float2(v.color.rg);
            float horizon = .51f-.13f*xy.x-.07f*n.y+.03f*sweep;
            float upper = 1.f-smoothstep(horizon-.07f,horizon+.05f,xy.y);
            float sky = upper*(.016f+.041f*saturate(n.x+.63f));
            body = base*float3(.49f,.38f,.48f)+float3(.82f,.79f,1.06f)*sky;
            gloss = .031f*tape+.049f*side+.022f*strip;
        } else if (kind == 44) {
            body = base*(.356f+.61f*softbox)*float3(.744f,.905f,1.77f);
            body *= .18f+.82f*ao;
            gloss = gleam*.331f+rim*float3(.028f,.079f,.24f);
        } else if (kind == 43) {
            body = base*(.263f+.47f*light)*ao;
            gloss *= .173f;
        }
    }
    if (kind >= 46) {
        // The miniature streets have a single baked material. Keep
        // distant facades warm while their roofs catch the actual sun.
        body = base*(float3(.18f,.156f,.169f)+light*.795f)*(.54f+.46f*ao);
        gloss *= (.52f+.32f*ao);
        if (kind == 47) {
            float lit = smoothstep(.08f,.46f,base.r-base.b*.69f)
                      * (1.f-smoothstep(.25f,.57f,rough));
            body += base*float3(1.58f,1.13f,.43f)*lit;
            emission = .49f*lit;
        } else if (kind == 48) {
            body = base*(1.69f+.51f*light);
            emission = .44f;
        } else if (kind == 49 || kind == 60) {
            // Animated highlights broken up by the sculpted water and
            // the tangent-space wave bake. Fade out below a screen pixel.
            float phase = dot(v.local.xz,float2(12.6f,79.f));
            float resolve = 1.f-smoothstep(1.7f,5.f,fwidth(phase));
            float wave = .5f+.5f*cos(phase+7.f*grain.x+2.07f*c.mesh.z);
            float sky = powr(saturate(.72f+r.y-.14f*r.x),4.f);
            float reflected = smoothstep(.21f,.72f,base.r);
            float sparkle = powr(wave,6.f)*resolve*sky;
            body = base*(.28f+.29f*light)+base*(1.53f+wave)*reflected;
            gloss *= .18f*smoothstep(.42f,.83f,n.y);
            gloss += float3(.013f,.037f,.073f)*sky+.46f*sparkle;
            emission = .52f*reflected+.27f*sparkle;
        } else if (kind == 50) {
            float2 ice = castIceDust(v.local,c.mesh.z,29.f);
            body *= float3(.706f,.753f,.85f)*(.76f+.24f*ao);
            gloss += ice.x*.112f+ice.y*.922f;
            emission = ice.y*.317f;
        } else if (kind == 51) {
            body *= .78f+.36f*smoothstep(-.43f,.48f,n.y);
            gloss *= .41f;
        } else if (kind == 52) {
            // Silvered curved sculpture. A pale sky, a dark urban
            // horizon and broken strips of reflected light below it.
            float city = .52f+.3f*sin(15.f*r.x)+.18f*cos(25.f*r.x);
            float pane = smoothstep(.0f,.073f,r.y-.268f*city+.14f);
            float3 horizon = mix(float3(.018f,.018f,.076f),float3(.146f,.223f,.415f),pane);
            horizon += powr(saturate(-r.y),2.f)*float3(.128f,.092f,.16f);
            horizon += smoothstep(.5f,.91f,r.y)*float3(.14f,.27f,.79f);
            horizon += float3(2.37f,.621f,.14f)*exp(-16.f*abs(r.y+.185f));
            body = base*(.044f*light+.023f+horizon)*ao;
            gloss *= .42f;
        } else if (kind == 53) {
            body = base*(1.38f+.047f*light)+float3(3.f,.91f,.12f)*powr(1.f-nv,2.32f);
            gloss *= .089f;
            emission = .91f+.09f*sweep;
        } else if (kind == 54) {
            body = base*(1.1f+.29f*light);
            emission = .34f;
        } else if (kind == 55) {
            gloss += float3(.09f,.22f,.38f)*fresnel;
        } else if (kind == 56) {
            body *= .76f+.27f*smoothstep(-.53f,.28f,n.y);
            gloss *= .36f;
            gloss += .24f*float3(.52f,.6f,1.f)*fresnel;
        } else if (kind == 58) {
            float wave = .5f+.5f*cos(3.f*c.mesh.z+9.7f*grain.x+7.4f*grain.y);
            body = base*(.71f+.34f*light+wave*.33f);
            gloss = gloss*.32f+base.rrr*(.39f+wave*.55f)+fresnel*float3(.02f,.211f,.19f);
            emission = .19f*base.r;
        }
        if (v.color.a == 0.h && kind < 49) {
            float warm = saturate(.83f*n.x+.37f*n.y)*smoothstep(.31f,1.12f,v.local.y);
            body *= float3(.82f,.73f,.69f);
            body += float3(1.32f,.415f,.117f)*(.19f+base)*warm;
            gloss *= float3(1.2f,.57f,.3f);
        }
        float under = smoothstep(.04f,.56f,v.local.y);
        gloss *= mix(.128f,1.f,under);
        body *= mix(float3(.197f,.214f,.37f),float3(1.f),under);
    }
    // A sharp moving cross on the curved highlight. Keep its core
    // resolved and send only the short score impulse through bloom.
    float2 point = abs(r.xy-float2(-.48f+.52f*cos(2.7f*c.mesh.z),.42f));
    float2 width = max(fwidth(r.xy),float2(.023f));
    float2 lines = 1.f-smoothstep(float2(0.f),width,point);
    float sparks = dot(lines,1.f-smoothstep(float2(.043f),float2(.29f),point.yx))*saturate(r.z);
    float strength = kind >= 46 ? 1.f : kind == 26 ? .11f : kind >= 25 ? .39f : .54f;
    float shine = score*strength*(box+strip*.36f+sparks);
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
