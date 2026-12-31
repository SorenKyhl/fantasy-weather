#include <metal_stdlib>
using namespace metal;

// Swift FrameUniforms uses one 16-byte vector per line, in this order.
struct Frame {
    float4 screen;       // drawable pixels, focal length, elapsed seconds
    float4 eye;          // w = extra footer height for comparison controls
    float4 forward;      // w = drawable density relative to 3×
    float4 right;        // w = horizontal tile coordinate of focus
    float4 up;           // w = vertical tile coordinate of focus
    float4 sun;          // solar direction, regional cloud detail
    float4 surface;      // relief, water BRDF, lights, air
    float4 clouds;       // cover, shadows, drift, zoom
    float4 weather;      // radar, lightning, Fresnel, limb
    float4 post;
    float4 flash;
    float4 geometry;     // projected center, cloud parallax, cloud crests
    float4 quality;      // reduced pixel size, sky mix, ground mix
    float4 comparison;   // duel visibility, optional written HDR extent, spare
    float4 optics;       // Rayleigh, Mie, aerial perspective, control contrast
    float4 layers;       // fine clouds, twilight color, sunset limb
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

float3 waterBRDF(float3 n, float3 v, float3 l, float slope, float fresnel, float3 axis) {
    // Anisotropic wave slopes, height-correlated Smith masking and
    // Schlick Fresnel for an air-water interface (index of refraction 1.333).
    float3 h = (l+v)*rsqrt(max(1.e-10f,dot(l+v,l+v)));
    float nv = max(dot(n,v), 0.001f);
    float nl = saturate(dot(n,l));
    float nh = saturate(dot(n,h));
    // Separate slopes along and across the wave fronts. The long footprint
    // follows the tangent plane, even at grazing incidence.
    float3 side = cross(n,axis);
    float2 a = float2(1.82f,0.91f)*slope;
    float2 q = float2(dot(h,axis),dot(h,side))/a;
    // A Beckmann lobe gives the solar reflection a rounded shoulder.
    // Retain a GGX tail for the more steeply inclined wave facets.
    float nh2 = max(nh*nh,0.0001f);
    float r2 = dot(q,q);
    constexpr float core = 2.25f;
    float d = nh2 + core*r2;
    float D = mix(core/(d*d),exp(-r2/nh2)/(nh2*nh2),0.78f)/(M_PI_F*a.x*a.y);
    float2 eye = float2(dot(v,axis),dot(v,side))*a;
    float2 sun = float2(dot(l,axis),dot(l,side))*a;
    float G = 0.5f / max(0.001f, nl*sqrt(nv*nv+dot(eye,eye)) + nv*sqrt(nl*nl+dot(sun,sun)));
    float F = 0.0204f + 0.9796f*fresnel*powr(1.f-saturate(dot(v,h)), 5.f);
    float sky = 0.0204f + 0.9796f*fresnel*powr(saturate(1.f-nv), 5.f);
    return float3(M_PI_F * D*G*F*nl) + float3(0.076f,0.132f,0.214f)*sky;
}

// Optical transport in kilometres. A small LUT stores sunlight through
// curved density layers. The view integral is evaluated for the actual ray.
constant float R = 6371.f;
constant float H = 100.f;
constant float3 betaR = float3(0.005802f,0.013558f,0.03310f);
constant float betaM = 0.00399f;
constant float extinctionM = 0.00444f;

float2 density(float h) {
    return exp(-max(h,0.f)*float2(1.f/8.f,1.f/1.2f));
}

kernel void sunlight(texture2d<half, access::write> out [[texture(0)]],
                     uint2 tid [[thread_position_in_grid]]) {
    float2 q = float2(tid) / float2(out.get_width()-1, out.get_height()-1);
    float mu = q.x*1.22f-0.22f;
    float r = R+H*q.y*q.y;
    float b = r*mu;
    float d = sqrt(max(0.f,b*b+(R+H)*(R+H)-r*r))-b;
    if (b<0 && (r*r-b*b)<R*R) {
        out.write(half4(0),tid);
        return;
    }
    float2 mass = 0;
    for (int i=0; i<64; ++i) {
        float x = (float(i)+0.5f)/64.f;
        float t = d*x*x;
        float h = sqrt(r*r+t*(t+2*b))-R;
        mass += density(h)*(2.f*d*x/64.f);
    }
    out.write(half4(half3(exp(-mass.x*betaR - mass.y*extinctionM)),1.h),tid);
}

float3 solarBeam(texture2d<float> lut, float mu, float height) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 uv = float2((mu+0.22f)/1.22f,sqrt(saturate(height/H)));
    float2 wh = float2(lut.get_width(),lut.get_height());
    return lut.sample(s, (uv*(wh-1.f)+0.5f)/wh,level(0)).rgb;
}

struct Air {
    float3 light;
    float3 transmission;
};

Air scatter(float3 ray, float3 sun, float3 origin, float b, float edge, texture2d<float> lut, float2 components) {
    float cosine = dot(ray, sun);
    float g = 0.76f;
    float phaseR = 3.f/(16.f*M_PI_F)*(1.f+cosine*cosine);
    float phaseM = (1.f-g*g)/(4.f*M_PI_F*powr(1.f+g*g-2.f*g*cosine,1.5f));
    // At metro scale the lens enters the atmosphere. Looking up from
    // inside it still crosses air, but never the far side of the planet.
    float chord = sqrt(max(0.f,edge+min(b,0.f)*min(b,0.f)+H/R*(2.f+H/R)));
    float start = max(0.f,b-chord);
    float end = max(start,(edge>0.f) ? b-sqrt(edge) : b+chord);
    float lengthKm = (end-start)*R;
    Air air = { float3(0), float3(1) };
    // At 100 km the tangent to the solar shadow falls 0.178 R behind
    // the terminator plane. Leave a margin for LUT interpolation. If both
    // ends of this chord are deeper, every sample has zero direct sun.
    bool dark = dot(origin,sun)+max(start*cosine,end*cosine) < -0.19f;
    float2 shadowMass = 0.f;
    // More intervals through the double thickness above the limb. Bias
    // ground rays towards low altitudes so that aerosols survive at nadir.
    int steps = edge>0.f ? 6 : 14;
    for (int i=0; i<steps; ++i) {
        float x = (float(i)+0.5f)/float(steps);
        float t = edge>0.f ? x*(2.f-x) : x;
        float ds = lengthKm / float(steps) * (edge>0.f ? 2.f*(1.f-x) : 1.f);
        float3 pos = origin + ray * mix(start,end,t);
        float r = length(pos);
        float height = max(0.f,(r-1.f)*R);
        float mu = dot(pos,sun)/r;
        float2 rho = density(height)*components;
        if (dark) {
            shadowMass += ds*rho;
            continue;
        }
        float3 incoming = solarBeam(lut,mu,height);
        float3 extinction = betaR*rho.x + extinctionM*rho.y;
        float3 integral = exp(-ds*extinction);
        float3 source = betaR*rho.x*phaseR + betaM*rho.y*phaseM;
        air.light += air.transmission * incoming * source * (1.f-integral) / max(extinction,0.0000001f);
        air.transmission *= integral;
    }
    // Accumulated optical thickness gives the same attenuation as the
    // product of per-step transmissions when there is no in-scattering.
    if (dark) air.transmission = exp(-shadowMass.x*betaR-shadowMass.y*extinctionM);
    air.light *= float3(2.30f,3.10f,3.85f);
    return air;
}

