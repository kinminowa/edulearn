import bpy,json
s=bpy.context.scene
s.frame_set(1);first={o.name:list(o.matrix_world.translation) for o in s.objects if o.animation_data}
s.frame_set(481);last={o.name:list(o.matrix_world.translation) for o in s.objects if o.animation_data}
print('LOOP_MAX_TRANSLATION_DELTA',max(sum((a-b)**2 for a,b in zip(first[n],last[n]))**.5 for n in first))
print('VIDEO_FORMATS',[x.identifier for x in s.render.image_settings.bl_rna.properties['file_format'].enum_items])
s.render.engine='BLENDER_EEVEE';s.render.resolution_percentage=100
if hasattr(s.eevee,'taa_render_samples'):s.eevee.taa_render_samples=8
s.render.filepath=r'C:/Users/Quinjoa/Documents/Codex/2026-09-26/cou/outputs/edulearn/build/dashboard-running-eevee.png';s.frame_set(1);bpy.ops.render.render(write_still=True)
