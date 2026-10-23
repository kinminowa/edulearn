import bpy,json
from pathlib import Path
root=Path(__file__).resolve().parents[1]
clip=bpy.data.movieclips.load(str(root/'assets/videos/dashboard_running.mp4'))
print('VIDEO_VERIFIED',json.dumps({'size':list(clip.size),'frames':clip.frame_duration,'fps':clip.fps,'bytes':(root/'assets/videos/dashboard_running.mp4').stat().st_size}))
assert clip.frame_duration==480 and tuple(clip.size)==(360,640)
