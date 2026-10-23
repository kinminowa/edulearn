"""Non-destructive adapter for the supplied Q3 map and gameplay world."""
import bpy,json,math,shutil,hashlib
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from bpy_extras.object_utils import world_to_camera_view
ROOT=Path(__file__).resolve().parents[1]
DEST=ROOT/'design_sources/q3_integration/v001';DEST.mkdir(parents=True,exist_ok=True)
ASSET=ROOT/'assets/village/quarters/q3/place_v001';ASSET.mkdir(parents=True,exist_ok=True)
for name in ('Q3_QuestMap_ThemePark','Q3_Gameplay_World'):
 target=DEST/(name+'.blend')
 if not target.exists():shutil.copy2(Path('C:/Users/Quinjoa/Downloads')/(name+'.blend'),target)
(DEST/'catalog-before.json').write_bytes((ROOT/'assets/village/grade_quests.json').read_bytes())
bpy.ops.wm.open_mainfile(filepath=str(DEST/'Q3_QuestMap_ThemePark.blend'))
scene=bpy.context.scene;scene.frame_set(1);bpy.context.view_layer.update()
markers=[scene.objects[f'LEVEL_{n:02}'].matrix_world.translation.copy() for n in range(1,8)]
for o in scene.objects:
 p=o
 while p:
  if p.name.startswith(('LEVEL_','Node_')):o.hide_render=True;break
  p=p.parent
cam=scene.camera;cam.data.type='ORTHO';aspect=.6
bounds=[p+Vector((x,y,z)) for p in markers for x in (-8,8) for y in (-4,4) for z in (0,5)]
rot=cam.rotation_euler.to_quaternion();local=[rot.inverted()@p for p in bounds]
lo=Vector(tuple(min(p[i] for p in local) for i in range(3)));hi=Vector(tuple(max(p[i] for p in local) for i in range(3)))
center=rot@((lo+hi)*.5);cam.data.ortho_scale=max((hi.x-lo.x)/aspect/.9,(hi.y-lo.y)/.78)
cam.location=center-(rot@Vector((0,0,-1)))*180
scene.render.engine='BLENDER_EEVEE';scene.render.resolution_x=600;scene.render.resolution_y=1000;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';bpy.context.view_layer.update()
# Five daily nodes progress along the existing winding path into each chapter.
points=[]
for c,end in enumerate(markers):
 start=markers[c-1] if c else end-Vector((12,3,0))
 for n in range(5):
  pos=start.lerp(end,(n+1)/5)
  p=world_to_camera_view(scene,cam,pos)
  points.append({'x':round(p.x,6),'y':round(1-p.y,6),'dayId':f'pcc6.q3.c{c+1}.d{n+1}'})
assert all(.03<p['x']<.97 and .04<p['y']<.96 for p in points),points
scene.render.filepath=str(ROOT/'assets/images/q3-themepark-whole-map-v001.png');bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath=str(DEST/'Q3_Map_Runtime_Adapter.blend'),copy=True)
overview={'mapImage':'assets/images/q3-themepark-whole-map-v001.png','mapPoints':points,'mapScope':'quarter'}
chapters={}
bpy.ops.wm.open_mainfile(filepath=str(DEST/'Q3_Gameplay_World.blend'))
scene=bpy.context.scene;bpy.context.view_layer.update()
walk=[o for o in scene.objects if o.type=='MESH' and (o.name=='Terrain' or o.get('walkable')) and not o.name.startswith('COL_')]
verts=[];faces=[];deps=bpy.context.evaluated_depsgraph_get()
for obj in walk:
 evaluated=obj.evaluated_get(deps);mesh=evaluated.to_mesh();offset=len(verts)
 verts.extend(obj.matrix_world@v.co for v in mesh.vertices)
 faces.extend(tuple(offset+i for i in p.vertices) for p in mesh.polygons);evaluated.to_mesh_clear()