kernel void cloudOptics(texture2d<float> ir [[texture(0)]],
                        texture2d<float,access::write> out [[texture(1)]],
                        constant float *bands [[buffer(0)]], constant uint &row [[buffer(1)]],
                        uint2 tileID [[thread_position_in_grid]]) {
    uint2 tid = tileID+uint2(0,row);
    constexpr sampler world(filter::linear, s_address::repeat, t_address::clamp_to_edge, mip_filter::linear);
    float2 uv = (float2(tid)+0.5f)/float2(ir.get_width(),ir.get_height());
    float y = clamp(128.f*uv.y-0.5f,0.f,126.999f);
    float base = mix(bands[uint(y)],bands[uint(y)+1],fract(y));
    float raw = ir.read(tid).r;
    float local = ir.sample(world,uv,level(1.25f)).r;
    float blur = ir.sample(world,uv,level(2.6f)).r;
    float broad = ir.sample(world,uv,level(5.f)).r;
    bool regional = bands[128] > 0.5f;
    float a = regional ? (50.f-39.f*uv.y)/90.f : abs(uv.y*2.f-1.f);
    float low = base + 0.028f + max(0.f,broad-base-0.1f)*0.18f;
    // Recover detail from the measured radiance before filtering the
    // cover pyramid. Compress cold peaks to preserve texture inside storms.
    float span = max(0.225f,0.44f-a*0.25f);
    float signal = max(0.f,(raw-low)/span);
    float core = min(0.915f*signal, 0.66f+0.17f*signal);
    float detail = (raw-local)*0.31f + (raw-blur)*0.59f + (raw-broad)*0.11f;
    float opacity = saturate(core+clamp(detail/span,-0.24f,0.17f)) *
                    (1.f-smoothstep(0.723f,0.801f,a));
    if (regional && raw>0.98f) opacity = 0.f;
    out.write(float4(opacity),tid);
}

float2 cloudUV(float3 n, float drift) {
    float2 uv = lonLat(n);
    float speed = 0.45f - 0.9f*cos(8.f*n.y);
    return uv - float2(drift*speed,0.f);
}

// Both IR sources are geographic rasters. The western Atlantic edge of
// GOES contains no-data pixels. Fade well before it, into the global mosaic.
float cloudField(texture2d<float> world, texture2d<float> regional, sampler earth,
                 float2 uv, float2 dx, float2 dy, float enabled) {
    if (enabled<0.5f) return world.sample(earth,uv,gradient2d(dx,dy)).r;
    float2 point = (uv*float2(360.f,180.f)-float2(45.f,40.f))/float2(78.f,39.f);
    float horizontal = smoothstep(0.01f,0.13f,point.x)*(1.f-smoothstep(0.76f,0.88f,point.x));
    float vertical = smoothstep(0.024f,0.104f,point.y)*(1.f-smoothstep(0.76f,0.92f,point.y));
    float weight = horizontal*vertical;
    // Trace the global and regional decks together only in the blend zone.
    if (weight <= 0.f) return world.sample(earth,uv,gradient2d(dx,dy)).r;
    float2 scale = float2(360.f/78.f,180.f/39.f);
    float detail = regional.sample(earth,point,gradient2d(dx*scale,dy*scale)).r;
    if (weight >= 1.f) return detail;
    return mix(world.sample(earth,uv,gradient2d(dx,dy)).r,detail,weight);
}

// Finest available page first. A fully blended child needs no parent reads.
// The same world gradients drive every mip choice, including at tile edges.
float4 mapLayer(uint source, float2 mercator, float2 dx, float2 dy,
                texture2d_array<float> atlas, device const uint *table, constant float4 *pages) {
    constexpr sampler tileSampler(address::clamp_to_edge,filter::linear,mip_filter::linear,max_anisotropy(4));
    int low = int(pages[0][source]);
    float4 result = 0.f;
    for (int z=int(pages[1][source]); z>=low; --z) {
        float scale = float(1u<<z);
        float2 coord = mercator*scale;
        uint2 tile = uint2(coord);
        uint index = (source*6u+uint(z-6))*256u+(tile.y&15u)*16u+(tile.x&15u);
        uint key = table[index];
        uint slice = key >> 22;
        if (!slice || (key&0x3fffffu) != ((tile.x<<11)|tile.y)) continue;
        float4 bounds = pages[1+slice];
        float2 uv = fract(coord);
        float weight = bounds.x;
        if (as_type<uint>(bounds.y) != 0xffffffffu) {
            float4 edge = float4(uv.x,1.f-uv.x,uv.y,1.f-uv.y);
            float4 adjacent = unpack_unorm4x8_to_float(as_type<uint>(bounds.y));
            float4 mask = mix(adjacent,float4(1.f),smoothstep(0.f,0.10f,edge));
            weight = min(weight,min(min(mask.x,mask.y),min(mask.z,mask.w)));
        }
        float4 sample = atlas.sample(tileSampler,uv,slice-1,gradient2d(dx*scale,dy*scale));
        float3 raw = sample.rgb;
        if (source == 1) weight *= sample.a;
        if (source == 0) {
            // A black mosaic gap (especially at sea) keeps its parent.
            weight *= smoothstep(0.024f,0.115f,max(raw.r,max(raw.g,raw.b)));
            // Polynomial sRGB EOTF for the photography in this mixed atlas.
            raw = raw*(raw*(raw*0.305306f+0.682171f)+0.012523f);
            // White-balance the summer Sentinel mosaic against Blue Marble.
            if (z>=8) raw *= float3(0.81f,1.05f,1.01f);
        }
        result += float4(raw,1.f)*weight*(1.f-result.a);
        if (result.a>=0.9999f) break;
    }
    return result;
}

// A ray's cloud and air transport is independent of the ground radiance.
// Keep transmittance and cloud depth separate for native weather and occlusion.
struct Sky {
    float4 cloud;   // premultiplied cloud light, ground visibility
    float4 air;     // scattered light, cloud opacity
    float4 path;    // RGB transmittance, normalized optical height
};

