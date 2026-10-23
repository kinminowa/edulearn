# Dashboard, map, and classroom

The Android app uses the existing renders of `Dashboard_Background.blend` and
`QuestMap_Teritoryo.blend` from Downloads. These are Blender-rendered backgrounds,
not additional live 3D viewers. The character and in-game world keep their existing
3D implementations.

Quest buttons align to the six platform centers projected from the map's Blender
camera. Pages cover all 25 curriculum day slots. Numeric labels, completion,
locks, rewards, and world entry continue to use the same curriculum and saved
progress. Only Venue A currently has playable game content; pagination does not
unlock or manufacture new venues. The character marker appears on its actual
current page only.

Classroom is available from the pre-game dashboard. Testers can read the sample
curriculum objectives without Firebase or a join code. Enrolled students also have
an entry to their teacher's published manuscripts using the existing class-scoped
Firebase reader. No teacher or admin dashboard is added.

Validation: targeted analyzer passed; both new screen/navigation tests and all
nine existing journey tests passed (11 total).
