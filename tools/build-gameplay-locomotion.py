"""Create gameplay-only locomotion variants from the existing Home artwork.

Run with Blender 5.2 --background --python tools/build-gameplay-locomotion.py.
Source GLBs and their Home greetings are never overwritten.
"""
import bpy, math, json
from pathlib import Path
from mathutils import Vector, Quaternion

ROOT = Path.cwd()
OUTPUT = ROOT / 'apps/student_app/assets/models'
REPORT = ROOT / 'work/locomotion-release'
REPORT.mkdir(parents=True, exist_ok=True)
IDS = ['emilio_jacinto', 'emilio_aguinaldo', 'apolinario_mabini',
       'antonio_luna', 'gregorio_del_pilar', 'manuel_quezon', 'sergio_osmena',
       'josefa_llanes_escoda', 'jose_abad_santos', 'manuel_roxas',
       'elpidio_quirino', 'ramon_magsaysay', 'carlos_garcia', 'diosdado_macapagal']

def smooth(a, b, value):
    t = max(0.0, min(1.0, (value-a)/(b-a)))
    return t*t*(3-2*t)

reports = []
for identifier in IDS:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / f'apps/student_app/assets/backgrounds/3d/{identifier}.glb'))
    heroes = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith('HERO_')]
    assert heroes, identifier
    for o in list(bpy.data.objects):
        if o.type == 'MESH' and o not in heroes:
            bpy.data.objects.remove(o, do_unlink=True)
    rig = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
    rig.name = 'HERO_' + identifier + '_Locomotion'
    points = [rig.matrix_world.inverted() @ o.matrix_world @ v.co for o in heroes for v in o.data.vertices]
    low = Vector(tuple(min(p[i] for p in points) for i in range(3)))
    high = Vector(tuple(max(p[i] for p in points) for i in range(3)))
    height = high.z-low.z
    center = (high+low)/2
    wheeled = identifier == 'apolinario_mabini'
    rig['locomotionDistancePerCycle'] = math.tau*height*.145 if wheeled else 4*height*.295*math.sin(.24)
    bpy.ops.object.select_all(action='DESELECT')
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for side, sign in [('l', 1), ('r', -1)]:
        bone = rig.data.edit_bones.new(('wheel_' if wheeled else 'leg_') + side)
        if wheeled:
            bone.head = (center.x+sign*height*.27, center.y+sign*height*.11, low.z+height*.16)
            bone.tail = bone.head + Vector((sign*height*.074, sign*height*.0304, 0))
        else:
            bone.head = (center.x+sign*height*.12, center.y, low.z+height*.34)
            bone.tail = (bone.head.x, center.y, low.z+height*.045)
        bone.parent = rig.data.edit_bones['Body']
    bpy.ops.object.mode_set(mode='OBJECT')
    weighted = {}
    for o in heroes:
        groups = {s:o.vertex_groups.new(name=('wheel_' if wheeled else 'leg_')+s) for s in ['l','r']}
        body = o.vertex_groups['Body']
        for v in o.data.vertices:
            p = rig.matrix_world.inverted() @ o.matrix_world @ v.co
            z = (p.z-low.z)/height
            x = (p.x-center.x)/height
            if wheeled:
                # Wheel hubs are lateral to the seated body; retain chair frame,
                # feet and the original seated pose on Body.
                sign = 1 if x >= 0 else -1
                hub = Vector((center.x+sign*height*.27, center.y+sign*height*.11, low.z+height*.16))
                delta = (p-hub)/height
                axial = abs(delta.x*.925+delta.y*.38)
                radial = math.hypot(-delta.x*.38+delta.y*.925,delta.z)
                weight = (1-smooth(.025,.045,axial))*(1-smooth(.13,.155,radial))
            else:
                # Smooth pelvis blend; separate lower limbs without moving held props.
                lower, upper = (.11,.20) if identifier == 'josefa_llanes_escoda' else (.22,.355)
                weight = (1-smooth(lower,upper,z)) * smooth(.005,.055,abs(x))
            if weight <= .001:
                continue
            side = 'l' if x >= 0 else 'r'
            try:
                old = body.weight(v.index)
            except RuntimeError:
                old = 0
            weight *= old
            if weight <= .001:
                continue
            body.add([v.index], old-weight, 'REPLACE')
            groups[side].add([v.index], weight, 'REPLACE')
            weighted[groups[side].name] = weighted.get(groups[side].name, 0)+1
    assert len(weighted) == 2 and min(weighted.values()) > 30, (identifier, weighted)
    for action in bpy.data.actions:
        action.use_fake_user = True
    rig.animation_data_clear()
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.frame_start = 1
    scene.frame_end = 31
    for name in ['Idle', 'Walk']:
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        rig.animation_data_create()
        rig.animation_data.action = action
        for bone in rig.pose.bones:
            bone.rotation_mode = 'QUATERNION'
        for frame in range(1,32):
            phase = (frame-1)/30 * math.tau
            for bone in rig.pose.bones:
                bone.rotation_quaternion = (1,0,0,0)
                bone.location = (0,0,0)
                if name == 'Walk':
                    if bone.name.startswith('leg_'):
                        sign = 1 if bone.name.endswith('_l') else -1
                        angle = phase + (0 if sign == 1 else math.pi)
                        bone.rotation_quaternion = Quaternion((1,0,0), .24*math.sin(angle))
                        bone.location.y = -height*.018*max(0,math.sin(angle))
                    elif bone.name.startswith('wheel_'):
                        sign = 1 if bone.name.endswith('_l') else -1
                        bone.rotation_quaternion = Quaternion((0,1,0), sign*phase)
                bone.keyframe_insert(data_path='rotation_quaternion', frame=frame)
                bone.keyframe_insert(data_path='location', frame=frame)
    rig.animation_data.action = bpy.data.actions['Idle']
    scene.frame_set(1)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='SELECT')
    target = OUTPUT / f'{identifier}_gameplay_v1.glb'
    bpy.ops.export_scene.gltf(filepath=str(target), export_format='GLB',
        export_animations=True, export_animation_mode='ACTIONS',
        export_force_sampling=True, export_image_format='AUTO', export_extras=True)
    reports.append({'id':identifier, 'file':str(target.relative_to(ROOT)),
        'motion':'wheelchair rolling' if wheeled else 'walking',
        'weightedVertices':weighted, 'bytes':target.stat().st_size})
    print('LOCOMOTION', identifier, weighted, flush=True)
(REPORT/'asset-build.json').write_text(json.dumps(reports,indent=2))
