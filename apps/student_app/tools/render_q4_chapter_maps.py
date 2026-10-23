import bpy,json,math
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
root=Path(__file__).resolve().parents[1]
f=root/'design_sources/q4_integration/v001/integration.json';manifest=json.loads(f.read_text())
bpy.ops.wm.open_mainfile(filepath=str(root/'design_sources/q4_integration/v001/Q4_Map_Runtime_Adapter.blend'))
s=bpy.context.scene;cam=s.camera;rot=cam.rotation_euler.to_quaternion();inv=rot.inverted()
markers=[s.objects[f'LEVEL_{n:02}'].matrix_world.translation.copy() for n in range(1,8)]
for c,end in enumerate(markers):
 start=markers[c-1] if c else end+Vector((12,-3,0))
 positions=[start.lerp(end,(n+1)/5) for n in range(5)];local=[inv@p for p in positions]
 lo=Vector(tuple(min(p[i] for p in local) for i in range(3)));hi=Vector(tuple(max(p[i] for p in local) for i in range(3)))
 center=rot@((lo+hi)*.5);cam.data.ortho_scale=max((hi.x-lo.x)/.6/.64,(hi.y-lo.y)/.58,12)
 cam.location=center-(rot@Vector((0,0,-1)))*180;bpy.context.view_layer.update()
 points=[]
 for p in positions:
  v=world_to_camera_view(s,cam,p);points.append({'x':round(v.x,6),'y':round(1-v.y,6)})
 assert all(.12<p['x']<.88 and .14<p['y']<.86 for p in points)
 assert min(math.hypot((a['x']-b['x'])*360,(a['y']-b['y'])*780) for i,a in enumerate(points) for b in points[i+1:])>=48,points
 image=f'assets/images/q4-themepark-c{c+1}-v002.png';s.render.filepath=str(root/image);bpy.ops.render.render(write_still=True)
 manifest['chapters'][str(c+1)].update({'mapImage':image,'mapPoints':points})
manifest['revision']='q4-paged-v002';f.write_text(json.dumps(manifest,indent=2))
print('Q4_CHAPTER_MAPS_READY')

# Runtime keeps the entire authored map visible while paging five level markers.
centers=[manifest['overview']['mapPoints'][c*5+4] for c in range(7)]
points=[{'x':centers[c]['x'],'y':centers[c]['y']} for c in [0,1,3,5,6]]
for chapter in manifest['chapters'].values():
 chapter['mapImage']=manifest['overview']['mapImage'];chapter['mapPoints']=points
manifest['revision']='q4-full-background-five-levels-v003';f.write_text(json.dumps(manifest,indent=2))
