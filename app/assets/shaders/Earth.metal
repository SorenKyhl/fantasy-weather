#include <metal_stdlib>
using namespace metal;

// Swift FrameUniforms uses one 16-byte vector per line, in this order.
struct Frame {
    float4 screen;       // drawable pixels, focal length, elapsed seconds
    float4 eye;
    float4 forward;
    float4 right;
    float4 up;
    float4 sun;
    float4 surface;      // relief, water BRDF, lights, air
    float4 clouds;       // cover, shadows, drift, zoom
    float4 weather;
    float4 post;
};

vertex float4 fullscreen(uint i [[vertex_id]]) {
    return float4(i == 1 ? 3.f : -1.f, i == 2 ? 3.f : -1.f, 0.f, 1.f);
}

float2 lonLat(float3 n) {
    return float2(0.5f + atan2(n.x, n.z) / (2*M_PI_F),
                  0.5f - asin(clamp(n.y,-1.f,1.f)) / M_PI_F);
}

// The +/-180° jump is one texture width, not a footprint spanning the world.
float2 seamless(float2 d) {
    return d - float2(round(d.x), 0.f);
}

float3 waterBRDF(float3 n, float3 v, float3 l, float slope) {
    // Trowbridge-Reitz distribution, height-correlated Smith masking and
    // Schlick Fresnel for an air-water interface (index of refraction 1.333).
    float3 h = normalize(l+v);
    float nv = max(dot(n,v), 0.001f);
    float nl = saturate(dot(n,l));
    float nh = saturate(dot(n,h));
    float a2 = slope*slope;
    float d = 1.f + nh*nh*(a2-1.f);
    float D = a2 / (M_PI_F*d*d);
    float G = 0.5f / max(0.001f, nl*sqrt(nv*nv*(1.f-a2)+a2) + nv*sqrt(nl*nl*(1.f-a2)+a2));
    float F = 0.0204f + 0.9796f*powr(1.f-saturate(dot(v,h)), 5.f);
    float sky = 0.0204f + 0.9796f*powr(saturate(1.f-nv), 5.f);
    return float3(M_PI_F * D*G*F*nl) + float3(0.038f,0.088f,0.17f)*sky;
}

fragment half4 planet(float4 pixel [[position]], constant Frame &f [[buffer(0)]],
                      texture2d<float> day [[texture(0)]],
                      texture2d<float> relief [[texture(1)]],
                      texture2d<float> depth [[texture(2)]],
                      texture2d<float> night [[texture(3)]],
                      sampler earth [[sampler(0)]]) {
    float2 p = (pixel.xy - f.screen.xy*0.5f) / f.screen.z;
    float3 origin = f.eye.xyz;
    float3 ray = normalize(f.forward.xyz + f.right.xyz*p.x - f.up.xyz*p.y);
    float b = -dot(origin,ray);
    float edge = 1.f - dot(origin,origin) + b*b;
    float footprint = max(fwidth(edge), 0.000001f);
    if (edge < -footprint || b < 0.f) return half4(0,0,0,1);

    float3 n = normalize(origin + ray*(b-sqrt(max(edge,0.f))));
    float3 v = -ray;
    float3 sun = f.sun.xyz;
    float mu = dot(n,sun);
    float2 uv = lonLat(n);
    float2 dx = seamless(dfdx(uv)), dy = seamless(dfdy(uv));
    auto grad = gradient2d(dx,dy);
    float3 base = day.sample(earth,uv,grad).rgb;
    float3 packed = relief.sample(earth,uv,grad).rgb;
    float seabed = depth.sample(earth,uv,grad).r;
    // Some of the original monthly mosaic has black water along coasts.
    float darkWater = 1.f - smoothstep(0.002f,0.010f,max(base.r,base.g));
    float sea = max(darkWater, smoothstep(0.12f,0.88f,packed.b));
    float3 east = float3(n.z,0,-n.x) * rsqrt(max(0.000001f,1.f-n.y*n.y));
    float3 north = cross(n,east);
    float2 slope = (packed.rg-0.5f)*2.f;
    float3 normal = normalize(n + (slope.x*east+slope.y*north)*f.surface.x*(1.f-sea));
    float3 land = powr(base, float3(0.86f)) * float3(1.19f,1.04f,1.13f);
    land = mix(land, float3(dot(land, float3(0.23f,0.68f,0.09f))),0.15f);
    float shelf = smoothstep(0.87f,1.f,seabed);
    float shoal = smoothstep(0.97f,1.f,seabed) * (1.f-smoothstep(0.30f,0.75f,abs(n.y)));
    float3 ocean = float3(0.004f,0.019f,0.057f) + float3(0.002f,0.01f,0.016f)*seabed;
    ocean += float3(0.001f,0.012f,0.011f)*shelf + float3(0.001f,0.014f,0.01f)*shoal;
    ocean += min(float3(0.04f,0.14f,0.18f),base)*0.47f;
    float3 albedo = mix(land,ocean,sea);
    float3 solar = mix(float3(1.13f,0.56f,0.26f),float3(1.f,0.99f,0.96f),smoothstep(-0.02f,0.25f,mu));
    float lit = smoothstep(-0.12f,0.07f,mu);
    float diffuse = max(0.f,dot(normal,sun)) * smoothstep(-0.03f,0.06f,mu);
    float3 color = albedo*(solar*(diffuse+0.06f*lit)+float3(0.005f,0.009f,0.024f));
    if (f.surface.y > 0.5f && sea > 0.f) {
        float alpha = 0.091f + min(0.08f,footprint);
        color += waterBRDF(n,v,sun,alpha)*solar*sea*lit;
    }
    // Street lights emerge on the night side over about eight degrees.
    float dusk = 1.f - smoothstep(-0.145f,-0.005f,mu);
    if (f.surface.z > 0.5f && dusk > 0.f) {
        float energy = night.sample(earth,uv,grad).r;
        float3 tungsten = mix(float3(1.f,0.41f,0.12f),float3(1.f,0.64f,0.32f),energy*energy);
        color += 1.65f * tungsten * energy * dusk;
    }
    color *= saturate(edge/footprint + 0.5f);
    return half4(half3(color),1.h);
}

float3 aces(float3 x) {
    return saturate((x*(2.51f*x+0.03f))/(x*(2.43f*x+0.59f)+0.14f));
}

fragment half4 finish(float4 pixel [[position]], constant Frame &f [[buffer(0)]],
                      texture2d<float> hdr [[texture(0)]]) {
    float3 color = hdr.read(uint2(pixel.xy)).rgb;
    // The drawable performs the final linear -> sRGB conversion.
    return half4(half3(aces(color*1.35f)),1.h);
}
