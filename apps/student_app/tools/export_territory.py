import bpy,json,os,math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from pathlib import Path
root=Path(__file__).resolve().parents[1];out=root/'assets/village/venues/a';out.mkdir(parents=True,exist_ok=True)
# Export the supplied scene, preserving geometry and material assignments.
bpy.ops.export_scene.gltf(filepath=str(out/'world.glb'),export_format='GLB',export_cameras=False,export_lights=False,export_animations=False)
walk_names=['Terrain','Path_Main','Path_Branch_1','Path_Branch_2','Path_Branch_3','Path_Branch_4','Small_Island','Village_Dock','Island_Boardwalk','Harbor_Piers','Viewpoint_Deck','Observation_Deck','Map_Pavilion']
verts=[];polys=[]
for name in walk_names:
 o=bpy.data.objects.get(name)
 if not o:continue
 start=len(verts);verts.extend([o.matrix_world@v.co for v in o.data.vertices]);polys.extend([tuple(start+i for i in p.vertices) for p in o.data.polygons])
bvh=BVHTree.FromPolygons(verts,polys)
colliders=[]
for o in bpy.context.scene.objects:
 if o.type!='MESH':continue
 n=o.name;b=[o.matrix_world@Vector(v) for v in o.bound_box]
 lo=[min(v[i] for v in b) for i in range(3)];hi=[max(v[i] for v in b) for i in range(3)]
 if any(t in n for t in ['Palm','Tree','Banana','Torch']):colliders.append({'kind':'circle','x':o.location.x,'z':-o.location.y,'radius':.25 if 'Torch' in n else .4})
 elif any(n.startswith(t) for t in ['House_','Warehouse_','Rock_','Market_Stall','Harbor_Crate','NetRack','Lighthouse','Watchtower','Relief_Map_Table','Viewpoint_Telescope','Observation_Telescope']):colliders.append({'kind':'box','minX':lo[0],'maxX':hi[0],'minZ':-hi[1],'maxZ':-lo[1]})
def blocked(x,z):
 for c in colliders:
  if c['kind']=='circle':
   if math.hypot(x-c['x'],z-c['z'])<c['radius']+.27:return True
  elif c['minX']-.27<x<c['maxX']+.27 and c['minZ']-.27<z<c['maxZ']+.27:return True
 return False
# Baked surface heights prevent water-walking and make pathfinding/height tests deterministic.
step=.3;minx=-22;minz=-85;nx=151;nz=324;heights=[]
for iz in range(nz):
 z=minz+iz*step
 for ix in range(nx):
  x=minx+ix*step
  hit,normal,_,_=bvh.ray_cast(Vector((x,-z,15)),Vector((0,0,-1)),25)
  y=hit.z if hit is not None else -99
  # Exclude handrails and the pavilion's structural upper surfaces.
  if 70.4<-z<82.8 and -7.8<x<3.8:
   for _ in range(12):
    if y<1.55:break
    hit,normal,_,_=bvh.ray_cast(Vector((x,-z,y-.03)),Vector((0,0,-1)),25);y=hit.z if hit is not None else -99
  if 27.7<-z<33.3 and -3.4<x<2.2 and y>5.4:y=5.23
  heights.append(round(y,3) if y>.09 and normal is not None and normal.z>.45 and not blocked(x,z) else None)
json.dump({'step':step,'minX':minx,'minZ':minz,'nx':nx,'nz':nz,'heights':heights},open(out/'navigation.json','w'),separators=(',',':'))
print('NAVIGATION',sum(x is not None for x in heights),'walkable cells')
# Overview is rendered from this source, with no edits saved to the .blend.
scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE';scene.render.resolution_x=540;scene.render.resolution_y=800;scene.render.resolution_percentage=100
cam=bpy.data.objects.get('OVERVIEW_CAMERA');scene.camera=cam;cam.location=(20,-12,100);target=Vector((5,38,0));cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=113
scene.render.filepath=str(root/'assets/images/territory-map.png');bpy.ops.render.render(write_still=True)

