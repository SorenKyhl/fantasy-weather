// Welcome only. Coordinates are ray impact parameters on the unit Earth,
// so the front wraps around the limb even during a camera or sheet move.
struct WelcomeFrame {
    float4 weights;   // snow, rain, heat, cold
    float4 timing;    // elapsed, flash, strike X, handedness
};

float welcomeLatitude(constant Frame &f) {
    return -0.34f - 0.61f*saturate(dot(f.up.xyz,f.eye.xyz));
}

// Piecewise-linear leaders with a shared branch point. Keep the hot core
// narrow and spread the surrounding light through the cloud bank.
float leaderX(float y) {
    float3 teeth = abs(fract(y*float3(3.1f,14.f,51.f)+float3(.32f,.26f,.12f))-.5f);
    return dot(teeth-.25f,float3(.22f,.071f,.025f))+.25f*y;
}

float welcomeBolt(float2 q, float pixel) {
    float d = abs(q.x-leaderX(q.y));
    float fork = q.y-.181f;
    float branch = abs(q.x-leaderX(.181f)+.72f*fork-.55f*(leaderX(q.y)-leaderX(.181f)));
    float main = 1.f-smoothstep(.002f,.004f+pixel,d);
    float split = (1.f-smoothstep(.001f,.002f+pixel,branch))
                * smoothstep(0.f,.01f,fork)*(1.f-smoothstep(.14f,.22f,fork));
    return (main+split*.62f+.15f*exp2(-90.f*d))*smoothstep(-.03f,.08f,q.y)
            *(1.f-smoothstep(.39f,.50f,q.y));
}

