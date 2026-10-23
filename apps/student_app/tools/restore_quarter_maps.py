"""Run through open Blender MCP: original winding-map composition, new themes.
No original source, v002 world or existing map render is overwritten.
"""
import bpy, json, math, hashlib
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

ROOT=Path(r'C:/Users/Quinjoa/Documents/Codex/2026-10-21/google-drive-plugin-google-drive-openai-2/outputs/edulearn/apps/student_app')
OUTPUT=ROOT.parents[2]
DEST=ROOT/'design_sources/quarter_maps/restored_v2'
DEST.mkdir(parents=True,exist_ok=True)
registry=[]
original_window_scene=bpy.context.window.scene
for q in (2,3,4):
 with bpy.data.libraries.load(r'C:/Users/Quinjoa/Downloads/QuestMap_Teritoryo.blend',link=False) as (src,dst):dst.scenes=src.scenes
 scene=dst.scenes[0];scene.name=f'Q{q}_Winding_QuestMap_Restored';bpy.context.window.scene=scene
 # Hide baked progress, numbers and first-quarter topic icons: Flutter draws progress.
 for obj in scene.objects:
  if obj.name.startswith(('Node_','Icon','Landmark_','Gate_Text')):obj.hide_render=True
 # Local materials prevent cross-quarter recolors through linked data.
 mats={}
 palettes={2:{'grass':(.30,.52,.27,1),'water':(.12,.44,.49,1),'path':(.80,.63,.35,1)},3:{'grass':(.35,.51,.34,1),'water':(.23,.47,.60,1),'path':(.70,.67,.52,1)},4:{'grass':(.35,.60,.32,1),'water':(.18,.51,.51,1),'path':(.87,.72,.43,1)}}
 for obj in scene.objects:
  if obj.type!='MESH':continue
  obj.data=obj.data.copy()
  for slot in obj.material_slots:
   if not slot.material:continue
   original=slot.material
   if original.name not in mats:mats[original.name]=original.copy()
   slot.material=mats[original.name];m=slot.material
   key='grass' if 'qgrass' in original.name else 'water' if 'river' in original.name.lower() else 'path' if 'qpath' in original.name else None
   if key:
    color=palettes[q][key];m.diffuse_color=color
    if m.use_nodes:
     bsdf=next((n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None)
     if bsdf:bsdf.inputs['Base Color'].default_value=color
 # Append recognizable landmarks from each actual gameplay world.
 prefix={2:('Archive_Walls','Archive_Roof','Archive_Door','Archive_Window'),3:('Forum_',),4:('Pavilion_','Democracy_Pavilion')}[q]
 with bpy.data.libraries.load(str(ROOT/f'design_sources/quarter_worlds/v002/Q{q}_QuestWorld.blend'),link=False) as (src,dst):
  dst.objects=[n for n in src.objects if n.startswith(prefix)]
 props=[o for o in dst.objects if o and o.type=='MESH']
 col=bpy.data.collections.new(f'Q{q}_Gameplay_Landmark');scene.collection.children.link(col)
 for obj in props:col.objects.link(obj)
 bpy.context.view_layer.update()
 if props:
  corners=[o.matrix_world@Vector(c) for o in props for c in o.bound_box]
  lo=Vector(tuple(min(v[i] for v in corners) for i in range(3)));hi=Vector(tuple(max(v[i] for v in corners) for i in range(3)))
  center=(lo+hi)*.5;scale=3.3/max(hi.x-lo.x,hi.y-lo.y,hi.z-lo.z)
  # Place landmark by the central left bank, outside interactive node centers.
  target=Vector(((-3.8,8.7,.8) if q != 3 else (4.1,9.4,1.2)))
  for obj in list(scene.objects):
   if obj.name.startswith(('BloomTree','Palm','Bush')) and (obj.location.xy-target.xy).length < 2.5:obj.hide_render=True
  for obj in props:
   obj.location=(obj.location-Vector((center.x,center.y,lo.z)))*scale+target;obj.scale*=scale;obj.name=f'Q{q}_Map_'+obj.name
 scene.camera=next(o for o in scene.objects if o.type=='CAMERA')
 scene.render.engine='CYCLES'
 scene.cycles.samples=16;scene.cycles.use_denoising=True
 scene.render.resolution_x=600;scene.render.resolution_y=1067;scene.render.resolution_percentage=100
 scene.render.image_settings.file_format='PNG'
 bpy.context.view_layer.update()
 nodes=sorted([o for o in scene.objects if o.name.startswith('Node_') and '_Base' in o.name],key=lambda o:o.name)[:5]
 points=[]
 for node in nodes:
  p=world_to_camera_view(scene,scene.camera,node.matrix_world.translation);points.append({'x':round(p.x,6),'y':round(1-p.y,6)})
 image=ROOT/f'assets/images/quest-q{q}-restored-v2.png';scene.render.filepath=str(image)
 bpy.ops.render.render(write_still=True,scene=scene.name)
 blend=DEST/f'Q{q}_QuestMap.blend';bpy.data.libraries.write(str(blend),{scene},fake_user=True)
 registry.append({'quarter':q,'blend':str(blend),'mapImage':f'assets/images/{image.name}','mapPoints':points,'sha256':hashlib.sha256(blend.read_bytes()).hexdigest()})
 bpy.context.window.scene=original_window_scene
(DEST/'map-registry.json').write_text(json.dumps(registry,indent=2))
result={'savedMaps':registry,'originalPreserved':True}
