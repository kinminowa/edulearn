# Animated pre-game dashboard

Source: design_sources/Dashboard_Background_Running.blend, copied from the user's Downloads on 2026-10-20. The original is not modified.

The authored BACKGROUND_CAMERA and frames 1–480 are rendered as a silent 16-second H.264 loop at 30 fps, 360 × 640 for mobile playback. The scene's character and cloud movement is preserved. The previous static background and separate 3D lineup are no longer displayed on this dashboard. Home, character selection and gameplay models are unchanged.

Flutter uses assets/videos/dashboard_running.mp4 with assets/images/dashboard_running_poster.png while loading, on failure or with reduced motion. The video is muted, loops, and pauses while the route is covered or the app is inactive. Existing dashboard controls stay above it.

Re-export using Blender 5.2:

blender --background design_sources/Dashboard_Background_Running.blend --python tools/render_dashboard_running.py

For the local web preview, tools/serve-student-preview.cjs serves MP4 byte ranges so playback and looping can seek correctly. Run it after building to build/beach-preview.