Sky skyAt(constant Frame &f, float3 ray, float b, float edge, float footprint, float3 n,
          float2 dx, float2 dy, texture2d<float> airLUT, texture2d<float> cover,
          texture2d<float> regional, texture2d<float> variation,
          texture2d<float> cloudRelief, sampler earth) {
    float3 origin = f.eye.xyz, v = -ray, sun = f.sun.xyz;
    float mu = dot(n,sun);
    float3 east = float3(n.z,0,-n.x) * rsqrt(max(0.000001f,1.f-n.y*n.y));
    float3 north = cross(n,east);
    constexpr sampler repeatNoise(filter::linear,mip_filter::linear,address::repeat);
    float cloudOpacity = 0.f;
    float cloudDepth = 0.f;
    float visibility = 1.f;
    float3 deckLight = 0.f;
    if (f.clouds.x > 0.5f && edge > -0.0062f) {
        float drift = f.clouds.z*sin(f.screen.w*0.013f)*0.0017f;
        // The ray intersects a second shell above the ground. Low stratus and
        // high tops travel different distances relative to the terrain.
        float height = 0.0026f*f.geometry.z;
        float3 top = normalize(origin + ray*(b-sqrt(max(0.f,edge+height*(2.f+height)))));
        float2 ct = cloudUV(top,drift);
        float2 cx = seamless(dfdx(ct)), cy = seamless(dfdy(ct));
        float field = cloudField(cover,regional,earth,ct,cx,cy,f.sun.w);
        float lowH = 0.00072f*f.geometry.z;
        float3 lowN = normalize(origin + ray*(b-sqrt(max(0.f,edge+lowH*(2.f+lowH)))));
        float lowDeck = cloudField(cover,regional,earth,cloudUV(lowN,drift*0.70f),cx,cy,f.sun.w);
        float column = mix(lowDeck,field,0.27f+0.61f*field);
        // Modelled IR structure is kilometre scale. Let the view through
        // the column open up progressively as the lens enters the air.
        float deck = 1.f-0.81f*smoothstep(9.f,70.f,f.clouds.w);
        if (mu>0.f && f.clouds.y>0.5f) {
            float path = sqrt(mu*mu+height*(2.f+height))-mu;
            float3 projected = normalize(n+sun*path);
            float2 st = cloudUV(projected,drift);
            float shadow = cloudField(cover,regional,earth,st,dx*1.65f,dy*1.65f,f.sun.w);
            visibility = (1.f - shadow*deck*0.86f*smoothstep(0.f,0.15f,mu));
        }
        // Permit small-scale relief only within the measured deck. Keep
        // the projection of neighbouring shadows across the clear gaps.
        if (column > 0.012f) {
            float topDay = dot(top,sun);
            float3 tangent = sun-top*topDay;
            float crest = cloudField(cover,regional,earth,cloudUV(normalize(top+tangent*0.0036f),drift),cx,cy,f.sun.w);
            float2 sunOffset = float2(dot(east,sun),-dot(north,sun))*float2(0.000075f,0.00015f);
            float granularity, ridge, slope = (field-crest)*1.10f;
            float face = 0.f, billow = 0.f;
            if (f.layers.x > 0.5f) {
                // Differences in the measured layer locate an exposed
                // edge or a high top. Inside an even, optically thick
                // deck only the long waves should be visible.
                float exposed = max(abs(field-lowDeck),abs(field-crest));
                float calm = smoothstep(0.40f,0.76f,column-1.05f*exposed);
                float activity = 1.20f-0.96f*calm;
                float2 sunStep = sunOffset * float2(rsqrt(max(0.08f,1.f-n.y*n.y)),1.f);
                // Large banks roll across the shell. A much shorter
                // field puts separate clusters of tops along their edges.
                float2x2 banks = float2x2(float2(74,31),float2(-22,46));
                float2 uv = banks*ct + float2(field-crest,column)*0.019f;
                auto grad = gradient2d(banks*cx,banks*cy);
                float height = cloudRelief.sample(repeatNoise,uv,grad).r - 0.5f;
                float sunward = cloudRelief.sample(repeatNoise,uv+banks*sunStep*0.42f,grad).r-0.5f;
                float2x2 heads = float2x2(float2(365,-163),float2(106,183));
                float2 cell = heads*ct + float2(height,field)*0.016f;
                auto spread = gradient2d(heads*cx,heads*cy);
                float tuft = cloudRelief.sample(repeatNoise,cell,spread).r-0.5f;
                float litSide = cloudRelief.sample(repeatNoise,cell+heads*sunStep*0.085f,spread).r-0.5f;
                float growth = saturate(0.87f+0.97f*height+1.06f*(field-crest));
                ridge = activity*tuft*growth;
                face = activity*(0.70f*(height-sunward)+1.12f*growth*(tuft-litSide));
                if (f.clouds.w>13.f) {
                    float2x2 wisps = float2x2(float2(1121,567),float2(-304,621));
                    auto spreadNear = gradient2d(wisps*cx,wisps*cy);
                    float tip = cloudRelief.sample(repeatNoise,wisps*ct,spreadNear).r-0.5f;
                    float close = smoothstep(13.f,48.f,f.clouds.w);
                    ridge += 0.84f*activity*growth*close*tip;
                }
                billow = height*activity + ridge;
                granularity = (0.27f+0.64f*activity)*height + 1.20f*ridge;
                slope += face*1.04f;
            } else {
                float2x2 streaks = float2x2(float2(13,10),float2(-3,17));
                float fine = variation.sample(repeatNoise,streaks*ct,
                    gradient2d(streaks*cx,streaks*cy)).r-0.5f;
                float2x2 cells = float2x2(float2(77,-44),float2(22,38));
                auto cellGrad = gradient2d(cells*cx,cells*cy);
                ridge = variation.sample(repeatNoise,cells*ct,cellGrad).r-0.5f;
                float lee = variation.sample(repeatNoise,cells*(ct+sunOffset),cellGrad).r-0.5f;
                granularity = 0.61f*fine + 0.97f*ridge;
                slope += (ridge-lee)*0.37f;
            }
            float broken = column+granularity*min(0.56f,1.77f*column)*(1.f-0.21f*column);
            float alpha = smoothstep(0.030f,1.015f,broken)*0.97f*deck;
            float loft = clamp(slope,-0.43f,0.46f)*f.geometry.w;
            float extinction = clamp(0.63f + 0.14f*field + 0.51f*loft +
                                     0.33f*granularity + (0.23f-0.10f*f.layers.x)*ridge,0.22f,1.25f);
            // The last direct sunlight at 4–13 km reaches only 2–4 degrees
            // beyond the surface terminator. The curved LUT handles occlusion.
            float softSky = smoothstep(-0.101f,0.080f,topDay);
            float3 beam = solarBeam(airLUT,topDay,4.f+9.f*field);
            float3 cloudLight = float3(0.007f,0.013f,0.030f) + float3(0.064f,0.096f,0.156f)*softSky;
            cloudLight += beam * max(0.f,0.086f+0.85f*saturate(topDay)+0.32f*loft);
            float crestSun = exp(-1050.f*(topDay+0.016f)*(topDay+0.016f));
            cloudLight += float3(0.17f,0.090f,0.030f)*crestSun*
                          (0.11f*field*f.geometry.w + max(loft,0.f));
            // The cloud tops see a longer sunset than the water below.
            // Use local solar elevation and the illuminated fraction of
            // the column. Keep the falloff continuous on both sides.
            if (f.layers.y*f.surface.w > 0.f) {
                float twilight = smoothstep(-0.12f,-0.026f,topDay)*
                                 (1.f-smoothstep(0.018f,0.17f,topDay));
                float skyView = 1.f-saturate(dot(top,v));
                float litCrest = saturate(0.39f+0.38f*field+0.76f*loft);
                float3 tint = mix(float3(0.058f,0.021f,0.012f),float3(0.103f,0.072f,0.036f),
                                  smoothstep(-0.065f,0.09f,topDay));
                cloudLight += tint*twilight*litCrest*(0.74f+0.63f*skyView);
            }
            cloudLight *= extinction;
            if (f.layers.x > 0.5f) {
                // An occluded valley sees more diffuse skylight than
                // direct warm sun. Preserve a readable blue-grey floor.
                float leeSide = smoothstep(0.03f,0.45f,-face-0.26f*billow);
                float shade = leeSide*softSky*f.geometry.w;
                cloudLight *= 1.f-float3(0.29f,0.21f,0.12f)*shade;
                cloudLight += float3(0.005f,0.010f,0.021f)*shade;
            }
            deckLight = cloudLight * alpha;
            visibility *= 1.f-alpha;
            cloudOpacity = alpha;
            // Effective optical surface between terrain and the high IR deck.
            // Broken cloud lets more of the base show through than dense cloud.
            cloudDepth = alpha * mix(lowH,height,field);
        }
    }
    float3 inscattering = 0.f, attenuation = 1.f;
    if (f.surface.w>0.5f) {
        Air air = scatter(ray,sun,origin,b,edge,airLUT,f.optics.xy);
        float viewCos = saturate(dot(n,v));
        float limb = 1.f - smoothstep(0.f,0.34f,viewCos);
        float haze = mix(0.43f,1.18f,limb);
        if (edge>0.f && f.optics.z<0.5f) {
            air.light = 0.f;
            air.transmission = 1.f;
        }
        float dayEdge = smoothstep(-0.124f,0.156f,mu);
        attenuation = air.transmission;
        float3 scatterLight = air.light*haze;
        // Forward scattering is visible looking along the grazing solar
        // path. Across the disc use the integrated air column alone.
        float forwardSun = smoothstep(0.29f,0.96f,dot(ray,sun));
        float twilight = exp(-480.f*(mu+0.038f)*(mu+0.038f));
        float depthWeight = 1.f-air.transmission.g;
        float3 duskLight = twilight*forwardSun*depthWeight*depthWeight
                           *float3(0.132f,0.067f,0.024f);
        // At low angles the long path through the lower atmosphere
        // reddens diffuse light. Retain the cool layer above it. Both
        // terms vanish at the tangent and on the unlit side.
        if (mu > -0.17f && mu < 0.18f && viewCos < 0.72f) {
            float layer = smoothstep(0.016f,0.14f,viewCos)*
                          (1.f-smoothstep(0.26f,0.72f,viewCos));
            float afterglow = smoothstep(-0.17f,-0.040f,mu)*(1.f-smoothstep(0.025f,0.18f,mu));
            duskLight += f.layers.y*layer*afterglow*depthWeight*float3(0.035f,0.019f,0.021f);
            float approach = smoothstep(1.2f,3.5f,f.clouds.w);
            float highSun = smoothstep(-0.06f,0.09f,mu)*(1.f-smoothstep(0.11f,0.18f,mu));
            float3 mist = mix(float3(0.063f,0.060f,0.100f),float3(0.21f,0.19f,0.21f),cloudOpacity);
            duskLight += f.layers.y*approach*layer*highSun*depthWeight*mist;
            float sunset = smoothstep(-0.17f,-0.035f,mu)*(1.f-smoothstep(-0.016f,0.102f,mu));
            float beam = smoothstep(0.39f,0.91f,dot(ray,sun))*approach;
            float3 tint = mix(float3(0.076f,0.028f,0.004f),float3(0.099f,0.051f,0.017f),
                              smoothstep(-0.08f,0.052f,mu));
            float grazing = layer*(1.f-smoothstep(0.21f,0.401f,viewCos));
            // At the sunlit edge, blend the reddened light up through
            // a brighter, less saturated band of forward scattering.
            float peak = (viewCos-0.068f)*15.f;
            float silver = exp(-peak*peak)*smoothstep(0.f,0.049f,viewCos)*highSun;
            float3 low = grazing*tint*sunset*(1.f-0.73f*cloudOpacity);
            duskLight += f.layers.z*beam*saturate(depthWeight*2.85f)*
                         (low+silver*float3(0.225f,0.215f,0.188f));
        }
        inscattering += scatterLight + duskLight +
                 (1.f-air.transmission)*float3(0.005f,0.009f,0.021f);
        // Compress the angular thickness of this high-altitude fringe as the
        // camera moves closer. It compensates for subpixel air at orbital scale.
        float tangent = smoothstep(0.f,0.14f,b);
        float upper = tangent*exp(-abs(edge)*89.f)*smoothstep(-0.032f,-0.016f,edge);
        inscattering += f.weather.w * upper * dayEdge * float3(0.015f,0.095f,0.255f);
        // A dim nightglow layer along rays tangent to the upper atmosphere.
        // edge = 1 - (impact parameter / R)^2. The shallow shoulder fills the
        // gap down to the surface. Filter the line over the pixel footprint.
        if (edge < 0.045f && dayEdge < 1.f) {
            float shell = (edge+0.0095f)/max(0.0029f,0.83f*footprint);
            float column = smoothstep(-0.022f,-0.010f,edge)*(1.f-smoothstep(0.f,0.045f,edge));
            float3 glow = float3(0.0025f,0.0065f,0.0125f) +
                          float3(0.012f,0.035f,0.047f)*exp(-shell*shell);
            inscattering += f.weather.w*tangent*(1.f-dayEdge)*column*glow;
        }
    }
    return {float4(deckLight,visibility), float4(inscattering,cloudOpacity),
            float4(attenuation,cloudDepth*(1.f/0.0026f))};
}

