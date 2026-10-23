import bpy,json
s=bpy.context.scene
print('DASHBOARD_INSPECT',json.dumps({'frames':[s.frame_start,s.frame_end],'fps':s.render.fps/s.render.fps_base,'resolution':[s.render.resolution_x,s.render.resolution_y],'camera':s.camera.name if s.camera else None,'engine':s.render.engine,'objects':len(s.objects),'actions':[(a.name, list(a.frame_range)) for a in bpy.data.actions]},default=str))
for ob in s.objects:
 if ob.type in ['ARMATURE','CAMERA'] or ob.animation_data:print('ANIM_OBJECT',ob.name,ob.type)
s.render.engine='CYCLES';s.cycles.samples=8;s.render.resolution_percentage=35;s.render.filepath=r'C:/Users/Quinjoa/Documents/Codex/2026-09-26/cou/outputs/edulearn/build/dashboard-running-source.png';s.frame_set(s.frame_start);bpy.ops.render.render(write_still=True)
