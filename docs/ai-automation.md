# EduLearn live sync and AI automation (Phases 1–4)

"AI drafts, teacher approves": every AI output is saved as a draft and reaches students only
after a teacher publishes it. All model calls run in Supabase Edge Functions with server-side
secrets; client apps never hold an AI key.

## What each phase added

| Phase | Teacher / admin sees | Backend |
|---|---|---|
| 1 Live sync | XP, coins, collectibles and quest days update on Teacher → Students/Rewards and Admin → Students without reloading | Realtime events trigger fresh reads; a read that arrives mid-fetch triggers a follow-up read; 5 s recovery poll |
| 2 AI quiz generator | Classwork → **Generate quiz with AI** (PDF, DOCX, TXT, pasted text or topic) → editable review (regenerate/delete per item) → Publish | `ai-api` Edge Function, `_shared/ai_service.ts`, `ai_quiz_drafts`, atomic daily limits |
| 3 Smart lessons and grading | Classwork → **Smart lesson upload** → lesson draft → **Publish and make a quiz**; **AI-checked answers** review queue; students see "Review what you missed" | `answer_reviews` queue, `grading-worker` (pg_cron, every minute), `get_activity_feedback` |
| 4 Insights and admin automation | Analytics → **Class insights** (weak topics, inactive learners, most-missed items), **Generate remedial quiz**, weekly AI summary (approve/dismiss); Admin → Teachers → **Import CSV**; Admin → Reports (built every Monday 6:00 AM, Excel/PDF download) | `class_insights`, `school_reports` + pg_cron, `automation-worker`, private `school-reports` bucket |

## Adding the real AI key

Without a key the **mock provider** runs (offline, free, deterministic) and every AI button
still works. To use a real model:

1. Copy `supabase/ai.env.example` to `supabase/.env.ai.local` (ignored by Git).
2. Put **one** key in it:
   - Gemini (default, cheapest): `AI_PROVIDER=gemini` and `GEMINI_API_KEY=…` from Google AI Studio.
   - Claude: `AI_PROVIDER=claude` and `ANTHROPIC_API_KEY=…` (model `claude-haiku-5-5`).
3. Upload it as Edge Function secrets:
   `npx supabase secrets set --env-file supabase/.env.ai.local --project-ref <project-ref>`
4. Nothing to redeploy. The next request uses the new provider (the "Practice mode" badge disappears).

Cost guards (same file): `AI_DAILY_LIMIT_PER_TEACHER` (default 10 generations or regenerations
per teacher per day), `AI_SCHOOL_DAILY_LIMIT` (200), `AI_MAX_ITEMS` (30), `AI_MAX_INPUT_CHARS`
(24 000). Limits are reserved atomically in Postgres and refunded when the provider fails.
Background grading and scheduled reports use their own counters, so they never use up a
teacher's allowance.

## Background jobs (one-time setup per project)

`pg_cron` schedules are created by the migrations. The workers need a shared secret:

1. Generate a long random value and add `EDULEARN_AUTOMATION_SECRET=<value>` to the same ignored
   env file; upload it with `supabase secrets set` as above.
2. Tell the database where the workers are (run once in the SQL editor; replace both values):

```sql
insert into private.automation_dispatch(id,url,secret) values
  ('grading','https://<ref>.supabase.co/functions/v1/grading-worker','<secret>'),
  ('automation','https://<ref>.supabase.co/functions/v1/automation-worker','<secret>')
on conflict(id) do update set url=excluded.url, secret=excluded.secret;
```

Schedules (UTC): answer grading every minute; school reports Sunday 22:00 (Monday 06:00
Manila); weekly AI summaries Sunday 22:30.

## Deploying (test project first)

```powershell
cd supabase
npx supabase db push --project-ref <ref>
npx supabase functions deploy ai-api grading-worker automation-worker --project-ref <ref> --use-api --no-verify-jwt
```

The functions check the user JWT (ai-api) or the dispatch secret (workers) themselves, like the
existing lesson-api and notify-email.

## Running locally against a project

```powershell
cd apps/teacher_web   # then apps/admin_web on port 8082
$qaOutput = Join-Path (Get-Location).Path 'build/qa-web'
C:\flutter\bin\flutter.bat build web --release --no-pub --no-wasm-dry-run --dart-define-from-file=../../supabase/client.qa.local.json -o $qaOutput
node ../../tools/serve-local.cjs $qaOutput 8081
```

Use an absolute output path on Windows: a relative `-o` path can leave an incomplete
asset bundle or fail shader compilation. Verify `assets/FontManifest.json` exists
before serving the build. Stop each dashboard server before building the next app.
These acceptance commands use the disposable QA configuration.

## Tests

```powershell
cd supabase; npm.cmd test                          # SQL rules (PGlite), Edge handlers, extraction
cd apps/teacher_web; C:\flutter\bin\flutter.bat test --no-pub   # same for admin_web, student_app, packages/*
```

Live acceptance against a **disposable test project** (never one with real students):
`supabase/scripts/qa-live.mjs` (`seed`, `play`, `ai`, `grading`, `automation`, `cleanup`).
It needs `EDULEARN_QA_REF` and `EDULEARN_QA_WORKDIR` (a folder linked only to that project), and
`supabase/client.qa.local.json`. It refuses to run against the project in `client.local.json`.

## Privacy

- Quiz and lesson generation send only lesson text or a topic.
- Answer checking sends only the question, answer key and the learner's response text.
- Class summaries send anonymous aggregates; inactive learners appear as "Learner 1", "Learner 2"
  and names are restored only on the teacher's own screen.
- Drafts, answer keys and explanations are never part of the student activity data; explanations
  are shown to a learner only after the score is visible and no retake remains.