struct Ground {
    float3 color;
    float3 albedo;
    float emission;
};

Ground shadeGround(constant Frame &f, float3 n, float3 v, float edge, float footprint,
                   float2 uv, float2 dx, float2 dy, texture2d<float> day,
                   texture2d<float> relief, texture2d<float> depth, texture2d<float> night,
                   texture2d<float> airLUT, texture2d<float> variation,
                   array<texture2d<float>,6> pages, texture2d_array<float> atlas,
                   device const uint *table, constant float4 *atlasPages,
                   constant float4 *tiles, sampler earth) {
    float3 sun = f.sun.xyz;
    float mu = dot(n,sun);
    auto grad = gradient2d(dx,dy);
    constexpr sampler repeatNoise(filter::linear,mip_filter::linear,address::repeat);
    float3 base = day.sample(earth,uv,grad).rgb;
    float2 sharpLight = float2(0);
    if (f.clouds.w > 1.10f && tiles[0].z+tiles[1].z+tiles[2].z+tiles[3].z+
        tiles[4].z+tiles[5].z>0.f) {
        float2 grid = float2(12.f,6.f);
        float2 coord = min(uv*grid,grid-0.0001f);
        float2 index = floor(coord);
        // JPEG pages have eight duplicate pixels around their 1024px core.
        // Use derivatives of world UV so tile boundaries do not select a coarse mip.
        float2 px = (fract(coord)*1024.f+8.f)/1040.f;
        float2 scale = grid*(1024.f/1040.f);
        for (int i=0; i<6; ++i) {
            if (all(tiles[i].xy==index)) {
                float4 sharp = pages[i].sample(earth,px,gradient2d(dx*scale,dy*scale));
                float2 xy = fract(coord);
                float4 border = float4(xy.x,1.f-xy.x,xy.y,1.f-xy.y);
                float4 edges = mix(tiles[6+i],float4(1.f),smoothstep(0.f,0.055f,border));
                float nearEdge = min(min(edges.x,edges.y),min(edges.z,edges.w));
                float2 offset = abs(coord-float2(f.right.w,f.up.w));
                offset.x = min(offset.x,12.f-offset.x);
                float focus = 1.f-smoothstep(0.61f,1.05f,length(offset));
                float weight = min(tiles[i].z,nearEdge)*focus*smoothstep(1.1f,2.25f,f.clouds.w);
                // Recover local contrast between the resident mosaic and the streamed
                // page. Work on linear luminance and reject high-contrast coastlines.
                constexpr float3 Y = float3(0.2126f,0.7152f,0.0722f);
                float high = dot(sharp.rgb,Y), low = dot(base,Y);
                float detail = (high-low)/(high+low+0.055f);
                float boost = clamp(0.74f*detail,-0.135f,0.15f)*(1.f-smoothstep(0.18f,0.48f,abs(detail)));
                base = mix(base,sharp.rgb*(1.f+boost),weight);
                sharpLight = float2(sharp.a,weight);
            }
        }
    }
    float3 packed = relief.sample(earth,uv,grad).rgb;
    float detailLand = 0.f;
    float4 remoteLight = 0.f;
    float atlasBlend = atlasPages[0].w*(1.f-smoothstep(0.994f,0.9962f,abs(n.y)));
    if (atlasBlend > 0.f && edge > 0.f) {
        float2 merc = float2(fract(uv.x),0.5f-atanh(n.y)/(2.f*M_PI_F));
        float2 stretch = float2(1.f,0.5f*rsqrt(1.f-n.y*n.y));
        float2 mx = dx*stretch, my = dy*stretch;
        float4 surface = mapLayer(0,merc,mx,my,atlas,table,atlasPages)*atlasBlend;
        float4 ground = mapLayer(1,merc,mx,my,atlas,table,atlasPages)*atlasBlend;
        if (mu < 0.f && f.surface.z > 0.5f) {
            remoteLight = mapLayer(2,merc,mx,my,atlas,table,atlasPages)*atlasBlend;
        }
        base = base*(1.f-surface.a) + surface.rgb;
        packed = packed*(1.f-ground.a) + ground.rgb;
        detailLand = ground.a;
    }
    float seabed = depth.sample(earth,uv,grad).r;
    // Some of the original monthly mosaic has black water along coasts.
    float signal = max(base.r,base.g);
    float shore = smoothstep(0.f,0.28f,packed.b);
    float darkWater = 1.f - smoothstep(0.004f,0.013f+0.015f*shore,signal);
    float sea = max(darkWater*(1.f-detailLand), smoothstep(0.12f,0.88f,packed.b));
    float3 east = float3(n.z,0,-n.x) * rsqrt(max(0.000001f,1.f-n.y*n.y));
    float3 north = cross(n,east);
    // Let the finer albedo take over when the relief map reaches its limit.
    float strength = mix(0.25f,0.83f,smoothstep(0.05f,0.57f,mu));
    strength *= 1.f-0.43f*smoothstep(1.8f,5.4f,f.clouds.w);
    strength = mix(strength,1.7f*mix(0.60f,1.f,smoothstep(0.f,0.4f,mu)),detailLand);
    float2 slope = (packed.rg-0.5f-detailLand*(0.5f/255.f))*strength;
    float3 normal = normalize(n + (slope.x*east+slope.y*north)*f.surface.x*(1.f-sea));
    float3 land = powr(base, float3(0.86f)) * float3(1.19f,1.04f,1.13f);
    land = mix(land, float3(dot(land, float3(0.23f,0.68f,0.09f))),0.15f);
    float shelf = smoothstep(0.87f,1.f,seabed);
    float shoal = smoothstep(0.97f,1.f,seabed) * (1.f-smoothstep(0.30f,0.75f,abs(n.y)));
    float3 ocean = float3(0.008f,0.019f,0.039f) + float3(0.003f,0.011f,0.017f)*seabed;
    ocean += float3(0.001f,0.016f,0.015f)*shelf + float3(0.001f,0.020f,0.012f)*shoal;
    // Avoid baking historical waves, haze and glint into the water.
    // Keep water in the bathymetric model as these levels come in.
    float waterDetail = atlasBlend*smoothstep(5.f,10.f,f.clouds.w);
    ocean += min(float3(0.04f,0.14f,0.18f),base)*(0.47f*(1.f-waterDetail));
    ocean += waterDetail*float3(0.f,0.006f,0.008f)*shelf;
    // A dark mixed texel at the shoreline already includes the black
    // background of the mosaic. Restore the missing water contribution.
    float mixed = (1.f-smoothstep(0.007f,0.035f,signal))*(0.41f+0.59f*shore);
    float3 albedo = mix(max(land,ocean*mixed),ocean,sea);
    float3 solar = mix(float3(1.13f,0.56f,0.26f),float3(1.f,0.99f,0.96f),smoothstep(-0.02f,0.25f,mu));
    if (f.surface.w>0.5f) solar = solarBeam(airLUT,mu,0.f)*1.12f;
    float lit = smoothstep(-0.052f,0.042f,mu);
    float diffuse = max(0.f,dot(normal,sun)) * smoothstep(-0.03f,0.06f,mu);
    float3 color = albedo*(solar*(diffuse+0.06f*lit)+float3(0.005f,0.009f,0.024f));
    float emission = 0.f;
    if (f.surface.y > 0.5f && sea > 0.f && lit > 0.f && edge > 0.f) {
        float2 windScale = float2(3,2);
        float squall = variation.sample(repeatNoise,uv*windScale,gradient2d(windScale*dx,windScale*dy)).r;
        float2 waveScale = float2(17.f,9.f);
        float wave = variation.sample(repeatNoise,uv*waveScale,gradient2d(dx*waveScale,dy*waveScale)).r;
        float alpha = 0.108f + 0.042f*squall + 0.022f*wave + min(0.08f,footprint);
        float angle = 1.12f+0.32f*sin(n.y*6.f)+0.27f*squall;
        float3 axis = east*cos(angle)+north*sin(angle);
        if (abs(n.y)>0.99998f) axis = float3(1.f,0.f,0.f);
        float3 glint = waterBRDF(n,v,sun,alpha,f.weather.z,axis)*solar*sea*lit;
        // Beyond the tangent the air column fills the pixel. Limit water
        // highlights to resolved surface so they cannot bloom through sky.
        glint *= smoothstep(0.f,max(2.f*footprint,0.004f),edge);
        emission = 0.66f*smoothstep(0.06f,0.46f,glint.r)*smoothstep(0.f,0.022f,edge);
        color += glint;
    }
    // Ramp up after geometric sunset, reaching full strength at civil dusk.
    float dusk = 1.f - smoothstep(-0.105f,-0.008f,mu);
    if (f.surface.z > 0.5f && dusk > 0.f) {
        float energy = mix(night.sample(earth,uv,grad).r,sharpLight.x,sharpLight.y);
        // Black Marble includes a blue cartographic background. Recover
        // warm light, retaining only a little of its cool white core.
        float measured = saturate(1.12f*remoteLight.r-0.29f*remoteLight.b+0.14f*remoteLight.g);
        energy = saturate(energy*(1.f-remoteLight.a)+measured);
        // Preserve the light network at orbit. As its individual sources
        // resolve, admit only the brightest cores into the shared bloom pass.
        float close = smoothstep(1.35f,5.35f,f.clouds.w);
        float resolved = energy*mix(1.f,0.23f+0.24f*energy*energy,close);
        float3 tungsten = mix(float3(1.f,0.41f,0.12f),float3(1.f,0.64f,0.32f),energy*energy*(1.f-0.18f*close));
        // VIIRS cannot locate individual streets. Resolve the broad glow
        // into a stable texture of illuminated blocks, following local land
        // reflectance. The measured radiance controls the envelope.
        float metro = smoothstep(7.f,32.f,f.clouds.w);
        if (metro>0.f) {
            float2 district = float2(174,87);
            float variationLight = variation.sample(repeatNoise,uv*district,
                gradient2d(dx*district,dy*district)).r;
            float reflectance = dot(base,float3(0.29f,0.57f,0.14f));
            float core = smoothstep(0.040f,0.278f,reflectance);
            float blocks = (0.028f+1.11f*core*core) * (0.20f+1.62f*variationLight);
            // Isolated beaches and snow are highly reflective by day. Keep
            // bright, low-texture ground from outshining dense urban cores.
            blocks *= 1.f-0.82f*smoothstep(0.39f,0.61f,reflectance);
            // On a first offline visit the coarser bundled day map can miss
            // a whole neighbourhood. Keep the VIIRS network intelligible.
            float fallback = 0.23f+0.72f*variationLight*variationLight;
            float signal = mix(fallback,blocks*(1.f-sea),min(detailLand,remoteLight.a));
            resolved *= mix(1.f,signal,metro);
            energy *= mix(1.f,min(1.f,signal),metro);
            tungsten *= mix(float3(1.f),float3(0.98f,1.12f,1.32f),core*metro);
        }
        color += 1.54f*tungsten*resolved*dusk;
        float threshold = 0.41f*close;
        emission += max(0.f,energy-threshold)*dusk*mix(2.35f,0.40f,close);
    }
    return {color,albedo,emission};
}

