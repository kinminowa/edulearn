"""Non-destructive Q2 artwork adapter. Run in Blender background mode.
Uses supplied map/gameplay sources, retaining every lesson and progress ID.
"""
import bpy, json, math, shutil, hashlib
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from bpy_extras.object_utils import world_to_camera_view

ROOT=Path(__file__).resolve().parents[1]
DEST=ROOT/'design_sources/q2_integration/v001'
DEST.mkdir(parents=True,exist_ok=True)
ASSET=ROOT/'assets/village/quarters/q2/place_v001'
ASSET.mkdir(parents=True,exist_ok=True)
for name in ('Q2_TwoMaps','Q2_Gameplay_Place'):
 target=DEST/(name+'.blend')
 if not target.exists():shutil.copy2(Path('C:/Users/Quinjoa/Downloads')/(name+'.blend'),target)
before=json.loads((ROOT/'assets/village/grade_quests.json').read_text(encoding='utf-8'))
(DEST/'catalog-before.json').write_text(json.dumps(before,ensure_ascii=False))

bpy.ops.wm.open_mainfile(filepath=str(DEST/'Q2_TwoMaps.blend'))
scene=bpy.data.scenes['MAP_C_LevelPath'];bpy.context.window.scene=scene;scene.frame_set(1)
for obj in scene.objects:
 parents=[];parent=obj
 while parent:parents.append(parent.name);parent=parent.parent
 if obj.name.startswith('LEVEL_Q') or any(n.startswith('MAPC_Player') for n in parents):obj.hide_render=True
cam=scene.camera;original_rotation=cam.rotation_euler.copy()
cam.data.type='ORTHO';cam.data.ortho_scale=60
scene.render.engine='BLENDER_EEVEE';scene.render.resolution_x=600;scene.render.resolution_y=1000;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
chapters={}
for c in range(1,6):
 markers=[scene.objects[f'LEVEL_Q{n:02}'] for n in range((c-1)*4+1,c*4+1)]
 arena=scene.objects[f'R{c}_Arena_R{c}_Floor']
 positions=[o.matrix_world.translation.copy() for o in markers]+[arena.matrix_world.translation.copy()]
 center=sum(positions,Vector())/len(positions)
 cam.rotation_euler=original_rotation
 direction=cam.rotation_euler.to_quaternion()@Vector((0,0,-1))
 cam.location=center-direction*100
 bpy.context.view_layer.update()
 points=[]
 for pos in positions:
  p=world_to_camera_view(scene,cam,pos);points.append({'x':round(p.x,6),'y':round(1-p.y,6)})
 assert all(.08<p['x']<.92 and .10<p['y']<.87 for p in points),points
 image=ROOT/f'assets/images/q2-place-c{c}-v001.png';scene.render.filepath=str(image)
 bpy.ops.render.render(write_still=True,scene=scene.name)
 chapters[str(c)]={'mapImage':f'assets/images/{image.name}','mapPoints':points,'stages':[]}
# Save map adaptation separately; provided .blend remains untouched.
bpy.ops.wm.save_as_mainfile(filepath=str(DEST/'Q2_Map_Runtime_Adapter.blend'),copy=True)

bpy.ops.wm.open_mainfile(filepath=str(DEST/'Q2_Gameplay_Place.blend'))
scene=bpy.context.scene;bpy.context.view_layer.update()
walk=[o for o in scene.objects if o.type=='MESH' and (o.name=='Terrain' or o.get('walkable')) and not o.name.startswith('COL_')]
verts=[];faces=[];deps=bpy.context.evaluated_depsgraph_get()
for obj in walk:
 evaluated=obj.evaluated_get(deps);mesh=evaluated.to_mesh();offset=len(verts)
 verts.extend(obj.matrix_world@v.co for v in mesh.vertices)
 faces.extend(tuple(offset+i for i in p.vertices) for p in mesh.polygons);evaluated.to_mesh_clear()
