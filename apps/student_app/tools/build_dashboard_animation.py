"""Add a joint-animated playful running loop without changing the source models."""
import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def multiply(a, b):
    x, y, z, w = a
    X, Y, Z, W = b
    return [w*X+x*W+y*Z-z*Y, w*Y-x*Z+y*W+z*X,
            w*Z+x*Y-y*X+z*W, w*W-x*X-y*Y-z*Z]


for character_index, character in enumerate(('rizal', 'gabriela', 'andres', 'melchora')):
    source = ROOT / f'assets/models/{character}_lineup2.glb'
    raw = source.read_bytes()
    size = struct.unpack_from('<I', raw, 12)[0]
    doc = json.loads(raw[20:20+size])
    binary_start = 20 + size
    binary_size = struct.unpack_from('<I', raw, binary_start)[0]
    binary = bytearray(raw[binary_start+8:binary_start+8+binary_size])

    def accessor(values, kind, width):
        while len(binary) % 4:
            binary.append(0)
        start = len(binary)
        flattened = [v for row in values for v in row]
        binary.extend(struct.pack('<'+'f'*len(flattened), *flattened))
        view = len(doc['bufferViews'])
        doc['bufferViews'].append({'buffer': 0, 'byteOffset': start,
                                  'byteLength': len(flattened)*4})
        result = {'bufferView': view, 'componentType': 5126,
                  'count': len(values), 'type': kind}
        if width == 1:
            result.update(min=[min(flattened)], max=[max(flattened)])
        index = len(doc['accessors'])
        doc['accessors'].append(result)
        return index

    times = [i / 30 for i in range(121)]
    time_index = accessor([[t] for t in times], 'SCALAR', 1)
    clip = {'name': 'PlayfulRun', 'samplers': [], 'channels': []}
    animated = []
    for index, node in enumerate(doc['nodes']):
        name = node.get('name', '').lower()
        if name not in ('arm_l', 'arm_r', 'leg_l', 'leg_r', 'head', 'torso'):
            continue
        animated.append(name)
        rest = node.get('rotation', [0, 0, 0, 1])
        rotations = []
        for t in times:
            t = (t + character_index * .65) % 4
            stride = math.sin(2*math.pi*2*t)
            wave = math.sin(math.pi*max(0, min(1, (t-2.4)/1.2)))**2 if t >= 2.4 else 0
            x = z = 0
            if name.startswith('leg'):
                x = .65 * stride * (1 if name.endswith('_l') else -1)
            elif name.startswith('arm'):
                x = .48 * stride * (-1 if name.endswith('_l') else 1)
                if name == 'arm_r':
                    z = wave * (1.0 + .2*math.sin(2*math.pi*4*t))
            elif name == 'head':
                z = .09*math.sin(2*math.pi*t)
            elif name == 'torso':
                z = .04*stride
            rotation = multiply([math.sin(x/2), 0, 0, math.cos(x/2)],
                                [0, 0, math.sin(z/2), math.cos(z/2)])
            rotations.append(multiply(rest, rotation))
        output = accessor(rotations, 'VEC4', 4)
        sampler = len(clip['samplers'])
        clip['samplers'].append({'input': time_index, 'output': output,
                                 'interpolation': 'LINEAR'})
        clip['channels'].append({'sampler': sampler,
                                 'target': {'node': index, 'path': 'rotation'}})
    assert len(animated) in (4, 6), (character, animated)
    doc.setdefault('animations', []).append(clip)
    doc['buffers'][0]['byteLength'] = len(binary)
    encoded = json.dumps(doc, separators=(',', ':')).encode()
    encoded += b' ' * (-len(encoded) % 4)
    binary.extend(b'\0' * (-len(binary) % 4))
    result = struct.pack('<III', 0x46546c67, 2, 28+len(encoded)+len(binary))
    result += struct.pack('<II', len(encoded), 0x4e4f534a)+encoded
    result += struct.pack('<II', len(binary), 0x004e4942)+binary
    destination = ROOT / f'assets/models/{character}_dashboard.glb'
    destination.write_bytes(result)
    print(destination.name, 'PlayfulRun:', len(times), 'frames,', len(animated), 'joints')

