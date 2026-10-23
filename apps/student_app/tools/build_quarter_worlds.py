"""Create versioned AP6 Q2-Q4 Blender worlds, exports, navigation and previews.
School topic source: docs/quarter-worlds/sources/AP6-SAS-2025-2026.txt.
Worlds are symbolic learning settings, not historical reconstructions.
"""
import bpy, math, json, random, hashlib, shutil
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from bpy_extras.object_utils import world_to_camera_view

ROOT=Path(__file__).resolve().parents[1]
REPO=ROOT.parents[1]
OUTPUT=REPO.parent
SOURCE=Path(r'C:/Users/Quinjoa/Downloads/Level1_Teritoryo_ng_Pilipinas.blend')
base=ROOT/'design_sources/quarter_worlds'
base.mkdir(parents=True,exist_ok=True)
revision=1
while (base/f'v{revision:03}').exists():revision+=1
folder=base/f'v{revision:03}';folder.mkdir()
random.seed(42)
registry={'schemaVersion':1,'sourceDocument':'https://docs.google.com/document/d/1XlWfTO76evq9JXJloxLffb_wMjkFKpqr/edit','gradeLevel':6,'schoolYear':'2025-2026','revision':revision,'worlds':[]}

for quarter in (2,3,4):
 bpy.ops.wm.read_factory_settings(use_empty=True)
 scene=bpy.context.scene
 collections={}
 for name in ('Terrain_and_Paths','Learning_Landmarks','Reused_Vegetation','Quest_Markers','Lighting_and_Cameras'):
  c=bpy.data.collections.new(name);scene.collection.children.link(c);collections[name]=c
 def organize(o,group):
  for c in list(o.users_collection):c.objects.unlink(o)
  collections[group].objects.link(o);return o
 def material(name,color):
  m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
  p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=.9
  p.inputs['Specular IOR Level'].default_value=.15
  return m
 grass=material('EduLearn_Sage',(.28,.48,.25));cream=material('EduLearn_Cream',(.84,.77,.57));wood=material('Warm_Wood',(.32,.16,.075))
 stone=material('Stone',(.42,.46,.46));ink=material('Forest_Ink',(.04,.13,.10));gold=material('Achievement_Gold',(.84,.51,.10))
 accent=material('Quarter_Accent', {2:(.09,.35,.40),3:(.23,.27,.43),4:(.44,.27,.37)}[quarter])
 wall=material('Plaster',(.88,.83,.68));water=material('Water',(.08,.40,.48));white=material('Paper',(.95,.94,.86))
 def cube(name,loc,scale,mat,group='Learning_Landmarks',walk=False,collide=False,bevel=0):
  bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.name=name;o.scale=scale
  bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(mat)
  o['walkable']=walk;o['collider']=collide
  if bevel:
   b=o.modifiers.new('Soft_edges','BEVEL');b.width=bevel;b.segments=2
   o.modifiers.new('Weighted_normals','WEIGHTED_NORMAL')
  return organize(o,group)
 def cylinder(name,loc,radius,depth,mat,vertices=12,walk=False,group='Learning_Landmarks'):
  bpy.ops.mesh.primitive_cylinder_add(vertices=vertices,radius=radius,depth=depth,location=loc);o=bpy.context.object;o.name=name;o.data.materials.append(mat);o['walkable']=walk
  return organize(o,group)
 def roof(name,x,y,z,width=5,depth=4):
  # Actual gabled prism rather than a recolored cube.
  vertices=[(-width/2,-depth/2,0),(width/2,-depth/2,0),(0,-depth/2,1.2),(-width/2,depth/2,0),(width/2,depth/2,0),(0,depth/2,1.2)]
  mesh=bpy.data.meshes.new(name);mesh.from_pydata(vertices,[],[(0,2,1),(3,4,5),(0,1,4,3),(1,2,5,4),(2,0,3,5)]);mesh.materials.append(accent)
  o=bpy.data.objects.new(name,mesh);o.location=(x,y,z);collections['Learning_Landmarks'].objects.link(o);return o
 def text(name,body,loc,size=.4):
  curve=bpy.data.curves.new(name,'FONT');curve.body=body;curve.size=size;curve.align_x='CENTER';curve.extrude=.004
  o=bpy.data.objects.new(name,curve);o.location=loc;o.rotation_euler=(math.pi/2,0,0);o.data.materials.append(ink);collections['Learning_Landmarks'].objects.link(o)
  return o
 def building(name,x,y,z,width=5,depth=4,flat=False):
  cube(name+'_Walls',(x,y,z+1.5),(width,depth,3),wall,collide=True,bevel=.08)
  if flat:cube(name+'_Roof',(x,y,z+3.15),(width+.4,depth+.4,.3),accent,bevel=.08)
  else:roof(name+'_Roof',x,y,z+3,width+.7,depth+.7)
  cube(name+'_Door',(x,y-depth/2-.025,z+1),(1,.08,2),wood)
  for s in (-1,1):cube(name+'_Window',(x+s*width*.3,y-depth/2-.05,z+1.8),(1,.1,1),accent)
 def ribbon(name,points,width=3.5):
  verts=[]
  for j,p in enumerate(points):
   direction=Vector(points[min(j+1,len(points)-1)])-Vector(points[max(j-1,0)])
   normal=Vector((-direction.y,direction.x,0)).normalized()*width/2
   verts.extend([Vector(p)+normal,Vector(p)-normal])
  mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],[(2*j,2*j+1,2*j+3,2*j+2) for j in range(len(points)-1)]);mesh.materials.append(cream)
  o=bpy.data.objects.new(name,mesh);o['walkable']=True;collections['Terrain_and_Paths'].objects.link(o);return o
 def bench(x,y,z):
  cube('Bench_Seat',(x,y,z+.5),(2,.7,.2),wood)
  for s in (-1,1):cube('Bench_Foot',(x+s*.7,y,z+.25),(.15,.5,.5),ink)
 def sign(label,x,y,z):
  cube('Sign_Post',(x,y,z+.8),(.12,.12,1.6),wood)
  cube('Sign_Board',(x,y-.05,z+1.4),(2.5,.15,.7),cream,bevel=.08)
  text('Sign_Text',label,(x,y-.14,z+1.25),.25)
 def empty(name,p):
  o=bpy.data.objects.new(name,None);o.location=p;o.empty_display_type='SPHERE';o.empty_display_size=.3;collections['Quest_Markers'].objects.link(o);return o

 if quarter==2:
  centers=[(-6,4,.45),(6,16,.45),(-5,28,.45),(7,40,.45),(0,53,.45)]
  cube('Lagoon',(0,28,-.2),(60,80,.25),water,'Terrain_and_Paths')
  for n,(x,y,z) in enumerate(centers):
   cylinder(f'Archive_Island_{n}',(x,y,0),7,.8,grass,vertices=28,walk=True,group='Terrain_and_Paths')
   cylinder(f'Island_Plaza_{n}',(x,y,.42),3.8,.08,cream,vertices=28,walk=True,group='Terrain_and_Paths')
  for n in range(4):
   a,b=Vector(centers[n]),Vector(centers[n+1]);points=[]
   for j in range(15):
    t=j/14;p=a.lerp(b,t);p.z=.47;points.append(tuple(p))
   ribbon(f'Archive_Bridge_{n}',points,3.2)
   for t in (.3,.5,.7):
    p=a.lerp(b,t);cube('Bridge_Pier',(p.x,p.y,-.4),(.4,.4,1.6),wood)
  for n,(x,y,z) in enumerate(centers):building(['Archive','Records_Hall','School','Print_Workshop','Commonwealth_Hall'][n],x+3.9,y+1,z,3.2,3)
  x,y,z=centers[3]
  cube('Printing_Press_Base',(x-3,y,z+.6),(2.2,1.5,1.2),wood,collide=True)
  for s in (-1,1):cube('Printing_Press_Column',(x-3+s*.85,y,z+1.65),(.18,.4,2.1),wood)
  cube('Printing_Press_Top',(x-3,y,z+2.65),(2.2,.6,.25),wood)
  cylinder('Press_Roller',(x-3,y,z+1.5),.32,1.4,ink).rotation_euler.y=math.pi/2
  for n in range(3):cube('Paper_Stack',(x-3+n*.12,y-.6,z+1.23+n*.025),(1.2,.8,.025),white)
  x,y,z=centers[2]
  for j in range(3):
   for k in (-1,1):cube('School_Desk',(x+k*1.4,y+j*.9,z+.65),(.9,.6,.15),wood)
  cube('School_Blackboard',(x,y+2.5,z+1.6),(2.8,.15,1.5),ink)
  title='Q2 • Bayan ng mga Tala';name='Archive town'
 elif quarter==3:
  centers=[(-8,4,.25),(8,16,.25),(-8,28,.25),(8,40,.25),(0,53,.25)]
  cube('Civic_Ground',(0,28,-.15),(44,72,.7),grass,'Terrain_and_Paths',walk=True)
  for n,(x,y,z) in enumerate(centers):
   cube(f'Civic_Plaza_{n}',(x,y,.21),(11,9,.08),cream,'Terrain_and_Paths',walk=True,bevel=.05)
  ribbon('Civic_Boulevard',[(x,y,.28) for x,y,z in centers],4)
  # Memorial and rebuilt public-service spaces reflect the source's occupation-to-recovery sequence.
  x,y,z=centers[0]
  for k in range(4):cube('Memorial_Column',(x+3.7,y-2+k*1.2,z+.9),(.55,.65,1.8+k*.15),stone,collide=True)
  sign('MEMORY',x+3.7,y+3,z)
  x,y,z=centers[1];building('Historical_Records',x-4,y+1,z,3,5,flat=True)
  x,y,z=centers[2];building('Health_Center',x+4,y+1,z,3,5,flat=True)
  cube('Clinic_Cross_A',(x+4,y-1.6,z+2.1),(1,.12,.25),accent)
  cube('Clinic_Cross_B',(x+4,y-1.6,z+2.1),(.25,.12,1),accent)
  x,y,z=centers[3]
  for k in range(5):cube('Community_Planting_Bed',(x-4,y-2+k,z+.15),(2.5,.65,.3),wood,collide=True)
  x,y,z=centers[4]
  for sx in (-4,4):
   for dy in (-2,0,2):cylinder('Forum_Column',(x+sx,y+dy,z+1.6),.3,3.2,wall)
  cube('Forum_Cornice',(x,y,z+3.3),(10,7,.5),stone)
  bpy.ops.mesh.primitive_uv_sphere_add(segments=20,ring_count=10,radius=1,location=(x,y,z+3.8));dome=bpy.context.object;dome.name='Forum_Dome';dome.scale=(3.3,2.5,1.4);dome.data.materials.append(accent);organize(dome,'Learning_Landmarks')
  title='Q3 • Lungsod ng Pagbangon';name='Rebuilding civic district'
 else:
  centers=[(0,4,.5),(-7,16,1),(7,28,1.5),(-6,40,2),(0,53,2.5)]
  cube('Valley_Ground',(0,28,-.8),(55,80,.4),grass,'Terrain_and_Paths')
  for n,(x,y,z) in enumerate(centers):
   cylinder(f'Garden_Terrace_{n}',(x,y,z-.4),6.3,.8,grass,vertices=12,walk=True,group='Terrain_and_Paths')
   cylinder(f'Garden_Circle_{n}',(x,y,z+.02),3.5,.04,cream,vertices=24,walk=True,group='Terrain_and_Paths')
  for n in range(4):
   a,b=Vector(centers[n]),Vector(centers[n+1]);direction=b-a;side=Vector((-direction.y,direction.x,0)).normalized()
   points=[tuple(a.lerp(b,j/24)+side*(math.sin(math.pi*j/24)*2)+Vector((0,0,.04))) for j in range(25)]
   ribbon(f'Garden_Climbing_Path_{n}',points,3.6)
  x,y,z=centers[0];building('Rights_Archive',x+3.8,y+1,z,3,3,flat=True)
  x,y,z=centers[1]
  for s in (-1,1):cube('Dialogue_Table',(x+s*2.4,y+1,z+.8),(1.8,1.2,.2),wood)
  x,y,z=centers[2]
  cylinder('Democracy_Pavilion',(x+3.5,y+1,z+.15),2,.3,stone)
  for k in range(6):
   angle=2*math.pi*k/6;cylinder('Pavilion_Column',(x+3.5+1.65*math.cos(angle),y+1+1.65*math.sin(angle),z+1.5),.15,2.8,wall)
  bpy.ops.mesh.primitive_cone_add(vertices=12,radius1=2.4,radius2=.1,depth=1,location=(x+3.5,y+1,z+3.3));o=bpy.context.object;o.name='Pavilion_Roof';o.data.materials.append(accent);organize(o,'Learning_Landmarks')
  x,y,z=centers[3]
  for j,m in enumerate((accent,gold,ink)):cube('Community_Sorting_Bin',(x+3,y+j*.8,z+.6),(.8,.65,1.2),m,collide=True,bevel=.12)
  x,y,z=centers[4]
  for s in (-1,1):cube('Completion_Arch_Pillar',(x+s*2.4,y+2,z+1.8),(.5,.6,3.6),wall)
  cube('Completion_Arch',(x,y+2,z+3.7),(5.6,.8,.5),gold,bevel=.15)
  text('Completion_Title','AP6',(x,y+1.53,z+3.55),.5)
  cylinder('Achievement_Dais',(x,y+1,z+.12),2,.24,cream,vertices=32,walk=True)
  title='Q4 • Hardin ng Demokrasya';name='Democracy and community garden'

 # Reuse existing Q1 vegetation geometry/materials, rather than rebuilding it.
 with bpy.data.libraries.load(str(SOURCE),link=False) as (available,loaded):loaded.objects=[n for n in ('Tree_00','Bush_00') if n in available.objects]
 prototypes=[o for o in loaded.objects if o]
 for n,(x,y,z) in enumerate(centers):
  bench(x-2,y+2,z);sign(chr(65+n),x-2.6,y-2,z)
  for k in range(3):
   proto=prototypes[k%len(prototypes)];o=proto.copy();o.data=proto.data
   collections['Reused_Vegetation'].objects.link(o);o.name=f'Reused_{proto.name}_{n}_{k}'
   o.location=(x+(-1 if k%2 else 1)*(4.5+k*.3),y-3+k*2,z);o.scale=(.65,.65,.65)
 for proto in prototypes:
  if not proto.users_collection:bpy.data.objects.remove(proto,do_unlink=True)
 stages=[]
 for n,(x,y,z) in enumerate(centers):
  # Game uses x / -Blender-y coordinates and Z-up becomes height.
  entry={'x':x,'z':-(y-2)};encounter={'x':x+1.5,'z':-y};destination={'x':x,'z':-(y+2)}
  stages.append({'number':n+1,'entry':entry,'destination':destination,'position':encounter,'frontierZ':-(y+5)})
  for role,p in [('Entry',entry),('Encounter',encounter),('Destination',destination)]:empty(f'Day{n+1}_{role}',(p['x'],-p['z'],z+.1))

 # Navigation is raycast from the actual designated walkable meshes.
 deps=bpy.context.evaluated_depsgraph_get();verts=[];faces=[];colliders=[]
 for o in list(scene.objects):
  if o.type!='MESH':continue
  if o.get('walkable'):
   evaluated=o.evaluated_get(deps);mesh=evaluated.to_mesh();offset=len(verts)
   verts.extend([o.matrix_world@v.co for v in mesh.vertices]);faces.extend([tuple(offset+i for i in p.vertices) for p in mesh.polygons]);evaluated.to_mesh_clear()
  if o.get('collider'):
   bounds=[o.matrix_world@Vector(c) for c in o.bound_box]
   colliders.append((min(p.x for p in bounds)-.3,max(p.x for p in bounds)+.3,min(p.y for p in bounds)-.3,max(p.y for p in bounds)+.3))
 bvh=BVHTree.FromPolygons(verts,faces)
 step=.3;minx=-24;minz=-65;nx=161;nz=241;heights=[]
 for iz in range(nz):
  gz=minz+iz*step
  for ix in range(nx):
   x=minx+ix*step;y=-gz
   hit,normal,_,_=bvh.ray_cast(Vector((x,y,12)),Vector((0,0,-1)),25)
   blocked=any(a<x<b and c<y<d for a,b,c,d in colliders)
   heights.append(round(hit.z,3) if hit is not None and normal.z>.6 and not blocked else None)
 asset_dir=ROOT/f'assets/village/quarters/q{quarter}/v{revision:03}';asset_dir.mkdir(parents=True,exist_ok=True)
 (asset_dir/'navigation.json').write_text(json.dumps({'step':step,'minX':minx,'minZ':minz,'nx':nx,'nz':nz,'heights':heights},separators=(',',':')))

 # Lighting and two saved cameras for editable sources and reproducible previews.
 world=bpy.data.worlds.new('Soft_Sky');world.use_nodes=True;world.node_tree.nodes['Background'].inputs[0].default_value=(.65,.76,.83,1);world.node_tree.nodes['Background'].inputs[1].default_value=.65;scene.world=world
 bpy.ops.object.light_add(type='SUN',location=(10,-10,30));o=bpy.context.object;o.name='Morning_Sun';o.rotation_euler=(.4,-.4,-.5);o.data.energy=2;organize(o,'Lighting_and_Cameras')
 bpy.ops.object.light_add(type='AREA',location=(-8,15,35));o=bpy.context.object;o.data.energy=1700;o.data.shape='DISK';o.data.size=35;organize(o,'Lighting_and_Cameras')
 def camera(name,position,target,scale):
  bpy.ops.object.camera_add(location=position);o=bpy.context.object;o.name=name;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();o.data.type='ORTHO';o.data.ortho_scale=scale;organize(o,'Lighting_and_Cameras');return o
 overview=camera('Overview_Camera',(43,-18,58),(0,29,0),76)
 map_camera=camera('Quest_Map_Camera',(0,23,80),(0,28,0),70)
 scene.camera=overview;scene.render.engine='BLENDER_EEVEE';scene.render.resolution_x=1400;scene.render.resolution_y=1050;scene.render.resolution_percentage=100
 scene.view_settings.view_transform='AgX';scene.render.image_settings.file_format='PNG'
 scene['grade']=6;scene['quarter']=quarter;scene['school_year']='2025-2026';scene['source_document']=registry['sourceDocument'];scene['interpretation']='Symbolic learning environment, not a historical reconstruction';scene['title']=title
 blend=folder/f'Q{quarter}_QuestWorld.blend';bpy.ops.wm.save_as_mainfile(filepath=str(blend))
 bpy.ops.object.select_all(action='DESELECT')
 for o in scene.objects:
  if o.type=='MESH':o.select_set(True)
 bpy.ops.export_scene.gltf(filepath=str(asset_dir/'world.glb'),export_format='GLB',use_selection=True,export_animations=False,export_cameras=False,export_lights=False)
 preview=OUTPUT/f'AP6-Q{quarter}-world-preview.png';scene.render.filepath=str(preview);bpy.ops.render.render(write_still=True)
 scene.camera=map_camera;scene.render.resolution_x=600;scene.render.resolution_y=1000
 image=ROOT/f'assets/images/ap6-q{quarter}-quest-map-v{revision:03}.png';scene.render.filepath=str(image);bpy.ops.render.render(write_still=True)
 map_points=[]
 for x,y,z in centers:
  p=world_to_camera_view(scene,map_camera,Vector((x,y,z+.1)));map_points.append({'x':round(p.x,5),'y':round(1-p.y,5)})
 # Verify the actual saved source reopens, not just an in-memory scene.
 bpy.ops.wm.open_mainfile(filepath=str(blend))
 assert len([o for o in bpy.context.scene.objects if o.name.startswith('Day') and o.type=='EMPTY'])==15
 registry['worlds'].append({'quarter':quarter,'title':title,'theme':name,'blend':str(blend.relative_to(REPO)),
  'model':str((asset_dir/'world.glb').relative_to(ROOT/'assets/village')).replace('\\','/'),
  'navigation':str((asset_dir/'navigation.json').relative_to(ROOT/'assets/village')).replace('\\','/'),
  'mapImage':str(image.relative_to(ROOT)).replace('\\','/'),'mapPoints':map_points,'stages':stages,
  'preview':str(preview),'sourceOpenedAgain':True,'walkableCells':sum(h is not None for h in heights),
  'blendSha256':hashlib.sha256(blend.read_bytes()).hexdigest(),'glbBytes':(asset_dir/'world.glb').stat().st_size})
 print('WORLD_COMPLETE',quarter,len(bpy.context.scene.objects),registry['worlds'][-1]['walkableCells'])

dest=ROOT/'assets/village/quarter_worlds.json';dest.write_text(json.dumps(registry,indent=2)+'\n')
(REPO/'docs/quarter-worlds/world-registry.json').write_text(json.dumps(registry,indent=2)+'\n')
print('ALL_WORLDS_SAVED',folder)
