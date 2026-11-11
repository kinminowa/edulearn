# Manual System Test Checklist (Section 4.4.3) — what is still left

Status on 11 November 2026, after automating everything that could be done safely on the test laptop.

| ID | Status | What was already done (evidence in `evidence/`) |
|---|---|---|
| ST-18 | **Done – Pass** | SQL injection typed into the live teacher and admin sign-in forms in Chrome; 4 of 4 attempts refused (`ST-18/`) |
| ST-19 | **Done – Pass** | Demo teacher signed in, typed `/admin/`, got "This account isn't an administrator"; signed out (`ST-19/`) |
| ST-20 | **Done – Pass** | Firefox 141: 6 of 6 pages work (`ST-20/`). Android Chrome: checked by the proponents on TECNO KL5, OPPO and POCO X6 (10 Nov 2026) |
| ST-21 | **Done – Pass** | Proponents' phone test on TECNO KL5, OPPO and POCO X6 (10 Nov 2026); build 35 APK install and join form also checked on the emulator (`ST-21/`) |
| ST-22 | **Done – Pass** | App opened within 3 seconds on the three phones (proponents' test, 10 Nov 2026); emulator times not used |
| ST-23 | **Done – Pass (simulation)** | 30 simulated students at once on the complete server code: average 1.28 s, slowest 1.89 s, 0 failed (`ST-23/`) |
| ST-24 | **Incomplete** | Started 11 Nov 2026, 22:20; stopped after about 1 hour because the computer ran low on memory. First hour: 60 cycles, 0 errors, 0 data mismatches, 11 of 11 live checks passed. Repeat the full 8 hours: `cd supabase && node ../tools/chapter4/soak.mjs 8 ../docs/chapter4/evidence/ST-24` |

## Still to do

| ID | Steps | Pass when |
|---|---|---|
| ST-24 | On a computer with nothing else heavy running (for example overnight), from the `supabase` folder run `node ../tools/chapter4/soak.mjs 8 ../docs/chapter4/evidence/ST-24`. When it ends, open `ST-24/ST-24-summary.json`. | `"pass": true` (no errors, no data mismatches, no failed live checks) |

Optional, to strengthen ST-22 for the panel: write down the actual opening time on each phone (stopwatch, average of 5 tries).

## Note on the ST-08 correction

The server now refuses locked heroes (ST-08). This correction is committed (`6c93bc1`, branch `chapter4/testing-evaluation`) but **not yet deployed**. Until the `student-api` function is redeployed, the live system still accepts locked heroes when the request is sent directly, so do not mark ST-08 as fixed on the live system before deployment.
