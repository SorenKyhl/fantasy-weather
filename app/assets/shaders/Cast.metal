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
