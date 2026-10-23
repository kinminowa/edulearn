"""Versioned, rig-preserving illustrated Rizal pilot. Never changes the source blend."""
import bpy, math, json, struct, sys
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/models'
character = sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else 'rizal'
assert character in ('rizal','gabriela','andres','melchora')
bpy.ops.wm.open_mainfile(filepath=str(OUT/f'{character}_lineup2_Animated.blend'))
scene = bpy.context.scene
scene.frame_set(1)
# The source raised-arm pivots are at the outer forearm. Complete the missing
# upper sleeve with a two-bone bridge, so it stays attached while gesturing.
if character in ('andres','melchora'):
    rig = next(o for o in scene.objects if o.type == 'ARMATURE')
    side = -1 if character == 'andres' else 1
    arm = 'arm_r' if side < 0 else 'arm_l'
    forearm = next(o for o in scene.objects if o.type=='MESH' and o.name.lower().endswith('_'+arm))
    start = Vector((side*.17,0,.315 if side < 0 else .35))
    candidates=[forearm.matrix_world @ v.co for v in forearm.data.vertices]
    closest=min(candidates,key=lambda p:(p-start).length)
    center=sum(candidates,Vector())/len(candidates)
    end=closest+(center-closest).normalized()*.025
    direction = (end-start).normalized()
    u = Vector((0,1,0)); v = direction.cross(u).normalized()
    vertices=[]; faces=[]; segments=6; ring=12
    for j in range(segments+1):
        t=j/segments; center=start.lerp(end,t)
        for k in range(ring):
            angle=2*math.pi*k/ring
            vertices.append(center+.047*(math.cos(angle)*u+math.sin(angle)*v))
    for j in range(segments):
        for k in range(ring):
            a=j*ring+k;b=j*ring+(k+1)%ring
            faces.append((a,b,b+ring,a+ring))
    faces.extend([tuple(reversed(range(ring))),tuple(segments*ring+k for k in range(ring))])
    data=bpy.data.meshes.new('RaisedSleeveBridge');data.from_pydata(vertices,[],faces);data.update()
    obj=bpy.data.objects.new('RaisedSleeveBridge',data);scene.collection.objects.link(obj)
    mat=next(m for m in forearm.data.materials if m.name.startswith('MAT_Shirt' if side<0 else 'MAT_Blouse'))
    data.materials.append(mat)
    torso_group=obj.vertex_groups.new(name='torso');arm_group=obj.vertex_groups.new(name=arm)
    for j in range(segments+1):
        indices=list(range(j*ring,(j+1)*ring));t=j/segments
        torso_group.add(indices,1-t,'REPLACE');arm_group.add(indices,t,'REPLACE')
    modifier=obj.modifiers.new('FollowRig','ARMATURE');modifier.object=rig
    for p in data.polygons:p.use_smooth=True
meshes = [o for o in scene.objects if o.type == 'MESH']
# Head/hair share the neck pivot. Reshape mesh and every facial morph together,
# leaving joint names and animation transforms intact (roughly 47% head height).
for obj in meshes:
    if obj.name.endswith(('_Head','_Hair')):
        if obj.data.shape_keys:
            for key in obj.data.shape_keys.key_blocks:
                for v in key.data: v.co *= .86
        else:
            for v in obj.data.vertices: v.co *= .86

def flat_material(name, color):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color[:3], 1)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    emission = nodes.new('ShaderNodeEmission')
    emission.inputs['Color'].default_value = (*color[:3], 1)
    emission.inputs['Strength'].default_value = 1
    mat.node_tree.links.new(emission.outputs[0], out.inputs['Surface'])
    mat.use_backface_culling = name == 'Illustrated_Ink'
    return mat