// Once the two layers share a grid, one pass shades both along the same
// ray. Preserve the optical path for native weather and depth. Only a
// fractional ground mix needs the separate deck as well as the lit land.
constant bool distantGround [[function_constant(1)]];
constant bool separateDeck [[function_constant(2)]];

struct SkyTargets {
    half4 light [[color(0)]];
    half4 air [[color(1)]];
    half4 path [[color(2)]];
    half4 deck [[color(3), function_constant(separateDeck)]];
};

fragment SkyTargets skyPass(float4 pixel [[position]], constant Frame &f [[buffer(0)]],
                            texture2d<float> day [[texture(0)]],
                            texture2d<float> relief [[texture(1)]],
                            texture2d<float> depth [[texture(2)]],
                            texture2d<float> night [[texture(3)]],
                            texture2d<float> lut [[texture(4)]],
                            texture2d<float> cover [[texture(5)]],
                            texture2d<float> variation [[texture(6)]],
                            array<texture2d<float>,6> pages [[texture(8)]],
                            texture2d<float> regional [[texture(14)]],
                            texture2d<float> cloudRelief [[texture(20)]],
                            texture2d_array<float> atlas [[texture(15)]],
                            device const uint *table [[buffer(3)]],
                            constant float4 *atlasPages [[buffer(4)]],
                            constant float4 *tiles [[buffer(1)]],
                            sampler earth [[sampler(0)]]) {
    float2 p = (pixel.xy*f.screen.xy/f.quality.xy - f.geometry.xy)/f.screen.z;
    float3 origin = f.eye.xyz;
    float3 ray = normalize(f.forward.xyz + f.right.xyz*p.x - f.up.xyz*p.y);
    float b = -dot(origin,ray);
    float edge = 1.f-dot(origin,origin)+max(b,0.f)*max(b,0.f);
    float footprint = max(fwidth(edge),0.000001f);
    SkyTargets out;
    if (edge < -max(footprint,0.032f*f.surface.w)) {
        out.light = half4(0,0,0,distantGround ? 0 : 1);
        out.air = half4(0);
        out.path = half4(1,1,1,0);
        if (separateDeck) out.deck = half4(0,0,0,1);
        return out;
    }
    float3 n = normalize(origin + ray*max(0.f,b-sqrt(max(edge,0.f))));
    float2 uv = lonLat(n);
    float2 dx = seamless(dfdx(uv)), dy = seamless(dfdy(uv));
    Sky sky = skyAt(f,ray,b,edge,footprint,n,dx,dy,lut,cover,regional,variation,cloudRelief,earth);
    out.air = half4(sky.air);
    out.path = half4(sky.path);
    if (separateDeck) out.deck = half4(sky.cloud);
    if (distantGround) {
        Ground ground = shadeGround(f,n,-ray,edge,footprint,uv,dx,dy,day,relief,depth,night,
                                    lut,variation,pages,atlas,table,atlasPages,tiles,earth);
        float3 light = ground.color*sky.cloud.a + sky.cloud.rgb;
        float dayEdge = smoothstep(-0.124f,0.156f,dot(n,f.sun.xyz));
        light += ground.albedo*(0.006f*dayEdge*f.surface.w);
        out.light = half4(half3(light),half(ground.emission*(1.f-sky.air.a)));
    } else {
        out.light = half4(sky.cloud);
    }
    return out;
}

constexpr sampler screenSampler(filter::linear, address::clamp_to_edge);

// Five bilinear taps retain a cubic centre and the four side lobes. Omit
// the tiny corner products and renormalize. Keep light and emission in linear HDR.
// The moving viewport occupies the upper left of a persistent target.
// Keep every bilinear footprint inside its written rectangle, including
// the outer reconstruction lobes and pixels next to the bottom edge.
float2 gridCoord(float2 p, float2 size, float2 texel) {
    return clamp(p,0.5f,size-0.5f)*texel;
}

