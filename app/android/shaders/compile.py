#!/usr/bin/env python3
"""Lower this app's four production Metal libraries to one SPIR-V module per stage.

This is a deliberately small source adapter, not a general Metal parser.
Unknown resources fail here. The actual rendering functions belong in assets/shaders.
Generated HLSL is left alongside the build outputs for diagnostics.
"""
from pathlib import Path
import argparse
from concurrent.futures import ThreadPoolExecutor
import re
import shutil
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[2] / 'assets/shaders'
LIBRARIES = ('Earth', 'CityBars', 'CityWeather', 'Cast')
BUFFERS = {
    'f': 32, 'tiles': 33, 'table': 34, 'atlasPages': 35, 'cities': 36,
    'bars': 36, 'air': 37, 'indices': 38, 'segment': 39, 'l': 40,
    'points': 41, 'quads': 42, 'alpha': 43, 'opacity': 44, 'options': 45,
    'bounds': 46, 'c': 47, 'bones': 48, 'mesh': 49, 'deltas': 50, 'bands': 51,
}
SAMPLERS = ['worldAniso', 'smoothClamp', 'tileAniso', 'smoothRepeat', 'smoothBorder', 'worldLinear']
VARYINGS = {'CityVertex', 'Streak', 'BarVertex', 'DuelVertex', 'DuelText', 'CloudRay',
            'Patch', 'Particle', 'Frost', 'ToyFragment', 'ShadowVertex'}
HEADER = r"""
#pragma pack_matrix(row_major)
#define M_PI_F 3.14159265358979323846f
#define mix lerp
#define fract frac
#define powr pow
#define dfdx ddx
float atanh(float x) { return .5f*log((1.f+x)/(1.f-x)); }
#define dfdy ddy
float copysign(float a, float b) { return b < 0 ? -abs(a) : abs(a); }
float3 copysign(float3 a, float3 b) { return abs(a) * (step(0,b)*2-1); }
float4 unpack_unorm4x8_to_float(uint x) { return float4(x&255, (x>>8)&255, (x>>16)&255, x>>24)/255.f; }
uint4 unpackBytes(uint x) { return uint4(x&255, (x>>8)&255, (x>>16)&255, x>>24); }
float2 dims(Texture2D<float4> tex) { uint w,h; tex.GetDimensions(w,h); return float2(w,h); }
"""
HEADER += ''.join(f'[[vk::binding({i})]] SamplerState {s};\n' for i, s in enumerate(SAMPLERS, 21))


def matching(text, start):
    left = text[start]
    right = {'(': ')', '{': '}'}[left]
    depth = 1
    for i in range(start + 1, len(text)):
        depth += (text[i] == left) - (text[i] == right)
        if depth == 0:
            return i
    raise ValueError(text[start:start+100])


def arguments(text):
    result = []
    start = depth = 0
    for i, c in enumerate(text):
        depth += (c in '([') - (c in ')]')
        if c == ',' and not depth:
            result.append(text[start:i].strip())
            start = i+1
    return result + [text[start:].strip()]


def sampler(spec):
    if 'max_anisotropy' in spec:
        return 'tileAniso'
    if 'clamp_to_zero' in spec:
        return 'smoothBorder'
    if 's_address' in spec:
        return 'worldLinear'
    return 'smoothRepeat' if 'repeat' in spec else 'smoothClamp'


