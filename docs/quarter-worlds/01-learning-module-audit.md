# Learning-module audit — 22 October 2026

**Source update:** The user subsequently supplied the school AP6 scope-and-sequence for A.Y. 2025–2026. It is now integrated as 24 chapters / 120 learning days. See `03-source-update.md` for topics and editorial ambiguities. The findings below describe the initial audit; full lesson modules and Grade 4–5 school sequences are still unavailable.

## Evidence and limits

The project, Downloads, Codex attachments, Codex workspaces, OneDrive Documents/Desktop and connected Google Drive were searched for Araling Panlipunan lesson modules and source Blender worlds. Relevant existing files were read rather than treating filenames as lesson evidence.

| Material | What is actually available | Use in this task |
| --- | --- | --- |
| `apps/student_app/assets/village/curriculum.json` | Legacy Q1 geography sample: territory, islands/water, maps, coastal livelihoods and care for the coast; 12 interactions across five playable days | Preserve as existing implementation; not proof of a school's approved Q1 syllabus |
| `apps/student_app/assets/village/grade_quests.json` | Previously authored starter bank: Grades 4–6, four quarters, five practice missions per quarter | Existing sample content, not an original school module; must not be relabeled as verified school lessons |
| Saved Firebase manuscripts | A 638-byte “Sample Manuscript - Ang Pilipinas”, a short test upload and synthetic integration fixtures | Explicitly connection-test content; no Q2–Q4 teaching basis |
| EduLearn research manuscript in Downloads | Scope, target learners, Monday–Thursday quests, Friday assessment, language support, teacher management and progress saving | System requirements; does not supply quarter lesson texts |
| Connected Google Doc `EduLearn_Capstone2_Week1_Development_Activity` | Approved system scope and development activities | Confirms the weekly learning loop; not a Q1–Q4 teaching module |

Connected document inspected: https://docs.google.com/document/d/1YbVfeAIMhHYklFAI8aWOGPKmCniNnVFFSaBps-Iv0i8/edit

## Actual school-module availability

| Grade | Q1 | Q2 | Q3 | Q4 |
| --- | --- | --- | --- | --- |
| 4 | Not located | Not located | Not located | Not located |
| 5 | Not located | Not located | Not located | Not located |
| 6 | Not located | Not located | Not located | Not located |

“Not located” means not found in the inspected sources, not a claim that the school has no materials. A folder path or Drive link was requested. No replacement school lessons will be invented to fill the missing modules.

## Extracted learning objectives supported by existing sample text

The geography samples ask students to recognize land and water, explain a group of islands, interpret simple map directions and symbols, connect coastal livelihood with the environment, and choose responsible coastal actions. These objectives describe the existing samples only. They cannot establish Grade 5/6 alignment or Q2–Q4 school coverage.

The other 55 starter missions remain labelled practice content requiring teacher review. Their previously selected DepEd themes are provisional in this audit; the user's instruction to inspect actual school materials takes precedence over treating that bank as a completed curriculum.

## Technical work that can proceed without missing lessons

- Audit and preserve source art.
- Create distinct editable world layouts as **unassigned drafts**, with generic encounter sockets rather than invented educational landmarks.
- Export and verify GLB scenes, walkable navigation, camera/map previews and encounter markers.
- Implement quarter selection, resume, truthful availability labels and a derived four-quarter completion achievement.
- Define a source-to-quest manifest for binding actual lesson pages to learning objectives, activities, answer keys and feedback when the modules arrive.

The module-dependent narrative, topic landmarks, puzzles, assessment questions, scaffolding and final curriculum sign-off remain pending. Draft scenes do not satisfy the requested lesson-alignment definition of done.
