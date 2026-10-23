# Homepage stone stage

Uses Stone_Big and Stone_Small from Downloads/Props_Stones.blend. Both original Downloads files remain unchanged.

Each active character has a separate assets/models/{id}_home_stones.glb and an editable {id}_HomeStones.blend. The homepage chooses this scene. Selection, map markers and activity completion keep their existing character-only assets.

The stones are scaled per character and flattened into low platforms to follow the supplied homepage reference. Character foot placement is based on ray intersections with the large stone. Both stone meshes are static and independent of the Greeting animation. The homepage camera has a slightly elevated view to show the platform top.
