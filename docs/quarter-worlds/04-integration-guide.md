# Integration and saved progress

## Asset inventory

Existing Q1 assets remain in `apps/student_app/assets/village/venues/a/`. The new editable sources are `apps/student_app/design_sources/quarter_worlds/v002/Q2_QuestWorld.blend`, Q3 and Q4 in the same directory. Runtime exports are `assets/village/quarters/q{2,3,4}/v002/{world.glb,navigation.json}`. Portrait maps are `assets/images/ap6-q{2,3,4}-quest-map-v002.png`. `quarter_worlds.json` records stage coordinates, map projections, source hashes, export sizes and successful source reopen checks.

`tools/build_quarter_worlds.py` creates a new version directory, appends reusable Q1 vegetation, creates distinct geometry/lighting, exports meshes and navigation, and saves/reopens sources. Editable stage entry/encounter/destination empties remain in each .blend. Active exports need no external image textures. Partial v001 is preserved; v002 is the complete active revision.

## Course generation

`tools/ap6_school_bank.cjs` holds 23 new topic records; chapter one reuses the original territory activities. `tools/build_school_ap6.cjs` maps the topics to the registry and writes identical student/server catalogs. `tools/build_grade_quests.cjs` generates the baseline then reapplies this school AP6 catalog. The source mapping for all 24 chapters is in `AP6-school-course-inventory.json` at the outputs root.

## Flutter and Three.js

`QuarterJourneysScreen` groups chapters by quarter, shows completion and enforces prerequisites. `JourneyMapScreen(venueId: ...)` uses that world's render/projected markers. `VillageScreen` passes integer choice answers or integer-array structured answers to the store. `learning_activity.mjs` renders touch/keyboard select controls; matching/ordering require complete permutations.

`Curriculum` accepts schema 4's variable chapter count. `JourneyProgress` derives quarter/year completion. `TESTER_PREVIEW=true` with `PREVIEW_GRADE=6` starts an offline review build using the same catalog/progression. It is not a connected enrollment account.

## Trusted cloud actions and teacher controls

`getStudentQuestTrack` selects the class grade server-side, pins its catalog and redacts answer keys/explanations. `studentAction` validates track, day, teacher gate and response shape before granting a once-only claim. Invalid/repeated answer indices cannot earn structured-task rewards. Feedback follows answer checking; action-ID replay retains the original result.

New AP6 identity: `ap6-pcc-2025-v1`. Old Grade 6 starter progress/catalog is archived before migration, without crediting unrelated school lessons. Grade changes archive/restore the corresponding prior track. Existing students keep pinned teacher revisions. Published edits apply to new course entrants; they do not replace future lessons in an already pinned course.

Teacher dashboards review all 24 chapters, edit choice evidence/questions/options/feedback, publish revisions and gate chapters. Matching/ordering tasks are review-only in this editor. Progress rows expose quarter totals and year completion. Admin grade/class assignment retains the authoritative enrollment workflow.

## Limits

Headless Chrome diagnostics load actual Q2–Q4 GLBs and exercise controls with synthetic progress; they do not establish Android frame rates or represent a real learner completing the year. Live Firebase deployment/billing are outside this offline review release. Teachers must review authored activities against full lessons and resolve source quarter/date overlaps. Grade 4–5 school sequences and a complete reviewed Chinese/English glossary for new terms are still needed.