def image_calls(text):
    samplers = {'screenSampler': 'smoothClamp'}
    for name, spec in re.findall(r'constexpr sampler (\w+)\(([^;]+)\);', text):
        samplers[name] = sampler(spec)
    text = re.sub(r'constexpr sampler \w+\([^;]+\);', '', text)
    text = text.replace('pages[i].sample(earth,px,', 'pages.sample(earth,float3(px,i),')
    while match := re.search(r'(\w+)\.sample\(', text):
        end = matching(text, match.end()-1)
        tex = match[1]
        state, uv, *opts = arguments(text[match.end():end])
        state = samplers.get(state, state)
        if tex == 'atlas':
            uv = 'float3(' + uv + ',' + opts.pop(0) + ')'
        if not opts:
            call = f'{tex}.Sample({state},{uv})'
        elif opts[0].startswith('level('):
            call = f'{tex}.SampleLevel({state},{uv},{opts[0][6:-1]})'
        elif opts[0].startswith('gradient2d('):
            call = f'{tex}.SampleGrad({state},{uv},{opts[0][11:-1]})'
        else:
            g = opts[0]
            call = f'{tex}.SampleGrad({state},{uv},{g}.xy,{g}.zw)'
        text = text[:match.start()] + call + text[end+1:]
    text = re.sub(r'auto (\w+) = gradient2d\(', r'float4 \1 = float4(', text)
    text = re.sub(r'float2\((\w+)\.get_width\(\),\s*\1.get_height\(\)\)', r'dims(\1)', text)
    text = re.sub(r'(\w+)\.read\((uint2\([^()]+\)|\w+)\)', r'\1.Load(int3(\2,0))', text)
    return text


def port(text, result=None):
    text = image_calls(text)
    # Metal stores columns. Read these as HLSL rows and multiply on the left.
    # Constructors and indexing then consume exactly the same four-tuples.
    text = text.replace('float3x3(cross(b,d),cross(d,a),cross(a,b))*n',
                        'mul(n,float3x3(cross(b,d),cross(d,a),cross(a,b)))')
    pattern = r'\b(banks|heads|wisps|streaks|cells|axes|inv|frame|studioAxes|c\.model|m)\s*\*\s*'
    pos = 0
    while match := re.search(pattern, text[pos:]):
        start, arg = pos+match.start(), pos+match.end()
        scalar = re.match(r'[\w.]*', text[arg:])[0]
        end = arg + len(scalar)
        if end < len(text) and text[end] == '(':
            end = matching(text, end)+1
        # The matrix m appears in the skinned position calculation only.
        if match[1] == 'm' and scalar != 'float4':
            pos = end
            continue
        term = f'mul({text[arg:end]}, {match[1]})'
        text = text[:start] + term + text[end:]
        pos = start + len(term)
    text = re.sub(r'constant (\w+)\s*&', r'\1 ', text)
    text = re.sub(r'array<texture2d<float>,6>|texture2d_array<float>', 'Texture2DArray<float4>', text)
    text = re.sub('texture2d<(float|half)>', 'Texture2D<float4>', text)
    text = re.sub(r'depth2d<float(?:,\s*access::read)?>', 'Texture2D<float>', text)
    text = re.sub('texture3d<half>', 'Texture3D<float4>', text)
    text = re.sub(r'\b(?:device const|constant) (\w+) \*', r'StructuredBuffer<\1> ', text)
    text = text.replace('sampler earth', 'SamplerState earth')
    text = re.sub(r'as_type<uint3?>', 'asuint', text)
    text = re.sub(r'\bhalf([234]?)\b', r'float\1', text)
    text = re.sub(r'(?<=[0-9.])h\b', 'f', text)
    text = text.replace('0x1.0p-24f', '(1.f/16777216.f)')
    text = re.sub(r'\b(constant|constexpr)\b', 'static const', text)
    text = text.replace('discard_fragment()', 'discard')
    text = text.replace('ToyFragment hidden = {};', 'ToyFragment hidden = (ToyFragment)0;')
    text = re.sub(r'\b(point|line|out|sample|linear|matrix|vector|uniform|shared|triangle|precise|namespace|noise)\b',
                  r'fw_\1', text)
    if result:
        # HLSL needs a named result for struct list initialization.
        text = re.sub(r'return\s*\{([^{}]+)\};', r'{ ' + result + r' item = {\1}; return item; }', text)
    return text


