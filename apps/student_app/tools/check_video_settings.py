import bpy
s=bpy.context.scene
print('RENDER',[p.identifier for p in s.render.bl_rna.properties if any(k in p.identifier for k in ['media','video','ffmpeg'])])
print('IMAGE',[p.identifier for p in s.render.image_settings.bl_rna.properties])
