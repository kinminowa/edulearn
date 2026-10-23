import bpy,json
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
r=Path(__file__).resolve().parents[1]
bpy.ops.wm.open_mainfile(filepath=str(r/'design_sources/q2_integration/v001/Q2_TwoMaps.blend'))
s=bpy.data.scenes['MAP_C_LevelPath'];bpy.context.window.scene=s;s.frame_set(1)
for o in s.objects:
 p=o;hide=o.name.startswith('LEVEL_Q')
 while p:
  hide=hide or p.name.startswith('MAPC_Player');p=p.parent
 if hide:o.hide_render=True
cam=s.camera;cam.data.type='ORTHO';aspect=.6
terrain=[o for o in s.objects if o.name.startswith('Terrain_')]
world=[o.matrix_world@Vector(c) for o in terrain for c in o.bound_box]
rot=cam.rotation_euler.to_quaternion();inv=rot.inverted();local=[inv@p for p in world]
lo=Vector(tuple(min(p[i] for p in local) for i in range(3)));hi=Vector(tuple(max(p[i] for p in local) for i in range(3)))
center=rot@((lo+hi)*.5);cam.data.ortho_scale=max((hi.x-lo.x)/aspect/.88,(hi.y-lo.y)/.76)
cam.location=center-(rot@Vector((0,0,-1)))*180+(rot@Vector((0,1,0)))*cam.data.ortho_scale*.025
s.render.engine='BLENDER_EEVEE';s.render.resolution_x=600;s.render.resolution_y=1000;s.render.resolution_percentage=100;s.render.image_settings.file_format='PNG'
bpy.context.view_layer.update();points=[]
for c in range(1,6):
 objs=[s.objects[f'LEVEL_Q{n:02}'] for n in range((c-1)*4+1,c*4+1)]+[s.objects[f'R{c}_Arena_R{c}_Floor']]
 for n,o in enumerate(objs):
  p=world_to_camera_view(s,cam,o.matrix_world.translation);points.append({'x':round(p.x,6),'y':round(1-p.y,6),'dayId':f'pcc6.q2.c{c}.d{n+1}'})
assert all(.04<p['x']<.96 and .08<p['y']<.94 for p in points)
s.render.filepath=str(r/'assets/images/q2-whole-map-v002.png');bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath=str(r/'design_sources/q2_integration/v001/Q2_Whole_Map_Adapter.blend'),copy=True)
f=r/'design_sources/q2_integration/v001/integration.json';m=json.loads(f.read_text());m['revision']='q2-wholemap-v002';m['overview']={'mapImage':'assets/images/q2-whole-map-v002.png','mapPoints':points,'mapScope':'quarter'};f.write_text(json.dumps(m,indent=2))
print('WHOLE_Q2_MAP_READY',len(points))

centers=[m['overview']['mapPoints'][c*5+4] for c in range(5)]
points=[{'x':p['x'],'y':p['y']} for p in centers]
for chapter in m['chapters'].values():chapter.update({'mapImage':m['overview']['mapImage'],'mapPoints':points})
m['revision']='q2-full-background-five-levels-v004';f.write_text(json.dumps(m,indent=2))