def io_struct(match):
    name, body = match.groups()
    if name not in VARYINGS and '[[' not in body:
        return match[0]
    fields = []
    index = 0
    for field in body.split(';'):
        if not field.strip():
            continue
        info = field.split('[[')
        kind, names = info[0].strip().split(maxsplit=1)
        annotation = info[-1]
        for var in names.split(','):
            attr = ''
            if 'position' in annotation and len(info) > 1:
                sem = 'SV_Position'
            elif 'color(' in annotation:
                sem = 'SV_Target' + re.search(r'color\((\d)\)', annotation)[1]
            elif 'depth(' in annotation:
                sem = 'SV_Depth'
            else:
                sem = f'TEXCOORD{index}'
                attr = f'[[vk::location({index})]] ' + ('nointerpolation ' if 'flat' in annotation else '')
                index += 1
            fields.append(f'    {attr}{kind} {var.strip()} : {sem};')
    return f'struct {name} {{\n' + '\n'.join(fields) + '\n};'


def library():
    common, entries = [], {}
    for source in LIBRARIES:
        text = (ROOT / (source+'.metal')).read_text()
        text = re.sub(r'#ifdef CAST_STUDY.*?#endif', '', text, flags=re.S)
        text = re.sub(r'namespace shower \{|\} // namespace shower|\[\[host_name.*?\]\]', '', text)
        text = re.sub(r'//[^\n]*|#include.*|using namespace metal;', '', text)
        text = re.sub(r'struct (\w+)\s*\{([^{}]+)\};', io_struct, text)
        text = text.replace('packed_float3 ', 'float3 ').replace('uchar4 ', 'uint4 ')
        text = re.sub(r'constant bool (\w+) \[\[function_constant\(\d\)\]\];',
                      lambda m: 'static const bool '+m[1]+' = '+str(m[1] in ('withGeometry', 'distantGround')).lower()+';', text)
        last = 0
        for m in re.finditer(r'(?m)^(?:(kernel|vertex|fragment) )?(\w+) (\w+)\(([^;{}]*)\)\s*\{', text):
            if m.start() < last:
                continue
            common.append(port(text[last:m.start()]))
            stage, result, name, params = m.groups()
            last = matching(text, m.end()-1)+1
            body = text[m.end():last-1]
            if stage:
                entries[name] = stage, result, params, body
            else:
                common.append(port(text[m.start():last], result))
        common.append(port(text[last:]))
    return HEADER + '\n'.join(common), entries


