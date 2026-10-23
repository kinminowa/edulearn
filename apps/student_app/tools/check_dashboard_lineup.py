import bpy
from mathutils import Vector
from pathlib import Path
root=Path(r'C:/Users/Quinjoa/Documents/Codex/2026-09-26/cou/outputs/edulearn')
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(root/'assets/models/dashboard_lineup.glb'))
s=bpy.context.scene
s.frame_set(18)
bpy.ops.object.camera_add(location=(0,-4.8,1.3))
cam=bpy.context.object;cam.rotation_euler=(Vector((0,0,.45))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=3.0;s.camera=cam
bpy.ops.object.light_add(type='AREA',location=(0,-3,4));bpy.context.object.data.energy=450;bpy.context.object.data.shape='DISK';bpy.context.object.data.size=5
s.world=bpy.data.worlds.new('World');s.world.use_nodes=True;s.world.node_tree.nodes['Background'].inputs[0].default_value=(.7,.8,.9,1);s.world.node_tree.nodes['Background'].inputs[1].default_value=.6
s.render.engine='CYCLES';s.cycles.samples=8;s.render.resolution_x=900;s.render.resolution_y=420;s.render.resolution_percentage=100;s.render.film_transparent=True;s.render.filepath=str(root/'build/lineup-check.png')
bpy.ops.render.render(write_still=True)