bvh=BVHTree.FromPolygons(verts,faces)
step=.5;minx=-170;minz=-145;nx=681;nz=581
blocked=set()
for obj in scene.objects:
 if not obj.name.startswith('COL_') or obj.type!='MESH':continue
 corners=[obj.matrix_world@Vector(v) for v in obj.bound_box]
 x1=min(p.x for p in corners)-.3;x2=max(p.x for p in corners)+.3
 z1=-max(p.y for p in corners)-.3;z2=-min(p.y for p in corners)+.3
 for iz in range(max(0,math.ceil((z1-minz)/step)),min(nz,math.floor((z2-minz)/step)+1)):
  for ix in range(max(0,math.ceil((x1-minx)/step)),min(nx,math.floor((x2-minx)/step)+1)):blocked.add(iz*nx+ix)
heights=[]
for iz in range(nz):
 z=minz+iz*step
 for ix in range(nx):
  idx=iz*nx+ix
  if idx in blocked:heights.append(None);continue
  hit,normal,_,_=bvh.ray_cast(Vector((minx+ix*step,-z,40)),Vector((0,0,-1)),80)
  heights.append(round(hit.z,3) if hit is not None and normal.z>.55 and hit.z>.35 else None)
def nearest(x,z):
 best=None;distance=1e9
 for dz in range(-12,13):
  for dx in range(-12,13):
   ix=round((x-minx)/step)+dx;iz=round((z-minz)/step)+dz
   if not (0<=ix<nx and 0<=iz<nz):continue
   idx=iz*nx+ix
   if heights[idx] is None:continue
   px=minx+ix*step;pz=minz+iz*step;d=(px-x)**2+(pz-z)**2
   if d<distance:distance=d;best={'x':px,'z':pz}
 if best is None:raise RuntimeError(f'No walkable point near {x},{z}')
 return best
for c in range(1,6):
 for n in range(1,6):
  marker=scene.objects[f'QUEST_{(c-1)*4+n:02}'] if n<5 else scene.objects[f'ARENA_R{c}']
  npc=scene.objects.get(f'NPC_SPOT_{(c-1)*4+n:02}') if n<5 else None
  p=marker.matrix_world.translation
  pos=nearest(p.x,-p.y)
  # A short arrival/walk/finish loop at each existing quest site.
  entry=nearest(pos['x']-3.5,pos['z']+3.5)
  destination=nearest(pos['x']+3.5,pos['z']+2.5)
  chapters[str(c)]['stages'].append({'entry':entry,'position':pos,'destination':destination,'frontierZ':minz})
(ASSET/'navigation.json').write_text(json.dumps({'step':step,'minX':minx,'minZ':minz,'nx':nx,'nz':nz,'heights':heights},separators=(',',':')))
bpy.ops.object.select_all(action='DESELECT')
texts=[o for o in scene.objects if o.type=='FONT' and not o.hide_render]
for obj in texts:obj.select_set(True)
if texts:
 bpy.context.view_layer.objects.active=texts[0];bpy.ops.object.convert(target='MESH')
bpy.ops.object.select_all(action='DESELECT')
for obj in scene.objects:
 if obj.type=='MESH' and not obj.name.startswith('COL_') and not obj.hide_render:obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(ASSET/'world.glb'),export_format='GLB',use_selection=True,export_animations=False,export_cameras=False,export_lights=False)
manifest={'revision':'q2-place-v001','quarter':2,'model':'quarters/q2/place_v001/world.glb','navigation':'quarters/q2/place_v001/navigation.json','chapters':chapters,'sourceMap':str(DEST/'Q2_TwoMaps.blend'),'sourceGameplay':str(DEST/'Q2_Gameplay_Place.blend'),'walkableCells':sum(h is not None for h in heights),'sourceHashes':{n:hashlib.sha256((DEST/(n+'.blend')).read_bytes()).hexdigest() for n in ('Q2_TwoMaps','Q2_Gameplay_Place')}}
previous=DEST/'integration.json'
if previous.exists():
 saved=json.loads(previous.read_text())
 if saved.get('overview'):
  manifest['overview']=saved['overview'];manifest['revision']=saved['revision']
  if saved.get('revision','').startswith('q2-full-background'):
   for c,chapter in manifest['chapters'].items():
    for key in ('mapImage','mapPoints'):chapter[key]=saved['chapters'][c][key]

(DEST/'integration.json').write_text(json.dumps(manifest,indent=2))
print('Q2_PLACES_EXPORTED',manifest['walkableCells'])