def stage_code(name, stage, result, params, body):
    inputs, resources = [], []
    # Only the production rig is built. The simulator's VAT study has no runtime asset.
    if name == 'castVertex':
        body = re.sub(r'if \(bakedCast\) \{.*?\} else \{', '{', body, flags=re.S)
        body = body.replace('CastVertex v = mesh[i];', '''
    uint offset = i * 48;
    CastVertex v;
    v.position = asfloat(mesh.Load3(offset));
    v.normal = asfloat(mesh.Load3(offset+12));
    v.uv = asfloat(mesh.Load2(offset+24));
    v.joints = unpackBytes(mesh.Load(offset+32));
    v.weights = unpackBytes(mesh.Load(offset+36));
    v.color = unpackBytes(mesh.Load(offset+40));
    v.surface = unpackBytes(mesh.Load(offset+44));''')
        body = body.replace('float3(deltas[k*uint(c.mesh.x)+i])',
                            'asfloat(deltas.Load3((k*uint(c.mesh.x)+i)*12))')
    params = params.replace('array<texture2d<float>,6>', 'texture2d_array<float>')
    params = re.sub(r',\s*access::(read|write)', '', params)
    for arg in arguments(params):
        decl, mark = arg.split('[[')
        decl = decl.strip()
        key = re.search(r'(\w+)$', decl)[1]
        mark = mark[:-2]
        semantic = {'vertex_id': 'SV_VertexID', 'instance_id': 'SV_InstanceID', 'position': 'SV_Position'}
        if mark in semantic:
            inputs.append(decl + ' : ' + semantic[mark])
        elif mark == 'stage_in':
            inputs.append(decl)
        elif mark == 'thread_position_in_grid':
            continue
        elif mark.startswith('sampler('):
            resources.append('#define earth worldAniso')
        elif mark.startswith('texture('):
            if key in ('motion', 'normals', 'out', 'volume') and (stage == 'kernel' or 'bakedCast' in mark):
                continue
            binding = int(re.search(r'texture\((\d+)\)', mark)[1])
            resources.append(f'[[vk::binding({binding})]] {port(decl)};')
        elif mark.startswith('buffer('):
            if name == 'cloudOptics' and key == 'row':
                # Vulkan's fragment position already includes the band's
                # origin. Metal dispatches start at zero for every band.
                continue
            slot = BUFFERS[key]
            if key in ('mesh', 'deltas'):
                field = f'ByteAddressBuffer {key};'
            elif '*' in decl:
                field = port(decl) + ';'
            else:
                field = f'cbuffer Params{slot} {{ {port(decl)}; }};'
            resources.append(f'[[vk::binding({slot})]] {field}')
        else:
            raise ValueError(arg)
    prefix = ''
    suffix = ''
    if name in ('sunlight', 'cloudOptics'):
        # Full-screen writes to the real output format (RGBA16F or R8) work
        # even on GPUs without typed storage support for the image format.
        inputs.append('float4 pixel : SV_Position')
        stage, result = 'fragment', 'float4'
        coords = ('uint2 tileID = uint2(pixel.xy); const uint row = 0;'
                  if name == 'cloudOptics' else 'uint2 tid = uint2(pixel.xy);')
        body = coords + '\n' + body
        body = body.replace('float2(out.get_width()-1, out.get_height()-1)', 'float2(383,95)')
        body = re.sub(r'out.write\((.*),tid\);\s*(?:return;)?', r'return \1;\n', body)
    if name == 'buildCloud':
        inputs.append('uint3 gid : SV_DispatchThreadID')
        inputs.append('uint lane : SV_GroupIndex')
        resources.append('[[vk::binding(27)]] RWByteAddressBuffer volume;')
        resources.append('groupshared uint voxel[128];')
        # Vulkan guarantees only 128 total invocations per workgroup.
        prefix = '[numthreads(8,8,2)]\n'
        body = body.replace('float3(volume.get_width(),volume.get_height(),volume.get_depth())', 'float3(128,96,48)')
        # Pack four adjacent x samples before the copy to the same R8 volume
        # Metal samples. This avoids both typed R8 stores and float filtering.
        body = body.replace('volume.write(half4(half(density)),gid);', '''
    voxel[lane] = uint(round(saturate(density)*255.0));
    GroupMemoryBarrierWithGroupSync();
    if ((lane & 3u) == 0u) {
        uint packed = voxel[lane] | (voxel[lane+1]<<8) | (voxel[lane+2]<<16) | (voxel[lane+3]<<24);
        volume.Store(gid.x+128u*(gid.y+96u*gid.z),packed);
    }''')
    if result in ('float4', 'half4'):
        suffix = ' : SV_Position' if stage == 'vertex' else ' : SV_Target0'
        result = 'float4'
    signature = prefix + result + ' main(' + ', '.join(inputs) + ')' + suffix
    return stage, '\n'.join(resources) + '\n' + signature + ' {\n' + port(body, result) + '\n}\n'


