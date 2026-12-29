// Local coordinates are east, north, up in units of one normal bar.
// This source follows Earth and CityBars in the same Metal library.

namespace shower {
constant float tau = 6.28318530718f;
constant float3 flashColor = float3(0.60f,0.73f,1.f);
constant float3 cloudBox = float3(1.32f,1.02f,0.61f);

uint mixBits(uint x) {
    x ^= x>>16; x *= 0x7feb352du;
    x ^= x>>15; x *= 0x846ca68bu;
    return x^(x>>16);
}

float random(uint s) { return float(mixBits(s)>>8)*0x1.0p-24f; }

float noise(float3 p) {
    uint3 n = as_type<uint3>(int3(floor(p)));
    uint h = n.x + 317u*n.y + 100003u*n.z;
    float3 t = fract(p);
    t = t*t*(3.f-2.f*t);
    float2 a = mix(float2(random(h),random(h+317u)),float2(random(h+1u),random(h+318u)),t.x);
    h += 100003u;
    float2 b = mix(float2(random(h),random(h+317u)),float2(random(h+1u),random(h+318u)),t.x);
    return mix(mix(a.x,a.y,t.y),mix(b.x,b.y,t.y),t.z);
}

float lobe(float3 p, float3 center, float3 radius) {
    return (1.f-length((p-center)/radius))*min(radius.x,min(radius.y,radius.z));
}

// A small, seamless-at-the-boundary density field baked once on the
// asset queue. The uneven underside and illuminated turrets share a
// volume. Every view including nadir looks through that same volume.
[[host_name("buildCloud")]]
kernel void buildCloud(texture3d<half,access::write> volume [[texture(0)]],
                       uint3 gid [[thread_position_in_grid]]) {
    float3 size = float3(volume.get_width(),volume.get_height(),volume.get_depth());
    float3 n = (float3(gid)+0.5f)*2.f/size-1.f;
    float3 p = n*cloudBox;
    float3 q = p*3.9f;
    float3 warp = float3(noise(q),noise(q+14.f),noise(q-21.f))-0.5f;
    p += float3(0.17f,0.12f,0.095f)*warp;
    float mass = lobe(p,float3(0,-0.10f,-0.10f),float3(1.10f,0.66f,0.245f));
    mass = max(mass,lobe(p,float3(-0.29f,0.23f,0.04f),float3(0.64f,0.56f,0.40f)));
    mass = max(mass,lobe(p,float3(0.30f,0.09f,0.02f),float3(0.48f,0.60f,0.29f)));
    mass = max(mass,lobe(p,float3(0.72f,0.0f,0.09f),float3(0.36f,0.39f,0.21f)));
    mass = max(mass,lobe(p,float3(-0.14f,-0.29f,0.12f),float3(0.30f,0.29f,0.25f)));
    mass = max(mass,lobe(p,float3(-0.72f,-0.28f,0.0f),float3(0.40f,0.35f,0.25f)));
    mass = max(mass,lobe(p,float3(0.48f,-0.38f,-0.09f),float3(0.43f,0.36f,0.245f)));
    q = (p+0.16f*warp)*7.5f;
    float billows = 0.156f*(noise(q)-0.50f)+0.095f*(noise(q*2.2f)-0.50f)
        +0.058f*(noise(q*4.1f)-0.5f)+0.035f*(noise(q*7.8f)-0.5f);
    float density = smoothstep(-0.07f,0.15f,mass+billows);
    density *= 1.f-smoothstep(0.89f,1.f,max(abs(n.x),max(abs(n.y),abs(n.z))));
    volume.write(half4(half(density)),gid);
}

float3x3 basis(Tower b) {
    float3 up = b.axisHeight.xyz;
    return float3x3(b.eastWidth.xyz,cross(up,b.eastWidth.xyz),up);
}

float4 project(float3 ray, constant Frame &f) {
    float z = dot(ray,f.forward.xyz);
    float2 clip = float2(dot(ray,f.right.xyz),dot(ray,f.up.xyz))*2.f*f.screen.z/f.screen.xy;
    clip += (f.geometry.xy/f.screen.xy-0.5f)*float2(2,-2)*z;
    return float4(clip,z-clipNear,z);
}

float strength(LocalAir w) { return max(w.levels.x,max(w.levels.y,w.levels.z)); }
// The distant view keeps the precipitation down in the mapped deck.
// Only a nearby, settled subject gets a raised miniature of the cloud.
float loft(LocalAir w) { return smoothstep(0.025f,0.93f,w.style.z); }
float radius(LocalAir w) { return mix(0.39f+0.30f*w.levels.w,1.f,loft(w)); }
float sheetLift(constant Frame &f) {
    // When the station card lifts the world, leave clearance for the
    // controls while keeping the rain attached to the same lower surface.
    return smoothstep(0.015f,0.102f,0.5f-f.geometry.y/f.screen.y);
}
float deck(Tower b, LocalAir w, constant Frame &f) {
    float h = max(b.axisHeight.w,b.reference.x)/w.style.x;
    float low = max(0.56f,min(1.32f,0.52f+0.42f*h));
    return mix(low,max(1.48f,h+0.53f-0.166f*sheetLift(f)),loft(w));
}
float2 drift(LocalAir w) { return w.flow.xy*radius(w); }

float2 interval(float3 o, float3 d, float3 bounds) {
    float3 inv = copysign(1.f/max(abs(d),float3(1.e-5f)),d);
    float3 a = (-bounds-o)*inv, b = (bounds-o)*inv;
    float3 l = min(a,b), h = max(a,b);
    return float2(max(l.x,max(l.y,l.z)),min(h.x,min(h.y,h.z)));
}

float2 sphere(float3 eye,float3 ray) {
    float a = dot(ray,ray), b = dot(eye,ray);
    float h = b*b-a*(dot(eye,eye)-1.f);
    if (h<0) return float2(1.e4f,-1.e4f);
    return (-b+float2(-1.f,1.f)*sqrt(h))/a;
}

float2 unrotate(float2 p) { return float2(0.9063078f*p.x+0.4226183f*p.y,-0.4226183f*p.x+0.9063078f*p.y); }

float opaqueDistance(float3 eye, float3 d, Tower b, float unit, float far) {
    // Near a low horizon both roots can lie behind the camera. A ray
    // pointing into space must still reach a high cloud above the roof.
    if (far < 0.f) far = 1.e4f;
    float3 origin = float3(unrotate(eye.xy),eye.z);
    float3 dir = float3(unrotate(d.xy),d.z);
    float2 block = float2(b.eastWidth.w/unit,b.axisHeight.w/(2.f*unit));
    float2 bar = interval(origin-float3(0.f,0.f,block.y),dir,block.xxy);
    if (bar.y>bar.x && bar.x>0.f) far = min(far,bar.x);
    return far;
}

// The sunlit vapor is a 128 × 96 × 48 scalar field. A small camera-
// aligned radiance image already oversamples that field. Integrating
// 20 pairs of 3D taps at display resolution paid for the same light
// many times. Project the *same* box for shading and reconstruction.
float3 cloudCenter(LocalAir w, float height) {
    return float3(float2(0.f,0.10f*radius(w))-drift(w),height);
}

float3 cloudSize(LocalAir w,constant Frame &f) {
    return cloudBox*radius(w)*float3(1.15f,1.08f,1.f-0.235f*sheetLift(f));
}

// Pixel bounds of the visible volume. Offscreen portions need no samples.
float4 projectedCloud(Tower b, LocalAir w, constant Frame &f) {
    float3 ray = b.axisHeight.xyz-f.eye.xyz;
    float3x3 axes = basis(b);
    float3 center = cloudCenter(w,deck(b,w,f));
    float3 box = cloudSize(w,f);
    float2 lo = f.screen.xy, hi = float2(0.f);
    for (int k=0;k<8;k++) {
        float3 p = center+box*float3(k&1?1:-1,k&2?1:-1,k&4?1:-1);
        float4 h = project(ray + w.style.x*(axes*p),f);
        float2 coord = (0.5f + h.xy*float2(0.5f,-0.5f)/max(clipNear,h.w))*f.screen.xy;
        lo = min(lo,coord);
        hi = max(hi,coord);
    }
    lo = max(float2(0.f),lo);
    return float4(lo,max(float2(1.f),min(f.screen.xy,hi)-lo));
}

struct CloudRay {
    float4 pos [[position]];
    float2 pixel;
    int index [[flat]];
};

float2 quadrant(int slot) { return float2(slot&1,slot>>1); }

[[host_name("cloudRayVertex")]]
vertex CloudRay cloudRayVertex(uint vid [[vertex_id]], uint slot [[instance_id]],
                               constant Frame &f [[buffer(0)]],constant Tower *bars [[buffer(1)]],
                               constant LocalAir *air [[buffer(2)]],constant int4 &indices [[buffer(3)]]) {
    int i = indices[slot];
    float4 region = projectedCloud(bars[i],air[i],f);
    float2 uv = float2(vid&1 ? 1.f:0.f,vid&2 ? 1.f:0.f);
    float2 clip = (quadrant(slot)+uv-1.f)*float2(1,-1);
    return {float4(clip,0.f,1.f),region.xy+uv*region.zw,i};
}

// Clip cloud transport against the same ground and bar as the curtain.
// In the final pass depth and all solid edges are still evaluated per pixel.
[[host_name("cloudRayFragment")]]
fragment half4 cloudRayFragment(CloudRay v [[stage_in]], constant Frame &f [[buffer(0)]],
                                  constant Tower *bars [[buffer(2)]],constant LocalAir *air [[buffer(3)]],
                                  texture3d<half> volume [[texture(0)]],
                                  texture2d<float> cover [[texture(5)]],
                                  texture2d<float> regional [[texture(14)]], sampler earth [[sampler(0)]],
                                  texture2d<float> cityLights [[texture(3)]]) {
    Tower b = bars[v.index]; LocalAir w = air[v.index];
    float2 offset = (v.pixel-f.geometry.xy)/f.screen.z;
    float3 ray = normalize(f.forward.xyz+offset.x*f.right.xyz-offset.y*f.up.xyz);
    float3x3 inv = transpose(basis(b));
    float3 eye = inv*(f.eye.xyz-b.axisHeight.xyz)/w.style.x;
    float3 d = inv*ray;
    float3 cc = cloudCenter(w,deck(b,w,f));
    float3 box = cloudSize(w,f);
    float2 cloud = interval(eye-cc,d,box);
    if (cloud.y<=cloud.x) return half4(0);
    float unit = w.style.x, span = radius(w);
    cloud.y = min(cloud.y,opaqueDistance(eye,d,b,unit,sphere(f.eye.xyz,ray).x/unit));
    if (cloud.y<=cloud.x) return half4(0);
    float3 lamp = inv*f.sun.xyz;
    float day = smoothstep(-0.13f,0.12f,lamp.z);
    float evening = smoothstep(-0.19f,-0.04f,lamp.z)*(1.f-smoothstep(0.f,0.35f,lamp.z));
    float3 sun = mix(float3(0.99f,0.95f,0.90f),float3(1.13f,0.54f,0.26f),evening);
    float scatter = pow(saturate(dot(d,lamp)),7.f)*day;
    float snow = w.levels.y/max(0.0001f,w.levels.x+w.levels.y);
    float flash = w.clock.y;
    constexpr sampler soft(filter::linear,address::clamp_to_zero);
    constexpr sampler tile(filter::linear,mip_filter::linear,address::repeat);
    float warmth = f.surface.z*cityLights.sample(tile,lonLat(b.axisHeight.xyz),level(1.f)).r;
    float3 bounce = float3(0.29f,0.115f,0.036f)*(0.08f+warmth)*(1.f-day);
    float driftTime = f.clouds.z*sin(w.clock.x*0.013f)*0.0017f;
    float field = 0.55f;
    if (f.clouds.x>0.5f) {
        float2 xy = (eye+d*mix(cloud.x,cloud.y,0.48f)).xy;
        float3 location = normalize(b.axisHeight.xyz+unit*(transpose(inv)*float3(xy,0.f)));
        // Only long-wavelength coverage can move a silhouette.
        // Pixel-scale IR features would become tall vertical needles.
        float px = max(length(f.eye.xyz-location)/f.screen.z,0.115f*unit*span);
        field = cloudField(cover,regional,earth,cloudUV(location,driftTime),
                           float2(px*0.31f,0.f),float2(0.f,px*0.47f),f.sun.w);
    }
    float3 start = ((eye-cc)+d*cloud.x)/box;
    float3 step = d*(cloud.y-cloud.x)/box;
    float3 l = normalize(lamp+float3(0.f,0.f,0.52f));
    float trans = 1.f;
    float3 fog = float3(0);
    float dist = (4.4f+3.35f*field)*(cloud.y-cloud.x)/(span*20.f);
    float skew = sin(w.flow.w*0.60f);
    for (int k=0;k<20;k++) {
        float3 p = start + step*((float(k)+0.5f)/20.f);
        float3 uv = p*0.5f+0.5f;
        // Vary the silhouettes between cells, tied to the station.
        uv.y += 0.056f*sin(5.f*p.x+w.flow.w);
        uv.z += 0.085f*p.x*skew + (0.51f-field)*(0.052f+0.038f*abs(p.x));
        uv.x += 0.035f*sin(3.2f*p.y+0.23f*w.clock.x);
        float dense = float(volume.sample(soft,uv).r);
        float opacity = 1.f-exp(-dense*dist);
        float shade = float(volume.sample(soft,uv+l*float3(0.066f,0.084f,0.14f)).r);
        float open = saturate(0.57f+0.53f*p.z-0.67f*shade+0.29f*dense);
        float3 top = float3(0.26f,0.36f,0.58f)*(0.21f+0.70f*open);
        float3 daylight = top*(0.38f+0.48f*snow)+sun*(0.47f+scatter)*open*open;
        daylight *= (0.64f+0.35f*smoothstep(-0.27f,0.60f,p.z))*(1.f-0.26f*w.levels.z);
        float3 dark = float3(0.052f,0.087f,0.175f)*(0.09f+open*open*1.45f);
        dark += 0.13f*bounce*saturate(0.46f-p.z);
        float3 light = mix(dark,daylight,day);
        float3 offset = p-float3(0.12f,-0.31f,-0.34f);
        light += flashColor*flash*(0.052f+3.9f*exp(-dot(offset,offset)*5.2f));
        fog += trans*opacity*light;
        trans *= 1.f-opacity;
    }
    return half4(float4(fog,1.f-trans));
}

struct Patch {
    float4 region [[flat]];
    int slot [[flat]];
    float4 pos [[position]];
    uint index [[flat]];
};

// Restrict work to the projected cloud and its ground footprint. Project
// the eight corners because at strong tilt the top can be nearer the eye.
[[host_name("patchVertex")]]
vertex Patch patchVertex(uint vid [[vertex_id]],uint i [[instance_id]],
                         constant Frame &f [[buffer(0)]],constant Tower *bars [[buffer(1)]],
                         constant LocalAir *air [[buffer(2)]],constant int4 &indices [[buffer(3)]]) {
    Tower b = bars[i]; LocalAir w = air[i];
    float s = radius(w), unit = w.style.x;
    if (strength(w)<=0.f) return {float4(0),-1,float4(2,2,0,1),i};
    float3 v = b.axisHeight.xyz-f.eye.xyz;
    float3x3 axes = basis(b);
    float2 lo = float2(10.f),hi = -lo;
    float cap = deck(b,w,f)+(loft(w)>0.f ? 0.71f*s : 0.f);
    float2 extent = max(float2(1.45f),cloudBox.xy*float2(1.15f,1.08f)+abs(w.flow.xy)+0.12f);
    for (int k=0;k<8;k++) {
        float3 c = float3(float2(k&1 ? 1 : -1,k&2 ? 1 : -1)*extent*s,k&4 ? cap : -0.28f);
        float4 xy = project(v+unit*(axes*c),f);
        float2 p = xy.xy/max(0.0001f,xy.w);
        lo = min(lo,p); hi = max(hi,p);
    }
    float2 pos = float2(vid&1 ? hi.x : lo.x,vid&2 ? hi.y : lo.y);
    int slot = -1;
    for (int k=0;k<4;k++) if (indices[k]==int(i)) slot = k;
    float4 bounds = slot<0 ? float4(0.f) : projectedCloud(b,w,f);
    return {bounds,slot,float4(pos,0.f,1.f),i};
}

struct Veil { half4 color [[color(0)]]; float depth [[depth(any)]]; };

[[host_name("patchFragment")]]
fragment Veil patchFragment(Patch v [[stage_in]], constant Frame &f [[buffer(0)]],
                            constant Tower *bars [[buffer(2)]],constant LocalAir *air [[buffer(3)]],
                            texture2d<half> radiance [[texture(0)]],
                            texture2d<float> cover [[texture(5)]],
                            texture2d<float> variation [[texture(6)]],
                            texture2d<float> regional [[texture(14)]], sampler earth [[sampler(0)]],
                            texture2d<float> cityLights [[texture(3)]]) {
    Tower b = bars[v.index]; LocalAir w = air[v.index];
    float2 xy = (v.pos.xy-f.geometry.xy)/f.screen.z;
    float3 ray = normalize(f.forward.xyz+xy.x*f.right.xyz-xy.y*f.up.xyz);
    float3x3 inv = transpose(basis(b));
    float unit = w.style.x, span = radius(w), height = deck(b,w,f);
    float3 eye = inv*(f.eye.xyz-b.axisHeight.xyz)/unit;
    float3 d = inv*ray;
    float3 lamp = inv*f.sun.xyz;
    float day = smoothstep(-0.13f,0.12f,lamp.z);
    float evening = smoothstep(-0.19f,-0.04f,lamp.z)*(1.f-smoothstep(0.f,0.35f,lamp.z));
    float3 sun = mix(float3(0.99f,0.95f,0.90f),float3(1.13f,0.54f,0.26f),evening);
    float scatter = pow(saturate(dot(d,lamp)),7.f)*day;
    float2 flow = drift(w);
    float snow = w.levels.y/max(0.0001f,w.levels.x+w.levels.y);
    float amount = strength(w);
    float focus = w.levels.w;
    float detail = w.style.z;
    float flash = w.clock.y;
    float rise = loft(w);
    // Stop transport at the spherical ground and at the first opaque face.
    // The attachment still tests other columns, the global cloud shell and limb.
    float2 surface = sphere(f.eye.xyz,ray)/unit;
    float far = opaqueDistance(eye,d,b,unit,surface.x);

    float3 cc = cloudCenter(w,height);
    float3 box = cloudSize(w,f);
    float2 cloud = interval(eye-cc,d,box);
    cloud.y = min(cloud.y,far);
    // A sheared cylindrical density field follows the station wind.
    float2 o = (eye.xy+flow*eye.z/height)/span;
    float2 rd = (d.xy+flow*d.z/height)/span;
    float2 column = sphere(float3(o,0),float3(rd,0.00001f));
    float2 vertical = interval(eye-float3(0,0,0.5f*height),d,float3(1.e3f,1.e3f,0.5f*height));
    column.x = max(column.x,vertical.x);
    column.y = min(far,min(column.y,vertical.y));
    bool shaft = column.y>column.x;
    bool cap = v.slot>=0 && cloud.y>cloud.x;
    float2 foot = (eye+d*surface.x).xy/span;
    float shadow = surface.x>0.f && far>=surface.x && surface.x<1000.f ? 1.f-smoothstep(0.39f,1.22f,length(foot+0.20f*lamp.xy)) : 0.f;
    if (!shaft && !cap && shadow<=0.f) discard_fragment();
    float near = min(shaft ? column.x : 1.e4f, cap ? cloud.x : 1.e4f);
    float alpha = 0.f;
    float3 color = float3(0);
    constexpr sampler tile(filter::linear,mip_filter::linear,address::repeat);
    float warmth = f.surface.z*cityLights.sample(tile,lonLat(b.axisHeight.xyz),level(1.f)).r;
    float3 bounce = float3(0.29f,0.115f,0.036f)*(0.08f+warmth)*(1.f-day);
    if (shadow>0.f) {
        near = min(near,surface.x-0.005f);
        alpha = shadow*(0.18f+0.44f*day);
        color = float3(0.009f,0.025f,0.052f)*alpha;
    }
    // Reuse Earth's IR rasters, projection, wind drift and GOES blending.
    // The station can observe precipitation under a warm low cloud that IR
    // misses, so the field shapes the illustration without changing its type.
    float driftTime = f.clouds.z*sin(w.clock.x*0.013f)*0.0017f;
    if (shaft) {
        float3 q = eye+d*mix(column.x,column.y,0.46f);
        float h = saturate(q.z/height);
        float2 p = (q.xy+flow*h)/span;
        float2 c = p*0.205f+float2(w.flow.w*0.545f,h*0.035f+w.clock.x*0.024f);
        c += (1.f-h)*w.flow.xy*0.064f*sin(1.7f*h+1.1f*w.clock.x);
        float ragged = variation.sample(tile,c,level(2.f)).r;
        float finer = variation.sample(tile,c*float2(1.37f,0.62f)+h*0.008f,level(0.8f)).r;
        float edge = length(p)+(ragged-0.5f)*0.42f;
        float density = (1.f-smoothstep(0.18f,1.00f,edge))*(0.38f+ragged*0.66f+finer*0.44f);
        float upper = mix(0.53f,0.81f,rise);
        float fade = smoothstep(-0.16f,0.27f,h)*(1.f-smoothstep(upper,1.f,h));
        if (f.clouds.x>0.5f) {
            float3 location = normalize(b.axisHeight.xyz+unit*(transpose(inv)*float3(q.xy,0.f)));
            float2 uv = cloudUV(location,driftTime);
            float px = length(f.eye.xyz-location)/f.screen.z;
            float ir = cloudField(cover,regional,earth,uv,float2(px*0.28f,0.f),float2(0.f,px*0.43f),f.sun.w);
            density *= mix(0.71f,1.24f,ir);
        }
        float depth = (column.y-column.x)/span;
        float thick = mix(0.62f,0.71f,snow)*mix(1.54f,0.78f,detail);
        float veil = 1.f-exp(-thick*density*fade*min(2.f,depth));
        float3 vapor = mix(float3(0.012f,0.034f,0.092f),float3(0.023f,0.060f,0.128f),day);
        vapor += (0.087f+0.21f*day)*snow*float3(0.60f,0.82f,1.f);
        vapor += sun*(0.066f+0.67f*scatter)*day*(0.3f+finer);
        // From orbit, long streaks blend into streaks of light in the
        // lower part of the shaft. Sample a band-limited cross section so
        // no individual seeds shimmer when the column is only 20 px wide.
        float bands = smoothstep(0.32f,0.79f,0.49f*ragged+0.51f*finer);
        float3 reflected = mix(float3(0.074f,0.14f,0.30f),float3(0.33f,0.52f,0.82f),day);
        vapor += reflected*(1.f-rise)*(0.15f+0.93f*bands)*(1.f+0.64f*snow);
        vapor += bounce*(1.f-h)*(1.f-h) + flashColor*flash*(0.13f+0.28f*h);
        color = mix(color,vapor,veil);
        alpha += veil*(1.f-alpha);
    }

    if (cap) {
        // Reconstruct only the premultiplied cloud light. Sample within
        // the tile even where a bright rim meets the edge of the screen.
        constexpr sampler lit(filter::linear,address::clamp_to_edge);
        float2 inset = 1.f/float2(radiance.get_width(),radiance.get_height());
        float2 uv = clamp((v.pos.xy-v.region.xy)/v.region.zw,inset,1.f-inset);
        float2 coord = 0.5f*(quadrant(v.slot)+uv);
        float4 cloudLight = float4(radiance.sample(lit,coord))*rise;
        color = cloudLight.rgb+color*(1.f-cloudLight.a);
        alpha += cloudLight.a*(1.f-alpha);
    }
    float fade = mix(0.62f,1.f,focus)*smoothstep(0.f,0.30f,amount);
    fade *= 0.71f+0.29f*amount;
    float z = max(clipNear,near*unit*dot(ray,f.forward.xyz));
    return {half4(float4(color,alpha)*fade),1.f-clipNear/z};
}
} // namespace shower