float4 reconstructLight(texture2d<float> image, float2 uv, float2 size) {
    float2 pixel = uv*size-0.5f;
    float2 t = fract(pixel), base = floor(pixel)+0.5f;
    float2 side = -0.35f*t*(1.f-t);
    float2 neg = side*(1.f-t), pos = side*t, mid = 1.f-side;
    float2 texel = 1.f/float2(image.get_width(),image.get_height());
    float2 centre = gridCoord(base+t*(0.35f+t*(2.3f-1.65f*t))/mid,size,texel);
    float2 lower = gridCoord(base-1.f,size,texel);
    float2 upper = gridCoord(base+2.f,size,texel);
    float4 sum = image.sample(screenSampler,centre)*mid.x*mid.y;
    sum += image.sample(screenSampler,float2(lower.x,centre.y))*neg.x*mid.y;
    sum += image.sample(screenSampler,float2(upper.x,centre.y))*pos.x*mid.y;
    sum += image.sample(screenSampler,float2(centre.x,lower.y))*neg.y*mid.x;
    sum += image.sample(screenSampler,float2(centre.x,upper.y))*pos.y*mid.x;
    sum /= 1.f-side.x*side.y;
    return max(0.f,sum);
}

// Both paths use the same perspective and a 0.001 Earth-radius near plane.
constant bool withGeometry [[function_constant(0)]];
// While the game animates over a distant globe, finish lighting on the
// smaller grid once. Depth, scores and local weather stay full size.
constant bool prepareScenery [[function_constant(3)]];
constant float clipNear = 0.001f;

struct PlanetOutput {
    half4 radiance [[color(0)]];
    float depth [[depth(any), function_constant(withGeometry)]];
    half4 height [[color(1), function_constant(prepareScenery)]];
};

fragment PlanetOutput planet(float4 pixel [[position]], constant Frame &f [[buffer(0)]],
                      texture2d<float> day [[texture(0)]],
                      texture2d<float> relief [[texture(1)]],
                      texture2d<float> depth [[texture(2)]],
                      texture2d<float> night [[texture(3)]],
                      texture2d<float> airLUT [[texture(4)]],
                      texture2d<float> cover [[texture(5)]],
                      texture2d<float> variation [[texture(6)]],
                      texture2d<float> radar [[texture(7)]],
                      array<texture2d<float>,6> pages [[texture(8)]],
                      texture2d<float> regional [[texture(14)]],
                      texture2d_array<float> atlas [[texture(15)]],
                      texture2d<float> lightBuffer [[texture(16)]],
                      texture2d<float> airBuffer [[texture(17)]],
                      texture2d<float> pathBuffer [[texture(18)]],
                      texture2d<float> deckBuffer [[texture(19)]],
                      texture2d<float> cloudRelief [[texture(20)]],
                      device const uint *table [[buffer(3)]],
                      constant float4 *atlasPages [[buffer(4)]],
                      constant float4 *tiles [[buffer(1)]],
                      sampler earth [[sampler(0)]]) {
    float2 screen = prepareScenery ? pixel.xy*f.screen.xy/f.quality.xy : pixel.xy;
    float2 p = (screen - f.geometry.xy) / f.screen.z;
    float3 origin = f.eye.xyz;
    float3 ray = normalize(f.forward.xyz + f.right.xyz*p.x - f.up.xyz*p.y);
    float b = -dot(origin,ray);
    float edge = 1.f - dot(origin,origin) + max(b,0.f)*max(b,0.f);
    float footprint = max(fwidth(edge), 0.000001f);
    PlanetOutput result;
    if (withGeometry) result.depth = 1.f;
    if (prepareScenery) result.height = half4(0);
    if (edge < -max(footprint, 0.032f*f.surface.w)) {
        result.radiance = half4(0,0,0,-1);
        return result;
    }

    float3 n = normalize(origin + ray*max(0.f,b-sqrt(max(edge,0.f))));
    float3 v = -ray;
    float3 sun = f.sun.xyz;
    float mu = dot(n,sun);
    float2 uv = lonLat(n);
    float2 dx = seamless(dfdx(uv)), dy = seamless(dfdy(uv));
    // A native band of analytic rays on both sides of the limb prevents
    // the reduced images from bleeding through the silhouette.
    float field = smoothstep(1.6f,3.25f,abs(edge)/footprint);
    float blend = prepareScenery ? 0.f : f.quality.z*field;
    float distant = prepareScenery ? 0.f : f.quality.w*field;
    float2 point = pixel.xy/f.screen.xy;
    Sky sky = {float4(0.f),float4(0.f),float4(0.f)};
    if (blend<1.f) {
        sky = skyAt(f,ray,b,edge,footprint,n,dx,dy,airLUT,cover,regional,variation,cloudRelief,earth);
    }
    if (blend>0.f) {
        if (f.quality.w<1.f) {
            float4 deck = f.quality.w>0.f ? reconstructLight(deckBuffer,point,f.quality.xy)
                                         : reconstructLight(lightBuffer,point,f.quality.xy);
            deck.a = saturate(deck.a);
            // The reduced ground already contains its own cloud light.
            // Normalize the remaining contribution so the analytic rim
            // reaches its steady value before the extra deck is released.
            float weight = blend*(1.f-f.quality.w)/max(1.f-distant,1e-6f);
            sky.cloud = mix(sky.cloud,deck,weight);
        }
        float2 texel = 1.f/float2(airBuffer.get_width(),airBuffer.get_height());
        float2 sampleAt = gridCoord(point*f.quality.xy,f.quality.xy,texel);
        sky.air = mix(sky.air,airBuffer.sample(screenSampler,sampleAt),blend);
        sky.path = mix(sky.path,pathBuffer.sample(screenSampler,sampleAt),blend);
    }
    float cloudOpacity = sky.air.a;
    float cloudDepth = sky.path.a*0.0026f;
    float3 color = 0.f, albedo = 0.f;
    float emission = 0.f;
    if (distant<1.f) {
        Ground ground = shadeGround(f,n,v,edge,footprint,uv,dx,dy,day,relief,depth,night,
                                    airLUT,variation,pages,atlas,table,atlasPages,tiles,earth);
        color = ground.color*sky.cloud.a + sky.cloud.rgb;
        emission = ground.emission*(1.f-cloudOpacity);
        albedo = ground.albedo*(1.f-distant);
    }
    if (distant>0.f) {
        float4 light = all(f.quality.xy == f.screen.xy)
            ? lightBuffer.read(uint2(pixel.xy)) : reconstructLight(lightBuffer,point,f.quality.xy);
        color = mix(color,light.rgb,distant);
        emission = mix(emission,light.a,distant);
    }
    float lit = smoothstep(-0.052f,0.042f,mu);
    float3 litPoint = n;
    if (f.clouds.x > 0.5f && edge > -0.0062f) {
        float height = 0.0026f*f.geometry.z;
        litPoint = normalize(origin + ray*(b-sqrt(max(0.f,edge+height*(2.f+height)))));
    }
    // Reproject from geographic CRS:84 to the emitting column. Filtering
    // happens on the reflectivity scalar, never on the original map colors.
    if (f.weather.x > 0.5f) {
        float2 point = lonLat(litPoint);
        float2 xy = (point*float2(360,180)-float2(50,35))/float2(70,35);
        if (all(xy>0.f) && all(xy<1.f)) {
            constexpr sampler r(filter::linear,mip_filter::linear,address::clamp_to_zero);
            float intensity = radar.sample(r,xy,gradient2d(dx*5.14f,dy*5.14f)).r;
            float surround = radar.sample(r,xy,gradient2d(dx*13.f,dy*13.f)).r;
            // Shade the echo inside the cloud. Keep light and texture from
            // this column, with softer attenuation at the edges of a return.
            float signal = 0.80f*intensity + 0.20f*surround;
            float3 tint = mix(float3(0.016f,0.090f,0.53f),float3(0.008f,0.56f,0.64f),
                              smoothstep(0.225f,0.65f,signal));
            tint = mix(tint,float3(1.06f,0.45f,0.055f),smoothstep(0.66f,0.91f,signal));
            float inAir = 0.67f+0.33f*cloudOpacity;
            float magnification = smoothstep(1.12f,3.1f,f.clouds.w);
            float strength = smoothstep(0.032f,mix(0.355f,0.52f,magnification),signal)*inAir;
            float luminance = dot(color,float3(0.21f,0.72f,0.07f));
            float scatter = 0.31f + 0.18f*lit + 0.48f*saturate(luminance);
            float3 returns = tint*scatter*(0.64f+0.70f*signal) + color*0.11f;
            color = mix(color,returns,strength);
        }
    }
    if (f.weather.y>0.5f && f.flash.w>0.f) {
        float3 delta = litPoint-f.flash.xyz;
        // A local storm is a miniature like the bars. Scale its spill
        // to the same tangent patch as the point of impact.
        float r2 = dot(delta,delta);
        if (f.layers.w>0.f) r2 *= 0.00165f/(f.layers.w*f.layers.w);
        float corona = exp(-r2*1800.f) * (0.12f+1.6f*cloudOpacity);
        float bolt = exp(-r2*38000.f);
        emission += f.flash.w*(corona+4.f*bolt);
        color += f.flash.w * float3(0.59f,0.71f,1.f) * (corona + 4.f*bolt);
    }
    float dayEdge = smoothstep(-0.124f,0.156f,mu);
    float3 ambient = (float3(0.002f,0.004f,0.009f) + albedo*0.006f*dayEdge)*f.surface.w;
    color = (color+ambient)*sky.path.rgb*saturate(edge/footprint+0.5f) + sky.air.rgb;
    if (withGeometry) {
        // Scores share a ground datum. In the side view optically thick
        // cloud cover would otherwise swallow the entire shorter score.
        float shell = cloudDepth*(1.f-f.comparison.x);
        float hit = edge + shell*(2.f+shell);
        float z = (b-sqrt(max(hit,0.f)))*dot(ray,f.forward.xyz);
        if (hit >= 0.f) result.depth = 1.f-clipNear/max(z,clipNear);
    }
    if (prepareScenery) result.height = half4(half(sky.path.a),0.h,0.h,0.h);
    result.radiance = half4(half3(color),half(emission));
    return result;
}

