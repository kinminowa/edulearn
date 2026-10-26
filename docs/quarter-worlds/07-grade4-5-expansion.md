# Grade 4 and 5 course expansion — 26 October 2026

## Requirement and content basis

The user clarified that Grades 4, 5 and 6 use one app, the same controls, characters, worlds and progression system, with different grade-specific educational information. Every grade requires 120 learning days. The user authorized original authored material based on research when the Grade 4–5 school sequences could not be located.

The earlier audit and a fresh repository, Downloads and connected Drive search found no school-approved Grade 4–5 modules. The official [DepEd MATATAG Araling Panlipunan guide, August 2023](https://www.deped.gov.ph/wp-content/uploads/1-FINAL-MATATAG-Araling-Panlipunan-CG-2023-Grades-4-10.pdf) was downloaded and its Grade 4 pages 16–20 and Grade 5 pages 22–30 extracted for research. DepEd links the full guide from its [curriculum landing page](https://www.deped.gov.ph/revised-k-to-10-curriculum/).

These courses contain original guided practice, not copied school worksheets, not a school-approved scope-and-sequence, and not a claim of exhaustive competency coverage. Content and translations retain `teacher-review-pending` status. The 25/25/35/35 day allocation matches EduLearn's existing map pagination; it is an application design choice, not a DepEd-prescribed timetable.

## Course organization

| Grade | Q1 — 25 days | Q2 — 25 days | Q3 — 35 days | Q4 — 35 days |
|---|---|---|---|---|
| 4 | Philippine geography, map tools, territory, physical/human geography | Resources, production, livelihoods, economic challenges and sustainable projects | State elements, institutions, public services, accountability and participation | Citizenship, dignity, rights, responsibilities, culture and civic projects |
| 5 | Historical inquiry, formation of the archipelago, early people and communities | Material/non-material culture, beliefs, Islam/sultanates, arts and Asian connections | Colonization, policies, labor/trade, cultural adaptation and diverse responses | National consciousness, international/local factors, secularization, GOMBURZA and reform writing |
| 6 | Existing 25-day school-sequence course | Existing 25-day school-sequence course | Existing 35-day school-sequence course | Existing 35-day school-sequence course |

Each grade now has 24 five-day content groups and 120 distinct daily readings, titles and objectives. Grade 6's catalog remains unchanged. Grades 4 and 5 retain their original 20 starter IDs, evidence, questions, answer keys and reward values; each adds 100 authored days. All new lessons use the same validated quarter layouts, existing character roster and normal game actions. No separate grade APKs or copied Grade 6 historical readings are introduced.

Every added day includes Filipino evidence, a question with distinct alternatives, an answer key and feedback, an English guide, sources, derived exploration clues and Chinese explanations. Simplified explanations are authored alongside the lesson evidence; traditional script conversion is recorded in `tools/grade45/traditional.json`. Script conversion and automated matching do not replace human translation review. The existing source-reading equality check rejects stale translations after teacher edits.

## Research references

The curriculum guide supplies topic/competency framing. Supporting institutional references include:

- [PAGASA: Climate of the Philippines](https://www.pagasa.dost.gov.ph/information/climate-philippines)
- [1987 Constitution](https://officialgazette.gov.ph/constitutions/1987-constitution/) — territory, institutions and citizenship; original educational examples do not provide individual legal advice
- [National Museum: Baybayin](https://www.nationalmuseum.gov.ph/exhibitions/anthropology/baybayin/)
- [National Museum: Butuan](https://www.nationalmuseum.gov.ph/our-museums/regional-area-and-site-museums/butuan/)
- [National Museum: Fossils](https://www.nationalmuseum.gov.ph/our-collections/archaeology/fossils/)
- [National Museum: Tabon Cave overview](https://weblinks.nationalmuseum.gov.ph/wp-content/uploads/2023/07/03110829/Briefer-on-Tabon-Cave.pdf)
- [NHCP: GOMBURZA execution-site marker](https://philhistoricsites.nhcp.gov.ph/registry_database/gomburza-execution-site/)
- [NHCP: La Solidaridad collection metadata](https://memory.nhcp.gov.ph/contributed-collections/?posts_per_page=10&ptermid=642) — publication volumes verified; access-restricted volumes were not read
- [Suez Canal Authority](https://www.suezcanal.gov.eg/English/Pages/default.aspx)
- [NCCA Philippine History Source Book](https://ncca.gov.ph/wp-content/uploads/2021/09/PHILIPPINE-HISTORY-SOURCE-BOOK-FINAL-SEP022021.pdf) — supplementary existing reference; not represented as a fully inspected replacement school module

Fictional civic examples are explicitly described as examples. Content avoids invented historical quotations, current officeholders and unsupported precise dates. Different precolonial and colonial experiences are not reduced to one uniform national story.

## Generation and pinned-progress upgrade

`apps/student_app/tools/grade45/g4-q1.txt` through `g5-q4.txt` contain 200 authored daily records in eight fields: title, reading, question, correct answer, two alternatives, English explanation and simplified Chinese explanation. A `#` line defines a five-day group and reference IDs. `build_grade45.cjs` validates counts and fields, uses the shared layouts, and updates both app and server catalogs and the translation bank. `build_grade_quests.cjs` invokes it after the existing Grade 6 builder. Generation uses Node without a network service or new application dependency.

`grade_quests_starters.json` preserves the former Grade 4–5 catalogs. The upgrade keeps the same track and lesson IDs, inserts the additional groups, and preserves pinned teacher evidence, answer keys, custom rewards and school revision metadata. Authenticated server state and the old catalog determine retained completion/claim credits; arbitrary new lesson credit is never granted. Unknown custom layouts are not silently dropped.

The server repositions an existing learner at the earliest unfinished added prerequisite where needed. All legitimately earned old completions and rewards remain. The Flutter restore path recognizes only the retention IDs supplied by the authenticated pinned catalog; ordinary forged future completions remain rejected. Both runtimes require all preceding groups for new progression so retained later starter completions cannot skip new material. Grade changes continue to use distinct tracks and server-side archives.

## Verification evidence

Local evidence is retained under `work/grades-2026-10-26`, including curriculum research, generated-content checks, full-course engine tests, world navigation, Flutter restore/map/character tests, Edge-handler tests and real hosted staging journeys. This directory also holds private fixtures and credentials and must not be committed or bundled into a client.

The full-course automated checks exercise all 120 days of each grade. Phone acceptance uses normal enrollment and first-lesson actions plus separately identified synthetic prerequisites for later-quarter scene checks; seeded setup must not be described as a manual playthrough of every day. Production deployment and APK distribution are separate from staging verification and must be reported using executed evidence.