namespace shower {

struct Particle {
    float4 pos [[position]];
    float2 uv;
    half4 tint [[flat]];
    float4 params [[flat]];
};

float2 corner(uint k) {
    return float2(k&1 ? 1.f : -1.f,k&2 ? 1.f : -1.f);
}

float2 spot(uint seed) {
    float angle = tau*random(seed);
    return sqrt(random(seed+1u))*float2(cos(angle),sin(angle));
}

// Signed distance to the beveled glass or the spherical surface. Fade
// before hardware depth testing so a flake cannot be sliced by the roof.
float clearance(float3 p, Tower b, float unit) {
    float2 edge = abs(unrotate(p.xy));
    float plan = max(max(edge.x,edge.y),0.562f*(edge.x+edge.y))-b.eastWidth.w/unit;
    float prism = max(plan,p.z-b.axisHeight.w/unit);
    float ground = p.z+0.5f*unit*dot(p.xy,p.xy);
    return min(prism,ground);
}

uint dropSeed(uint num, LocalAir w) { return (num+1u)*701u + uint(w.flow.w)*31251u; }
float fallSpeed(float sizeSeed, bool snow) {
    return (0.68f+0.60f*sizeSeed)*(snow ? 0.242f : 1.028f);
}
bool isSnow(uint seed, LocalAir w) {
    return random(seed+4)*max(0.001f,w.levels.x+w.levels.y)<w.levels.y;
}

[[host_name("dropVertex")]]
vertex Particle dropVertex(uint vid [[vertex_id]],uint iid [[instance_id]],
                           constant Frame &f [[buffer(0)]],constant Tower *bars [[buffer(1)]],
                           constant LocalAir *air [[buffer(2)]],texture2d<float> lights [[texture(3)]]) {
    uint index = iid>>11, num = iid&2047u;
    Tower b = bars[index]; LocalAir w = air[index];
    uint seed = dropSeed(num,w);
    float phase = random(seed+3);
    float2 q = spot(seed)*(0.73f*radius(w));
    float sizeSeed = random(seed+5);
    float3 axis = b.axisHeight.xyz;
    bool snow = isSnow(seed,w);
    float h = deck(b,w,f);
    float time = w.clock.x;
    float speed = fallSpeed(sizeSeed,snow);
    float fall = fract(time*speed+phase);
    float z = 1.f-fall;
    float2 velocity = drift(w)*(0.78f+0.39f*random(seed+6));
    float2 offset = q-velocity*z;
    float twirl = tau*phase + time*(1.7f+sizeSeed*1.7f);
    if (snow) {
        // Divergence-free eddies in the local tangent plane. Two
        // wavelengths and a small flake-specific tumble break lockstep.
        float2 a = q*4.6f+float2(time*0.81f,-time*0.58f)+z*1.9f;
        float2 c = q*9.2f+float2(-time*1.37f,time*0.93f);
        offset += 0.093f*float2(cos(a.y)*sin(a.x),-cos(a.x)*sin(a.y));
        offset += 0.029f*float2(cos(c.y)*sin(c.x),-cos(c.x)*sin(c.y));
        offset += float2(0.042f*cos(twirl),0.031f*sin(twirl));
    }
    float3 p = float3(offset,z*h);
    float3x3 axes = basis(b);
    float3 world = axis+(axes*p)*w.style.x;
    float3 ray = world-f.eye.xyz;
    float4 clip = project(ray,f);
    float footprint = f.screen.z*w.style.x/max(clip.w,0.001f);
    float limit = snow ? 520.f : 900.f;
    // Animate the contribution of fractional instances instead of
    // dropping a band of seeds when changing zoom or thermal tier.
    float density = smoothstep(0.f,0.17f,w.style.w-float(num)/limit);
    float radius = (snow ? 0.005f+0.022f*sizeSeed*sizeSeed : 0.0023f+0.0029f*sizeSeed);
    float depth = smoothstep(-0.65f,0.58f,dot(normalize(-ray),axes*float3(q,0.f)));
    radius *= 0.76f+0.44f*depth;
    float opacity = density*w.clock.w*smoothstep(0.05f,0.30f,fall);
    opacity *= smoothstep(0.f,0.048f,z)*smoothstep(0.f,radius*2.4f+0.014f,clearance(p,b,w.style.x));
    if (opacity<=0.f || clip.w<clipNear) return {float4(2,2,0,1),0,0,0};
    float2 cornerPos = corner(vid);
    float2 dir = float2(cos(twirl),sin(twirl));
    float rx = max(1.26f,radius*footprint);
    float ry = rx*(0.68f+0.32f*abs(sin(twirl)));
    if (!snow) {
        // Project the actual local displacement over a short shutter
        // interval. In a nadir view a drop shortens to a glint.
        float3 delta = axes*float3(velocity,-h)*(w.style.x*speed*(0.014f+0.023f*random(seed+10)));
        float4 end = project(ray+delta,f);
        float2 v = (end.xy/end.w-clip.xy/clip.w)*f.screen.xy*0.5f;
        float dist = length(v);
        dir = dist>0.001f ? v/dist : float2(0,1);
        ry = max(rx,dist);
    }
    float2 screen = float2(dir.y,-dir.x)*(cornerPos.x*rx)+dir*(cornerPos.y*ry);
    clip.xy += (2.f*clip.w/f.screen.xy)*screen;

    float day = smoothstep(-0.14f,0.14f,dot(f.sun.xyz,axis));
    float backlit = pow(saturate(dot(normalize(ray),f.sun.xyz)),6.f);
    float bright = (0.44f+0.45f*sizeSeed)*(0.59f+0.67f*random(seed+17));
    float3 tint = snow ? float3(0.85f,0.95f,1.13f) : float3(0.38f,0.72f,1.11f);
    float3 light = tint*(0.76f+1.03f*day) + float3(2.8f,1.78f,0.93f)*backlit;
    constexpr sampler linearLight(filter::linear,mip_filter::linear,address::repeat);
    float lamp = lights.sample(linearLight,lonLat(axis),level(1.f)).r*f.surface.z;
    light += (1.f-day)*lamp*(1.f-z)*float3(0.53f,0.21f,0.049f);
    light += w.clock.y*0.61f*flashColor;
    opacity *= (snow ? 0.97f : 0.81f)*min(1.f,radius*footprint/1.26f);
    opacity *= (0.40f+0.58f*depth)*(0.74f+0.26f*cos(phase*tau+z*5.f));
    return {clip,cornerPos,half4(half3(light*bright),half(opacity)),float4(snow ? 1.f : 0.f,sizeSeed,day,rx)};
}

[[host_name("dropFragment")]]
fragment half4 dropFragment(Particle v [[stage_in]]) {
    float x = v.uv.x, y = v.uv.y;
    float r = dot(v.uv,v.uv);
    float a;
    float3 tint = float3(v.tint.xyz);
    if (v.params.x>0.5f) {
        // Soft, uneven silhouettes. A highlight goes in and out of view
        // as each flake turns. Small distant flakes stay integrated.
        float detail = smoothstep(2.5f,6.f,v.params.w);
        float petals = abs(y*(3.f*x*x-y*y));
        a = 1.f-smoothstep(0.09f,1.f,r+0.5f*detail*petals);
        tint += 0.29f*(1.f-smoothstep(0.02f,0.27f,r));
    } else {
        a = (1.f-smoothstep(0.05f,1.f,abs(x)))*(1.f-smoothstep(0.20f,1.f,y*y));
        a *= 0.58f+0.40f*y;
        tint += 0.15f*smoothstep(0.28f,0.75f,y);
    }
    float opacity = a*float(v.tint.w);
    return half4(half3(tint*opacity),half(opacity));
}

// Thin expanding rings in the tangent plane and the crown of spray at
// impact. The same time and seed drive the entire splash, with no state.
[[host_name("splashVertex")]]
vertex Particle splashVertex(uint vid [[vertex_id]],uint iid [[instance_id]],
                             constant Frame &f [[buffer(0)]],constant Tower *bars [[buffer(1)]],
                             constant LocalAir *air [[buffer(2)]]) {
    uint i = iid>>11, num = iid&2047u;
    Tower b = bars[i]; LocalAir w = air[i];
    // Each family shares the landing point, phase and speed of one
    // actual streak. One quad for the wave and three for the rebound.
    uint k = num&3u, parent = num>>2;
    uint seed = dropSeed(parent,w);
    float speed = fallSpeed(random(seed+5),false);
    float t = w.clock.x*speed+random(seed+3);
    float age = fract(t)/(speed*0.54f);
    float2 p = spot(seed)*(0.73f*radius(w));
    if (age>=1.f || length(p)<0.245f || isSnow(seed,w)) return {float4(2,2,0,1),0,0,0};
    uint impact = seed+uint(t)*3367u;
    float2 uv = corner(vid);
    float unit = w.style.x;
    float3x3 axes = basis(b);
    float3 up = b.axisHeight.xyz;
    float elevation = min(0.00255f,0.022f*unit);
    float r = (0.055f+0.086f*random(impact+9))*sqrt(age);
    float opacity = (1.f-age)*w.clock.w*w.levels.x;
    opacity *= smoothstep(0.f,0.17f,w.style.w-float(parent)/900.f);
    float4 clip;
    if (k==0) {
        float3 pos = normalize(up+unit*(axes*float3(p+uv*r,0.f)))*(1.f+elevation);
        clip = project(pos-f.eye.xyz,f);
        opacity *= smoothstep(0,0.058f,age);
    } else {
        float life = age*(3.2f+random(impact+k));
        if (life>=1.f) return {float4(2,2,0,1),0,0,0};
        float angle = tau*(random(impact+15)+float(k)*0.3333f+0.1f*random(seed+k));
        float2 offset = p+float2(cos(angle),sin(angle))*life*0.066f;
        float height = life*(1.f-life)*(0.096f+0.18f*random(impact+k+22));
        float3 pos = normalize(up+unit*(axes*float3(offset,0.f)))*(1.f+elevation+unit*height);
        clip = project(pos-f.eye.xyz,f);
        float px = max(1.1f,0.0064f*f.screen.z*unit/max(clip.w,0.001f));
        clip.xy += uv*float2(1.f,1.44f)*px*(2.f*clip.w/f.screen.xy);
        opacity *= 1.f-smoothstep(0.33f,1.f,life);
    }
    float day = smoothstep(-0.18f,0.15f,dot(up,f.sun.xyz));
    float3 tint = mix(float3(0.46f,0.80f,1.18f),float3(0.82f,0.99f,1.33f),day);
    tint += w.clock.y*0.67f*flashColor;
    return {clip,uv,half4(half3(tint),half(opacity)),float4(age,day,float(k),0.f)};
}

[[host_name("splashFragment")]]
fragment half4 splashFragment(Particle v [[stage_in]]) {
    float r = length(v.uv), life = v.params.x;
    float width = clamp(fwidth(r)*0.62f,0.038f,0.43f);
    if (v.params.z>0) {
        half mist = half(1.f-smoothstep(0.1f,1.f,r))*v.tint.w;
        return half4(v.tint.rgb*(1.5h*mist),mist);
    }
    float ring = contour(r-0.78f,0.070f,width);
    float shadow = contour(r-0.61f,0.086f,width);
    float mist = (1.f-smoothstep(0.f,0.63f,r))*(1.f-smoothstep(0.06f,0.35f,life));
    float light = max(0.92f*ring,mist);
    float alpha = max(light,0.46f*shadow)*float(v.tint.w);
    return half4(v.tint.rgb*half(alpha*light),half(alpha));
}
} // namespace shower