// Recompute the exact horizon and spherical depth under every tower.
// The cloud shell's altitude is the same value as the normal path map.
struct Scenery {
    half4 color [[color(0)]];
    float depth [[depth(any), function_constant(withGeometry)]];
};

fragment Scenery scenery(float4 pixel [[position]], constant Frame &f [[buffer(0)]],
                         texture2d<half> image [[texture(0)]],
                         texture2d<half> height [[texture(1)]]) {
    float2 texel = 1.f/float2(image.get_width(),image.get_height());
    float2 at = gridCoord(pixel.xy*f.quality.xy/f.screen.xy,f.quality.xy,texel);
    Scenery result;
    result.color = image.sample(screenSampler,at);
    if (withGeometry) {
        float2 p = (pixel.xy-f.geometry.xy)/f.screen.z;
        float3 ray = normalize(f.forward.xyz+p.x*f.right.xyz-p.y*f.up.xyz);
        float b = -dot(f.eye.xyz,ray);
        float shell = float(height.sample(screenSampler,at).r)*0.0026f*(1.f-f.comparison.x);
        float hit = 1.f-dot(f.eye.xyz,f.eye.xyz)+max(b,0.f)*max(b,0.f)+shell*(2.f+shell);
        float z = (b-sqrt(max(hit,0.f)))*dot(ray,f.forward.xyz);
        result.depth = hit>=0.f ? 1.f-clipNear/max(z,clipNear) : 1.f;
    }
    return result;
}

// Both bloom and tone mapping must stay inside the same written area.
// Never let bilinear filtering pick up last frame's larger viewport.
float2 hdrUV(float2 uv, constant Frame &f) {
    float2 size = f.comparison.yz;
    return size.x > 0.f ? gridCoord(uv*size,size,1.f/f.screen.xy) : uv;
}

float3 bright(texture2d<float> source, float2 uv, constant Frame &f) {
    float4 value = source.sample(screenSampler,hdrUV(uv,f));
    return value.rgb*saturate(value.a*1.5f);
}

fragment half4 extractBloom(float4 pixel [[position]], constant Frame &f [[buffer(0)]],
                            texture2d<float> hdr [[texture(0)]]) {
    float2 uv = pixel.xy / ceil(f.screen.xy*0.25f);
    float2 d = 1.f/f.screen.xy;
    float3 c = bright(hdr,uv+d,f) + bright(hdr,uv-d,f) +
               bright(hdr,uv+float2(d.x,-d.y),f) + bright(hdr,uv+float2(-d.x,d.y),f);
    return half4(half3(c*0.25f),1.h);
}

// Separable blur, pairing taps with bilinear filtering at quarter resolution.
half4 blur(texture2d<half> image, float2 pixel, float2 axis) {
    float2 wh = float2(image.get_width(),image.get_height());
    float2 uv = pixel/wh, d = axis/wh;
    half4 c = image.sample(screenSampler,uv) * 0.227027h;
    c += (image.sample(screenSampler,uv+1.384615f*d) +
          image.sample(screenSampler,uv-1.384615f*d)) * 0.316216h;
    c += (image.sample(screenSampler,uv+3.230769f*d) +
          image.sample(screenSampler,uv-3.230769f*d)) * 0.070270h;
    return c;
}

fragment half4 bloomX(float4 p [[position]], texture2d<half> t [[texture(0)]],
                      constant Frame &f [[buffer(0)]]) {
    return blur(t,p.xy,float2(f.forward.w,0));
}

fragment half4 bloomY(float4 p [[position]], texture2d<half> t [[texture(0)]],
                      constant Frame &f [[buffer(0)]]) {
    return blur(t,p.xy,float2(0,f.forward.w));
}

float3 randomCell(float2 cell) {
    uint seed = as_type<uint>(int(cell.x))*198491317u ^ as_type<uint>(int(cell.y))*6542989u ^ 98451239u;
    seed = (seed ^ seed>>16)*0x7feb352du;
    seed = (seed ^ seed>>15)*0x846ca68bu;
    seed ^= seed>>16;
    return float3(seed & 1023u, (seed>>10)&1023u, (seed>>20)&1023u)/1024.f;
}

// Analytic, screen-filtered star discs. No time-based twinkle or image noise.
float3 stars(float2 p, float grid, float luminosity, float width, float scale) {
    float2 cell = p*grid;
    float3 id = randomCell(floor(cell));
    if (id.z < 0.81f) return 0.f;
    float2 d = (fract(cell)-mix(float2(0.11f),float2(0.89f),id.xy))*(width/grid);
    float energy = (id.z-0.81f)/0.19f;
    float radius = 0.60f + energy*luminosity*0.86f;
    // Scale only the resolved part of the disc. The pixel footprint stays
    // finite even for faint stars. Conserve energy as the footprint widens.
    float ideal = radius*radius*scale*scale;
    float filtered = ideal+0.36f*(1.f-scale*scale);
    float r2 = dot(d,d)/filtered;
    luminosity *= ideal/filtered;
    float3 tint = mix(float3(0.48f,0.69f,1.f),float3(1.f,0.88f,0.72f),id.x*id.x);
    return tint*luminosity*(0.023f+energy*energy*0.27f)*(exp(-r2)+0.045f*exp(-0.11f*r2));
}

float3 aces(float3 x) {
    return saturate((x*(2.51f*x+0.03f))/(x*(2.43f*x+0.59f)+0.14f));
}

fragment half4 finish(float4 pixel [[position]], constant Frame &f [[buffer(0)]],
                      texture2d<float> hdr [[texture(0)]],
                      texture2d<float> bloom [[texture(1)]]) {
    float2 uv = pixel.xy / f.screen.xy;
    float4 src = f.comparison.y > 0.f ? hdr.sample(screenSampler,hdrUV(uv,f))
                                      : hdr.read(uint2(pixel.xy));
    float3 color = src.rgb;
    if (src.a<0.f && f.post.y>0.5f) {
        float shortSide = min(f.screen.x,f.screen.y);
        float2 p = (pixel.xy - f.screen.xy*0.5f)/shortSide + f.forward.xy*0.045f;
        color += stars(p+3.17f,13.f,1.1f,shortSide,f.forward.w)
               + stars(p+7.59f,28.f,0.42f,shortSide,f.forward.w);
    }
    if (f.post.x>0.5f) color += bloom.sample(screenSampler,uv).rgb*0.58f;
    float2 q = (uv-0.5f)*2.f;
    if (f.post.z>0.5f) color *= 1.f - 0.19f*smoothstep(0.35f,2.f,dot(q,q));
    // The drawable performs the final linear -> sRGB conversion.
    float3 result = f.post.w>0.5f ? aces(color*1.35f) : saturate(color);
    // Keep white controls legible against bright clouds in close views. The
    // treatment disappears in the unobstructed look-development view.
    float region = min(uv.y, 1.f-uv.y-f.eye.w);
    float contrast = 1.f-smoothstep(0.116f,0.24f,region);
    result *= 1.f-0.95f*f.optics.w*contrast;
    return half4(half3(result),1.h);
}

