# Four-character selection

Active source: Downloads/Chibi2_All4_Lineup1.blend. The original is unchanged.

All four active models, including Rizal, are exported from this latest lineup. The UI names follow the user's original Figma reference: Jose Rizal, Gabriela Silang, Andres Bonifacio and Melchora Aquino. Blender group mapping: JoseRizal_Root, GirlBook_Root, BoyBolo_Root, GirlFlag_Root respectively.

Flow: login → choose character → home → Quest dashboard → Play → map.
The homepage Change character button reopens selection. Each selection is explicitly confirmed and saved with local preview progress. Saved choices are restored next session. This prototype has one learner profile per installation; production per-student identity still requires Firebase enrollment.

Assets: assets/models/{rizal,gabriela,andres,melchora}_lineup2.glb and matching assets/images/*_lineup2_marker.png. Each model has a basic Greeting rig and facial morph targets. Book-holding characters use a subtle greeting to preserve their prop pose. Existing older assets are inactive and retained for recovery.