fragment half4 welcomeFront(float4 pixel [[position]],
                            constant Frame &f [[buffer(0)]],
                            constant WelcomeFrame &m [[buffer(1)]],
                            texture2d<float> relief [[texture(1)]],
                            texture2d<float> clouds [[texture(20)]],
                            sampler earth [[sampler(0)]]) {
    float2 p = (pixel.xy-f.geometry.xy)/f.screen.z;
    float3 ray = normalize(f.forward.xyz+f.right.xyz*p.x-f.up.xyz*p.y);
    float3 axis = -normalize(f.eye.xyz);
    float2 q = float2(dot(ray,f.right.xyz),-dot(ray,cross(f.right.xyz,axis)))*length(f.eye.xyz);
    float edge = 1.f-dot(q,q);
    if (edge <= 0.f || dot(ray,axis) <= 0.f) return half4(0);
    float limb = sqrt(edge);
    float4 w = m.weights*smoothstep(0.f,.20f,limb);
    float t = m.timing.x;
    float3 color = 0.f;
    float opacity = 0.f;

    // Perspective compresses the cloud cells near the horizon. Reuse the
    // real cloud relief at two scales and sidelight its ridges.
    constexpr sampler tile(filter::linear,mip_filter::linear,address::repeat);
    float2 uv = q*(1.32f-.38f*limb) - float2(.026f*t,0);
    float2 coord = uv*float2(.31f,.47f);
    float bank = clouds.sample(tile,coord).r;
    float detail = clouds.sample(tile,uv*1.19f+float2(.41f,.005f*t)).r;
    float field = .69f*bank+.31f*detail;
    float band = q.y-welcomeLatitude(f)-.29f*q.x*q.x+.12f*q.x+.095f*sin(4.4f*q.x-.26f*t);
    float front = saturate(1.f-abs(band+.28f*(bank-.5f))*2.52f);
    float3 n = f.eye.xyz-ray*(dot(f.eye.xyz,ray)+limb);
    float light = smoothstep(-.38f,.6f,dot(n,f.sun.xyz));
    float skyLight = .17f+.48f*limb+.24f*light+.20f*field;
    if (w.x+w.y>0.f) {
        float lee = clouds.sample(tile,coord+float2(.002f,.006f)).r;
        float tops = saturate(field+1.35f*(bank-lee)-.36f*band);
        float mass = smoothstep(.24f,1.f,front+.93f*(field-.5f));
        float3 deck = float3(.54f,.69f,.91f)*(.21f+2.3f*tops*tops);
        float3 snow = mix(float3(.01f,.028f,.059f)*skyLight,deck*(.62f+.38f*light),mass*.87f);
        color += w.x*snow;
        opacity += w.x*(.19f+.71f*mass);
        float3 storm = mix(float3(.006f,.012f,.041f)*skyLight,deck*float3(.085f,.092f,.18f),mass);
        if (w.y*m.timing.y>0.f) {
            float2 d = float2((q.x-m.timing.z)*m.timing.w,q.y-welcomeLatitude(f)+.15f);
            float glow = exp2(-13.f*dot(d*float2(.79f,1.44f),d*float2(.79f,1.44f)));
            float core = welcomeBolt(d,1.f/min(f.screen.x,f.screen.y));
            float pulse = m.timing.y*(glow*(.08f+.76f*mass*tops)+core*5.f);
            storm += float3(.46f,.57f,1.4f)*pulse;
        }
        color += w.y*storm;
        opacity += w.y*(.51f+.41f*mass);
    }
    if (w.z>0.f) {
        // Heat rises fastest over land. Displace only its isotherms, never
        // the limb, with the same horizon compression as the cloud fronts.
        float heat = clouds.sample(tile,float2(uv.x*.55f,uv.y*.96f+.14f*t)).r;
        float wave = sin(63.f*q.y+5.2f*t+4.f*bank+2.f*heat);
        float2 distortion = float2(heat-.5f,.40f*wave)*.002f*limb;
        float2 ll = lonLat(n)+distortion;
        float sea = relief.sample(earth,ll,gradient2d(seamless(dfdx(ll)),seamless(dfdy(ll)))).b;
        float land = 1.f-smoothstep(.02f,.98f,sea);
        float hot = saturate(.31f*front+.54f*field+.28f*heat+.045f*wave);
        float3 amber = mix(float3(.27f,.024f,.004f),float3(.90f,.22f,.012f),hot*hot);
        float rim = (1.f-limb)*(1.f-limb);
        float energy = .04f+.16f*front+.48f*land+.36f*rim;
        color += w.z*amber*energy*(.69f+.42f*light);
        opacity += w.z*(.14f+.18f*hot+.14f*land);
    }
    if (w.w>0.f) {
        float rime = smoothstep(.71f,1.13f,field+.49f*(1.f-limb));
        float3 frost = float3(.005f,.036f,.119f)*skyLight+rime*float3(.23f,.57f,.73f);
        color += w.w*frost*(.72f+.44f*light);
        opacity += w.w*(.32f+.38f*rime);
    }
    return half4(half3(color),half(opacity));
}

struct WelcomeMark {
    float4 position [[position]];
    float2 uv;
    float4 style [[flat]]; // strength, species, depth, curvature
};