// After the columns, keep the HDR color and start a fresh depth interval
// for the foreground. The far plane means no cast fragment covered a pixel.
vertex float4 clearCastDepth(uint i [[vertex_id]]) {
    return float4(i == 1 ? 3.f : -1.f, i == 2 ? 3.f : -1.f, 1.f, 1.f);
}

// Markers and lettering stay at drawable resolution after bloom. A model
// protects exactly its drawn silhouette, including moving hands and props.
// The ordinary pipeline has neither the texture binding nor the reads.
constant bool behindCast [[function_constant(4)]];
bool castCovers(float2 pixel, constant Frame &f, depth2d<float, access::read> mask) {
    if (f.comparison.y <= 0.f) return mask.read(uint2(pixel)) < 1.f;
    // The game may resolve a smaller HDR viewport bilinearly. Protect all
    // contributing texels and never sample last frame's unwritten border.
    float2 size = f.comparison.yz;
    float2 p = pixel*size/f.screen.xy - .5f;
    uint2 lo = uint2(max(floor(p),0.f));
    uint2 hi = uint2(min(ceil(p),size-1.f));
    return mask.read(lo) < 1.f || mask.read(hi) < 1.f ||
           mask.read(uint2(lo.x,hi.y)) < 1.f || mask.read(uint2(hi.x,lo.y)) < 1.f;
}

// Markers share the exact view projection with picking.
struct CityVertex {
    float4 pos [[position]];
    float2 pt;
    float selected, opponent;
};

vertex CityVertex cityVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                             constant Frame &f [[buffer(0)]], constant float4 *points [[buffer(1)]]) {
    float4 city = points[iid];
    float2 local = float2(vid&1,vid>>1)*2.f-1.f;
    float2 point = city.xy + local*city.z*16.f;
    CityVertex v;
    v.pos = float4((point/f.screen.xy-0.5f)*float2(2,-2),0,1);
    v.pt = local*16.f;
    v.opponent = floor(0.5f*city.w);
    v.selected = city.w-2.f*v.opponent;
    return v;
}

fragment half4 cityFragment(CityVertex v [[stage_in]],constant Frame &f [[buffer(0)]],
        depth2d<float, access::read> mask [[texture(2),function_constant(behindCast)]]) {
    float r = length(v.pt);
    float s = v.selected;
    float aa = max(0.13f,fwidth(r)*0.52f);
    if (behindCast && castCovers(v.pos.xy,f,mask)) discard_fragment();
    float radius = 4.3f + 1.05f*s;
    float ring = 1.f-smoothstep(radius-aa,radius+aa,r);
    float fill = 1.f-smoothstep(radius-1.34f-aa,radius-1.34f+aa,r);
    float key = 1.f-smoothstep(radius+0.96f-aa,radius+0.96f+aa,r);
    float halo = exp(-r*r*0.018f);
    float outer = s*(1.f-smoothstep(0.54f-aa,0.54f+aa,abs(r-9.5f)));
    // Already past ACES. This linear triplet encodes #00CEB8 on sRGB.
    float3 team = v.opponent > 1.5f ? float3(0.33f,0.39f,0.47f)
                                      : mix(float3(0.f,0.617207f,0.47932f),float3(1.f),v.opponent);
    float3 col = mix(float3(0.001f,0.013f,0.03f),team,ring);
    col = mix(col,team,fill);
    col = mix(col,team,outer);
    float alpha = saturate(key+halo*(0.48f+0.32f*s)+outer);
    return half4(half3(col*alpha),half(alpha));
}

// GFS starts at +90°N, 0°E and includes both poles. Convert the two
// horizontal wind components into a tangent vector on the unit sphere.
float3 windAt(texture2d<float> grid, float3 n) {
    constexpr sampler bilinear(s_address::repeat,t_address::clamp_to_edge,filter::linear);
    float2 uv = (lonLat(n)-float2(0.5f,0.f))*float2(1.f,180.f/181.f);
    uv += 0.5f/float2(360.f,181.f);
    float2 vel = grid.sample(bilinear,uv,level(0.f)).rg*(32767.f/256.f);
    float3 east = float3(n.z,0.f,-n.x) * rsqrt(max(1.e-10f, dot(n.xz,n.xz)));
    return east*vel.x + cross(n,east)*vel.y;
}

struct Streak {
    float4 pos [[position]];
    float2 local;
    float brightness;
};

float2 projected(float3 ray, constant Frame &f) {
    return f.geometry.xy + float2(dot(ray,f.right.xyz),-dot(ray,f.up.xyz))
        * (f.screen.z / max(0.02f, dot(ray,f.forward.xyz)));
}

vertex Streak windVertex(uint v [[vertex_id]], uint i [[instance_id]],
                         constant Frame &f [[buffer(0)]], texture2d<float> grid [[texture(0)]]) {
    // Disperse seeds uniformly in solid angle. Their coordinates and ages
    // are stable across frames and independent of the viewport.
    float3 id = randomCell(float2(i,19));
    float y = 2.f*(id.x+0.00048828125f)-1.f;
    float a = id.y*2.f*M_PI_F;
    float r = sqrt(1.f-y*y);
    float3 seed = float3(sin(a)*r,y,cos(a)*r);
    float lifetime = 3.5f + randomCell(float2(i,31)).x*1.75f;
    float age = fract(f.screen.w/lifetime + id.z);
    float travel = (age-0.5f)*lifetime*0.0042f;
    // Short midpoint advection. Particle speed is accelerated for visibility.
    float3 mid = normalize(seed+windAt(grid,seed)*(0.5f*travel));
    float3 n = normalize(seed+windAt(grid,mid)*travel);
    float3 vel = windAt(grid,n);
    float3 ray = n-f.eye.xyz;
    float facing = -dot(n,normalize(ray));
    float2 center = projected(ray,f);
    float2 delta = projected(ray + vel*0.0033f,f)-center;
    float len = length(delta);
    float2 along = delta/max(0.001f,len);
    float2 across = float2(-along.y,along.x);
    float2 local = float2(v&1,v>>1)*2.f-1.f;
    float scale = clamp(min(f.screen.x,f.screen.y)/1200.f,0.65f,1.4f);
    float2 p = center + along*local.x*(1.9f*scale + min(24.f*scale,len*0.50f))
                      + across*local.y*1.55f*scale;
    float fade = smoothstep(0.f,0.22f,min(age,1.f-age));
    fade *= smoothstep(0.08f,0.48f,facing)*smoothstep(0.35f,3.5f,length(vel));
    fade *= saturate((6400.f*f.clouds.w + 512.f - float(i))/512.f);
    Streak s;
    s.pos = float4((p/f.screen.xy-0.5f)*float2(2,-2),0,1);
    s.local = local;
    s.brightness = fade;
    return s;
}

fragment half4 windFragment(Streak s [[stage_in]]) {
    float across = 1.f-smoothstep(0.10f,1.f,abs(s.local.y));
    float tip = 1.f-smoothstep(0.74f,1.f,s.local.x);
    float opacity = across*tip*s.brightness*(s.local.x+1.f)*0.35f;
    return half4(0.34h,0.83h,0.92h,1.h)*half(opacity);
}

// Reduce Motion holds one rendered picture and dissolves the complete
// new composition beneath it. No intermediate camera turns are displayed.
fragment half4 previousView(float4 p [[position]],constant Frame &f [[buffer(0)]],
                            constant float &opacity [[buffer(1)]],texture2d<half> picture [[texture(0)]],
                            depth2d<float, access::read> mask [[texture(2),function_constant(behindCast)]]) {
    if (behindCast && castCovers(p.xy,f,mask)) discard_fragment();
    return half4(picture.read(uint2(p.xy)).rgb*half(opacity),half(opacity));
}