# One scene and one renderer for all four companions on mobile.
keys = ('nodes', 'meshes', 'materials', 'skins', 'accessors', 'bufferViews')
lineup = {key: [] for key in keys}
lineup.update(asset={'version': '2.0', 'generator': 'EduLearn dashboard lineup'},
              scene=0, scenes=[{'nodes': []}], extensionsUsed=['KHR_materials_specular'])
data = bytearray()
animation = {'name': 'PlayfulRun', 'samplers': [], 'channels': []}
for order, character in enumerate(('rizal', 'gabriela', 'andres', 'melchora')):
    raw = (ROOT / f'assets/models/{character}_dashboard.glb').read_bytes()
    size = struct.unpack_from('<I', raw, 12)[0]
    source = json.loads(raw[20:20+size])
    offsets = {key: len(lineup[key]) for key in keys}
    byte_offset = len(data)
    length = struct.unpack_from('<I', raw, 20+size)[0]
    data.extend(raw[28+size:28+size+length])
    for view in source['bufferViews']:
        view['byteOffset'] = view.get('byteOffset', 0) + byte_offset
    for value in source['accessors']:
        if 'bufferView' in value:
            value['bufferView'] += offsets['bufferViews']
        if 'sparse' in value:
            for part in ('indices', 'values'):
                value['sparse'][part]['bufferView'] += offsets['bufferViews']
    bounds = []
    for mesh in source['meshes']:
        for primitive in mesh['primitives']:
            bounds.append(source['accessors'][primitive['attributes']['POSITION']])
            primitive['attributes'] = {k: v+offsets['accessors'] for k, v in primitive['attributes'].items()}
            if 'targets' in primitive:
                primitive['targets'] = [{k: v+offsets['accessors'] for k, v in target.items()} for target in primitive['targets']]
            if 'indices' in primitive:
                primitive['indices'] += offsets['accessors']
            if 'material' in primitive:
                primitive['material'] += offsets['materials']
    for skin in source['skins']:
        skin['joints'] = [j+offsets['nodes'] for j in skin['joints']]
        if 'skeleton' in skin:
            skin['skeleton'] += offsets['nodes']
        skin['inverseBindMatrices'] += offsets['accessors']
    for node in source['nodes']:
        if 'children' in node:
            node['children'] = [n+offsets['nodes'] for n in node['children']]
        if 'mesh' in node:
            node['mesh'] += offsets['meshes']
        if 'skin' in node:
            node['skin'] += offsets['skins']
    for key in keys:
        lineup[key].extend(source[key])
    low = [min(b['min'][axis] for b in bounds) for axis in range(3)]
    high = [max(b['max'][axis] for b in bounds) for axis in range(3)]
    scale = .9 / (high[1]-low[1])
    group = len(lineup['nodes'])
    lineup['nodes'].append({
        'name': character+' dashboard group',
        'children': [n+offsets['nodes'] for n in source['scenes'][source.get('scene', 0)]['nodes']],
        'scale': [scale]*3,
        'translation': [(order-1.5)*.82-(low[0]+high[0])/2*scale,
                        -low[1]*scale, -(low[2]+high[2])/2*scale],
    })
    lineup['scenes'][0]['nodes'].append(group)
    clip = next(a for a in source['animations'] if a['name'] == 'PlayfulRun')
    sampler_offset = len(animation['samplers'])
    for sampler in clip['samplers']:
        sampler['input'] += offsets['accessors']
        sampler['output'] += offsets['accessors']
    for channel in clip['channels']:
        channel['sampler'] += sampler_offset
        channel['target']['node'] += offsets['nodes']
    animation['samplers'].extend(clip['samplers'])
    animation['channels'].extend(clip['channels'])
lineup['animations'] = [animation]
lineup['buffers'] = [{'byteLength': len(data)}]
encoded = json.dumps(lineup, separators=(',', ':')).encode()
encoded += b' ' * (-len(encoded) % 4)
data.extend(b'\0' * (-len(data) % 4))
result = struct.pack('<III', 0x46546c67, 2, 28+len(encoded)+len(data))
result += struct.pack('<II', len(encoded), 0x4e4f534a)+encoded
result += struct.pack('<II', len(data), 0x004e4942)+data
(ROOT / 'assets/models/dashboard_lineup.glb').write_bytes(result)
print('dashboard_lineup.glb: four characters, one scene, staggered animation')