bvh=BVHTree.FromPolygons(verts,faces)
step=.5
minx=math.floor(min(v.x for v in verts))-1;maxx=math.ceil(max(v.x for v in verts))+1
minz=math.floor(min(-v.y for v in verts))-1;maxz=math.ceil(max(-v.y for v in verts))+1
nx=round((maxx-minx)/step)+1;nz=round((maxz-minz)/step)+1
blocked=set()
for obj in scene.objects:
 if not obj.name.startswith('COL_') or obj.type!='MESH':continue
 if obj.get('boundary'):continue # Exterior is already excluded by the terrain surface.
 # Joined trunk meshes contain many disconnected solids; do not block their shared world-sized box.
 mesh=obj.data;parents=list(range(len(mesh.vertices)))
 def find(a):
  while parents[a]!=a:parents[a]=parents[parents[a]];a=parents[a]
  return a
 for edge in mesh.edges:
  a,b=map(find,edge.vertices);parents[a]=b
 components={}
 for v in mesh.vertices:components.setdefault(find(v.index),[]).append(obj.matrix_world@v.co)
 for corners in components.values():
  x1=min(p.x for p in corners)-.3;x2=max(p.x for p in corners)+.3
  z1=-max(p.y for p in corners)-.3;z2=-min(p.y for p in corners)+.3
  for iz in range(max(0,math.ceil((z1-minz)/step)),min(nz,math.floor((z2-minz)/step)+1)):
   for ix in range(max(0,math.ceil((x1-minx)/step)),min(nx,math.floor((x2-minx)/step)+1)):blocked.add(iz*nx+ix)
print('NAV_BOUNDS',minx,minz,nx,nz,'VERTS',len(verts),'BLOCKED',len(blocked));print('PROBE',bvh.ray_cast(Vector((-121,-122,100)),Vector((0,0,-1)),300));heights=[]
for iz in range(nz):
 z=minz+iz*step
 for ix in range(nx):
  idx=iz*nx+ix
  if idx in blocked:heights.append(None);continue
  hit,normal,_,_=bvh.ray_cast(Vector((minx+ix*step,-z,40)),Vector((0,0,-1)),80)
  heights.append(round(hit.z,3) if hit is not None and normal.z>.55 and hit.z>.35 else None)
def nearest(x,z):
 best=None;distance=1e9
 for dz in range(-40,41):
  for dx in range(-40,41):
   ix=round((x-minx)/step)+dx;iz=round((z-minz)/step)+dz
   if not (0<=ix<nx and 0<=iz<nz):continue
   idx=iz*nx+ix
   if heights[idx] is None:continue
   px=minx+ix*step;pz=minz+iz*step;d=(px-x)**2+(pz-z)**2
   if d<distance:distance=d;best={'x':px,'z':pz}
 if best is None:raise RuntimeError(f'No walkable point near {x},{z}')
 return best
for c in range(1,8):
 for n in range(1,6):
  marker=scene.objects[f'QUEST_{(c-1)*4+n:02}'] if n<5 else scene.objects[f'ARENA_C{c}']
  npc=scene.objects.get(f'NPC_SPOT_{(c-1)*4+n:02}') if n<5 else None
  p=marker.matrix_world.translation
  pos=nearest(p.x,-p.y)
  # A short arrival/walk/finish loop at each existing quest site.
  entry=nearest(pos['x']-3.5,pos['z']+3.5)
  destination=nearest(pos['x']+3.5,pos['z']+2.5)
  chapters.setdefault(str(c),{'stages':[]})['stages'].append({'entry':entry,'position':pos,'destination':destination,'frontierZ':minz})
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
manifest={'revision':'q3-themepark-v001','quarter':3,'model':'quarters/q3/place_v001/world.glb','navigation':'quarters/q3/place_v001/navigation.json','chapters':chapters,'sourceMap':str(DEST/'Q3_QuestMap_ThemePark.blend'),'sourceGameplay':str(DEST/'Q3_Gameplay_World.blend'),'walkableCells':sum(h is not None for h in heights),'sourceHashes':{n:hashlib.sha256((DEST/(n+'.blend')).read_bytes()).hexdigest() for n in ('Q3_QuestMap_ThemePark','Q3_Gameplay_World')}}
manifest['overview']=overview
previous=DEST/'integration.json'
if previous.exists():
 saved=json.loads(previous.read_text())
 if saved.get('revision','').startswith(('q3-paged','q3-full-background')):
  manifest['revision']=saved['revision']
  for c,chapter in manifest['chapters'].items():
   for key in ('mapImage','mapPoints'):
    if key in saved['chapters'][c]:chapter[key]=saved['chapters'][c][key]

(DEST/'integration.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print('Q3_PLACES_EXPORTED',manifest['walkableCells'])