def bindings(data):
    # SPIR-V OpDecorate Binding after dead-resource elimination. These
    # masks keep mobile descriptor sets within per-stage hardware limits.
    words = struct.unpack('<%dI' % (len(data)//4), data)
    assert words[0] == 0x07230203
    i = 5
    result = 0
    while i < len(words):
        op, count = words[i] & 65535, words[i] >> 16
        assert count
        if op == 71 and words[i+2] == 33:
            result |= 1 << words[i+3]
        i += count
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--glslc', default='glslc')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('only', nargs='*')
    args = parser.parse_args()
    tools = Path(shutil.which(args.glslc) or args.glslc).parent
    validator = shutil.which('spirv-val', path=str(tools)) or shutil.which('spirv-val')
    if 'shader-tools' in tools.parts and not validator:
        parser.error('NDK spirv-val is required alongside glslc')
    args.out.mkdir(parents=True, exist_ok=True)
    common, entries = library()
    # glslc specializes the same Metal function constants at build time.
    # This removes unused attachments and resources from each descriptor mask.
    variants = {
        'skyOnly': ('skyPass', {'distantGround': False}),
        'skyTransition': ('skyPass', {'separateDeck': True}),
        'prepare': ('planet', {'prepareScenery': True, 'withGeometry': False}),
        'maskedCity': ('cityFragment', {'behindCast': True}),
        'maskedText': ('duelTextFragment', {'behindCast': True}),
        'maskedPrevious': ('previousView', {'behindCast': True}),
    }

    def build(name):
        entry, toggles = variants.get(name, (name, {}))
        stage, code = stage_code(entry, *entries[entry])
        # Older NDK glslc retains even never-written fields of a returned
        # struct. Express Metal's conditional output ABI explicitly so those
        # locations cannot escape to a subpass without the attachment.
        fields = {
            'planet': ('radiance', 'depth'),
            'prepare': ('radiance', 'height'),
            'skyPass': ('light', 'air', 'path'),
            'skyOnly': ('light', 'air', 'path'),
        }.get(name)
        if fields:
            result = entries[entry][1]
            code = code.replace(result + ' main(', result + ' shade(')
            code += 'struct Outputs {\n'
            for index, key in enumerate(fields):
                code += ('float depth : SV_Depth;\n' if key == 'depth' else
                         f'float4 {key} : SV_Target{index};\n')
            code += '};\nOutputs main(float4 pixel : SV_Position) {\n'
            code += f'    {result} value = shade(pixel);\n    Outputs colors;\n'
            code += ''.join(f'    colors.{key} = value.{key};\n' for key in fields)
            code += '    return colors;\n}\n'
        source = common
        for constant, value in toggles.items():
            source, n = re.subn(r'static const bool '+constant+r' = (true|false);',
                                f'static const bool {constant} = {str(value).lower()};', source)
            if n != 1:
                raise ValueError(f'Missing Metal specialization {constant}')
        src = args.out / (name+'.hlsl')
        spv = args.out / (name+'.spv')
        src.write_text(source + '\n' + code)
        stage = {'kernel': 'compute'}.get(stage, stage)
        command = [args.glslc, '-x', 'hlsl', '-fshader-stage='+stage, '--target-env=vulkan1.1',
                   '-O', str(src), '-o', str(spv)]
        proc = subprocess.run(command, capture_output=True, text=True)
        if proc.returncode:
            raise ValueError(proc.stderr)
        if validator:
            subprocess.run([validator, '--target-env', 'vulkan1.1', str(spv)], check=True)
        data = spv.read_bytes()
        return name, bindings(data), data

    with ThreadPoolExecutor(max_workers=6) as workers:
        outputs = list(workers.map(build, args.only or [*entries, *variants]))
    if not args.only:
        with (args.out / 'shaders.inc').open('w') as dest:
            print('// Generated from app/assets/shaders. Do not edit.', file=dest)
            for name, mask, data in outputs:
                print(f'static const uint32_t {name}[] = {{', file=dest)
                words = struct.unpack('<%dI' % (len(data)//4), data)
                for i in range(0, len(words), 12):
                    print(','.join(map(str, words[i:i+12])) + ',', file=dest)
                print('};', file=dest)
            print('static const Module modules[] = {', file=dest)
            for name, mask, _ in outputs:
                print(f'  {{"{name}", {name}, sizeof({name}), {mask}ULL}},', file=dest)
            print('};', file=dest)
    print(f'{len(outputs)} stages, {sum(len(t[2]) for t in outputs)} bytes of SPIR-V')


if __name__ == '__main__':
    main()