namespace shower {
// Four offset rings around the same chamfered footprint as the bar.
// The outer ring hangs down in irregular tongues over the wet bevel.
struct Frost {
    float4 pos [[position]];
    float3 normal;
    float3 world;
    float opacity;
    float ao;
};

[[host_name("frostVertex")]]
vertex Frost frostVertex(uint vid [[vertex_id]],uint i [[instance_id]],
                         constant Frame &f [[buffer(0)]],constant Tower *bars [[buffer(1)]],
                         constant LocalAir *air [[buffer(2)]]) {
    Tower b = bars[i]; LocalAir w = air[i];
    float growth = w.flow.z*w.levels.y;
    if (growth<=0.f || w.style.y!=1.f) return {float4(2,2,0,1),0,0,0,0};
    uint k = corners[vid%6];
    uint point = ((vid/6)%32+(k&1))&31;
    uint row = vid/(32*6)+(k>>1);
    float2 p = mix(outline[point/4],outline[((point/4)+1)&7],float(point&3)*0.25f);
    float t = tau*float(point)/32.f;
    float swell = sin(3.f*t+0.3f)+0.54f*cos(5.f*t)+0.40f*cos(9.f*t);
    float skirt = max(0.f,sin(5.f*t+0.4f)+sin(7.f*t)*0.46f+cos(10.f*t)*0.46f);
    float width, h, nz, dim;
    switch (row) {
        case 0: width=1.031f; h=-0.36f-0.54f*skirt; nz=-0.40f; dim=0.50f; break;
        case 1: width=1.27f; h=0.02f+0.07f*swell; nz=0.00f; dim=0.80f; break;
        case 2: width=1.09f; h=0.45f+0.17f*swell; nz=0.63f; dim=0.99f; break;
        case 3: width=0.65f; h=0.70f+0.21f*swell; nz=0.90f; dim=1.00f; break;
        default: width=0.f; h=0.88f; nz=1.f; dim=1.f;
    }
    float3x3 frame = basis(b);
    float2 xy = rotatePlan(p)*width*(1.f+0.026f*swell);
    float3 v = float3(xy,h*growth)*b.eastWidth.w;
    float3 world = b.axisHeight.xyz*(1.f+b.axisHeight.w)+frame*v;
    float3 normal = frame*float3(normalize(rotatePlan(p))*sqrt(1.f-nz*nz),nz);
    return {project(world-f.eye.xyz,f),normal,world,smoothstep(0.f,0.23f,growth),dim};
}

[[host_name("frostFragment")]]
fragment half4 frostFragment(Frost v [[stage_in]],constant Frame &f [[buffer(0)]]) {
    float3 n = normalize(v.normal);
    float sun = saturate(dot(n,f.sun.xyz));
    float day = smoothstep(-0.15f,0.08f,dot(normalize(v.world),f.sun.xyz));
    float3 ice = mix(float3(0.087f,0.22f,0.38f),float3(0.50f,0.76f,1.04f),day);
    float3 light = (ice+float3(0.72f,0.67f,0.61f)*sun*day)*v.ao;
    light += float3(0.27f,0.49f,0.58f)*(1.f-day)*v.ao*v.ao;
    return half4(half3(light*v.opacity),half(v.opacity));
}

// Every pair of adjacent segments evaluates the same endpoint. Forks
// begin at trunk vertices, so there are no swimming screen-space gaps.
float2 jitter(uint seed) {
    return float2(random(seed)-0.5f,random(seed+17)-0.5f);
}

float3 trunk(uint knot,uint seed,float h,float2 flow) {
    float t = float(knot)/28.f;
    float2 p = mix(float2(0.67f,-0.052f),-flow+float2(0.19f,-0.10f),t);
    float a = sin(M_PI_F*t);
    p += a*(0.14f*float2(sin(t*10.f),sin(t*14.f+0.5f))+0.166f*jitter(seed+knot));
    return float3(p,h*t);
}

float3 lightningPoint(uint branch, uint knot, uint seed, float h,float2 flow) {
    if (!branch) return trunk(knot,seed,h,flow);
    uint root = 6u+3u*branch;
    float3 a = trunk(root,seed,h,flow);
    float t = float(knot)/11.f;
    float side = (branch&1) ? 1.f : -1.f;
    float2 extent = float2(side*(0.29f+0.19f*random(seed+branch)),0.16f*cos(float(branch)));
    a.xy += t*extent + sqrt(t)*0.146f*jitter(seed+branch*106u+knot);
    a.z -= t*(0.27f+0.34f*random(seed+branch*157u));
    return a;
}

[[host_name("boltVertex")]]
vertex Particle boltVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                           constant Frame &f [[buffer(0)]],constant Tower *bars [[buffer(1)]],
                           constant LocalAir *air [[buffer(2)]]) {
    uint i = iid>>11, seg = iid&2047u;
    Tower b = bars[i]; LocalAir w = air[i];
    uint seed = uint(w.flow.w)*571u+uint(w.clock.z)*1231u;
    uint branch = seg<28 ? 0 : 1+(seg-28)/11;
    uint knot = seg<28 ? seg : (seg-28)%11;
    float h = deck(b,w,f);
    float3x3 axes = basis(b);
    float3 a = lightningPoint(branch,knot,seed,h,w.flow.xy);
    float3 c = lightningPoint(branch,knot+1,seed,h,w.flow.xy);
    float3 relative = b.axisHeight.xyz-f.eye.xyz;
    float4 start = project(relative+axes*a*w.style.x,f);
    float4 end = project(relative+axes*c*w.style.x,f);
    float4 pos = (vid&2) ? end : start;
    float2 delta = (end.xy/end.w-start.xy/start.w)*f.screen.xy*0.5f;
    float2 d = delta/max(length(delta),0.0001f);
    float2 right = float2(d.y,-d.x);
    float size = max(0.72f,0.0078f*f.screen.z*w.style.x/pos.w);
    float weight = branch==0 ? 1.f : 0.68f-0.34f*float(knot)/11.f;
    float2 uv = corner(vid);
    float width = size*weight;
    pos.xy += 2.f*(uv.x*right*5.f+uv.y*d*0.59f)*width*pos.w/f.screen.xy;
    float decay = w.clock.y*mix(0.54f,1.f,w.style.z);
    return {pos,uv,half4(half3(flashColor),half(decay*weight)),float4(weight,0,0,0)};
}

[[host_name("boltFragment")]]
fragment half4 boltFragment(Particle v [[stage_in]]) {
    float core = exp(-v.uv.x*v.uv.x*42.f);
    float halo = exp(-v.uv.x*v.uv.x*4.f);
    float intensity = float(v.tint.w)*(core*9.2f+halo*1.1f);
    return half4(v.tint.rgb*half(intensity),half(saturate(intensity)));
}
} // namespace shower