vertex WelcomeMark welcomeSeed(uint corner [[vertex_id]], uint id [[instance_id]],
                               constant Frame &f [[buffer(0)]],
                               constant WelcomeFrame &m [[buffer(1)]]) {
    // Bounded, repeatable seeds. No simulation buffers or per-frame uploads.
    uint kind = id<160 ? 0 : id<428 ? 1 : 3;
    float alpha = m.weights[kind];
    if (alpha<=0.f) return {float4(-2,-2,0,1),float2(0),float4(0)};
    uint s = id*4;
    float4 seed = float4(shower::random(s+1),shower::random(s+2),shower::random(s+3),shower::random(s+4));
    float t = m.timing.x;
    float speed = .65f+.67f*seed.z;
    float2 q = 2.f*seed.xy-1.f;
    float angle, curve = 0.f;
    float2 size;
    if (kind==3) {
        q.x = 2.3f*(fract(seed.x+t*.29f*speed)-.5f);
        float a = 4.f*q.x+1.12f*seed.y+.8f;
        q.y = welcomeLatitude(f)+.24f*q.x*q.x+.16f*sin(a)+1.29f*(seed.y-.46f);
        angle = atan(.48f*q.x+.64f*cos(a));
        size = float2(.064f+.19f*seed.z,.086f);
        curve = (.24f-1.28f*sin(a))*size.x*size.x/size.y;
        alpha *= .29f+.71f*seed.w;
    } else {
        bool snow = kind==0;
        float y = fract(seed.y+t*speed*(snow ? .19f : .87f));
        q.y = 1.66f*(y-.42f)+welcomeLatitude(f);
        q.x += snow ? .078f*sin(t*speed*2.f+seed.x*9.f) : -.32f*(y-.5f);
        float depth = seed.z*seed.z*seed.z;
        angle = snow ? seed.x*6.f+(seed.w-.5f)*t : .19f;
        size = snow ? float2(.005f+.035f*depth) : float2(.0025f+.002f*depth,.018f+.044f*depth);
        alpha *= smoothstep(0.f,.14f,y)*(1.f-smoothstep(.72f,1.f,y));
    }
    float front = 1.f-dot(q,q);
    alpha *= smoothstep(0.f,kind==3 ? .48f : .21f,front);
    if (alpha<=0.f) return {float4(-2,-2,0,1),float2(0),float4(0)};
    float3 axis = -normalize(f.eye.xyz);
    float2 v = q/length(f.eye.xyz);
    float3 ray = axis*sqrt(max(0.f,1.f-dot(v,v))) + f.right.xyz*v.x-cross(f.right.xyz,axis)*v.y;
    float2 center = f.geometry.xy+float2(dot(ray,f.right.xyz),-dot(ray,f.up.xyz))
                    *(f.screen.z/max(.01f,dot(ray,f.forward.xyz)));
    float2 uv = float2(corner&1,corner>>1)*2.f-1.f;
    float2 a = float2(cos(angle),sin(angle));
    float2 offset = a*uv.x*size.x+float2(-a.y,a.x)*uv.y*size.y;
    float2 xy = (center+offset*min(f.screen.x,f.screen.y)*.467f)/f.screen.xy;
    return {float4(2.f*xy.x-1.f,1.f-2.f*xy.y,0,1),uv,float4(alpha,kind,seed.z,curve)};
}

fragment half4 welcomeMark(WelcomeMark mark [[stage_in]], constant Frame &f [[buffer(0)]]) {
    float2 uv = mark.uv;
    float3 color = float3(1.7f,2.2f,2.6f);
    float alpha = mark.style.x;
    if (mark.style.y==0.f) {
        float2 a = abs(uv);
        if (a.x < 1.732f*a.y) a = abs(float2(.5f*a.x+.866f*a.y,.866f*a.x-.5f*a.y));
        // Six arms with short side branches on near flakes, soft motes behind.
        float branch = abs(a.y-abs(a.x-.40f))+.8f*max(0.f,a.y-.20f);
        float d = max(a.x-.84f,min(a.y,branch));
        float aa = max(.04f,fwidth(d)*.5f);
        float star = 1.f-smoothstep(.07f-aa,.07f+aa,d);
        alpha *= mix(1.f-smoothstep(.02f,.83f,dot(uv,uv)),star,smoothstep(.55f,.75f,mark.style.z));
    } else if (mark.style.y==1.f) {
        alpha *= .57f*(1.f-abs(uv.x))*smoothstep(-1.f,.6f,uv.y);
        color = float3(.38f,.63f,1.f);
    } else {
        float t = 1.f-uv.x*uv.x;
        float y = abs(uv.y-mark.style.w*uv.x*uv.x);
        alpha *= .79f*t*(1.f-smoothstep(0.f,.044f+.051f*t,y));
        color = float3(.50f,1.33f,1.64f);
    }
    // Fade the tip as well as the seed at the limb, including long gusts.
    float2 p = (mark.position.xy-f.geometry.xy)/f.screen.z;
    float3 ray = normalize(f.forward.xyz+f.right.xyz*p.x-f.up.xyz*p.y);
    float b = max(-dot(f.eye.xyz,ray),0.f);
    alpha *= smoothstep(.001f,.085f,1.f-dot(f.eye.xyz,f.eye.xyz)+b*b);
    return half4(half3(alpha*color),half(alpha));
}