ink = flat_material('Illustrated_Ink', (.009, .012, .015))
palette = {}
for obj in meshes:
    for m in obj.data.materials:
        if m.name not in palette:
            color = list(m.diffuse_color)
            # Softer warm skin, charcoal hair/suit; no specular or metallic glare.
            if m.name == 'MAT_Skin': color = [.94, .68, .46, 1]
            if m.name == 'MAT_Hair': color = [.025, .030, .040, 1]
            palette[m.name] = (flat_material('Illustrated_'+m.name, color),
                              flat_material('Illustrated_'+m.name+'_shade', [v*.70 for v in color[:3]]))
    original = list(obj.data.materials)
    material_indices = [p.material_index for p in obj.data.polygons]
    obj.data.materials.clear()
    for m in original:
        for variant in palette[m.name]: obj.data.materials.append(variant)
    for poly, idx in zip(obj.data.polygons, material_indices):
        name = original[idx].name
        # Deliberately broad color blocks; keep the face smooth and readable.
        shade = name in ('MAT_Suit','MAT_Vest','MAT_BookCover') and poly.normal.x > .8
        poly.material_index = idx*2 + int(shade)
    if obj.name.endswith(('_Body','_Hair','_Leg_L','_Leg_R','_Arm_L','_Arm_R')) or obj.name=='RaisedSleeveBridge':
        hull = obj.copy()
        hull.data = obj.data.copy()
        hull.name = obj.name+'_InkHull'
        scene.collection.objects.link(hull)
        hull.data.materials.clear()
        hull.data.materials.append(ink)
        normals = [v.normal.copy() for v in hull.data.vertices]
        for v, n in zip(hull.data.vertices, normals): v.co += n*.003
        if hull.data.shape_keys:
            for key in hull.data.shape_keys.key_blocks:
                for v, n in zip(key.data, normals): v.co += n*.003
        for p in hull.data.polygons:
            p.material_index = 0
            p.flip()
        hull.data.update()

# Retain joint names, skin weights, Greeting and facial animation channels.
bpy.ops.object.select_all(action='DESELECT')
for o in scene.objects:
    if o.type in ('MESH','ARMATURE','EMPTY'): o.select_set(True)
dest = OUT/f'{character}_illustrated_v1.glb'
bpy.ops.export_scene.gltf(filepath=str(dest),export_format='GLB',use_selection=True,
    export_animations=True,export_animation_mode='ACTIONS',export_yup=True)
# Make the cross-renderer material contract explicit. Blender exports emission
# as emissive PBR; here every material intentionally becomes glTF unlit.
raw = dest.read_bytes()
length = struct.unpack_from('<I',raw,12)[0]
doc = json.loads(raw[20:20+length])
binary = raw[20+length:]
for mat in doc['materials']:
    color = mat.pop('emissiveFactor',[0,0,0])
    mat['pbrMetallicRoughness'] = {'baseColorFactor':[*color,1],'metallicFactor':0,'roughnessFactor':1}
    mat.setdefault('extensions',{})['KHR_materials_unlit'] = {}
doc.setdefault('extensionsUsed',[]).append('KHR_materials_unlit')
animations = doc.get('animations',[])
if animations:
    greeting = {'name':'Greeting','samplers':[],'channels':[]}
    for animation in animations:
        offset = len(greeting['samplers'])
        greeting['samplers'].extend(animation['samplers'])
        for channel in animation['channels']:
            channel['sampler'] += offset
            greeting['channels'].append(channel)
    doc['animations'] = [greeting]
encoded = json.dumps(doc,separators=(',',':')).encode()
encoded += b' '*(-len(encoded)%4)
dest.write_bytes(struct.pack('<III',0x46546c67,2,20+len(encoded)+len(binary))+
                 struct.pack('<II',len(encoded),0x4e4f534a)+encoded+binary)
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/f'{character.title()}_Illustrated_v1.blend'),copy=True)

# An actual Blender render for comparing with the concept, not an AI mock-up.
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 800
scene.render.resolution_y = 900
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.render.film_transparent = True
scene.view_settings.view_transform = 'Standard'
scene.view_settings.look = 'None'
points = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
lo = Vector([min(p[i] for p in points) for i in range(3)])
hi = Vector([max(p[i] for p in points) for i in range(3)])
center = (lo+hi)/2
bpy.ops.object.camera_add(location=(center.x,-3,center.z+.07))
camera = bpy.context.object
camera.rotation_euler = (center-camera.location).to_track_quat('-Z','Y').to_euler()
camera.data.type = 'ORTHO'
camera.data.ortho_scale = max(hi.z-lo.z,(hi.x-lo.x)*900/800)*1.2
scene.camera = camera
for angle,label in [(0,'front'),(.65,'three-quarter')]:
    camera.location = center+Vector((3*math.sin(angle),-3*math.cos(angle),.07))
    camera.rotation_euler = (center-camera.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath = str(ROOT.parents[2]/f'{character.title()}-illustrated-pilot-{label}.png')
    bpy.ops.render.render(write_still=True)
    if label == 'front':
        bpy.data.images['Render Result'].save_render(str(ROOT/f'assets/images/{character}_illustrated_marker.png'),scene=scene)
print('PILOT_EXPORTED',dest, dest.stat().st_size)
