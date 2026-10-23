"""Render the authored dashboard camera and animation, without modifying the blend."""
import bpy
from pathlib import Path
root=Path(__file__).resolve().parents[1]
s=bpy.context.scene
assert s.camera and s.frame_start == 1 and s.frame_end == 480
s.render.engine='BLENDER_EEVEE'
s.render.resolution_percentage=100
s.render.resolution_x=360
s.render.resolution_y=640
if hasattr(s.eevee,'taa_render_samples'): s.eevee.taa_render_samples=4
if hasattr(s.render.image_settings, 'media_type'):
    s.render.image_settings.media_type='VIDEO'
s.render.image_settings.file_format='FFMPEG'
s.render.ffmpeg.format='MPEG4'
s.render.ffmpeg.codec='H264'
s.render.ffmpeg.constant_rate_factor='MEDIUM'
s.render.ffmpeg.ffmpeg_preset='GOOD'
s.render.ffmpeg.audio_codec='NONE'
s.render.filepath=str(root/'assets/videos/dashboard_running.mp4')
s.render.use_file_extension=True
s.render.fps=30
s.render.fps_base=1
s.render.film_transparent=False
bpy.ops.render.render(animation=True)
print('DASHBOARD_VIDEO_READY',s.render.filepath,flush=True)
