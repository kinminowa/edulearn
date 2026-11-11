#!/usr/bin/env bash
# Chapter 4: runs every Chapter 4 test and the full existing automated suite, and prints a summary.
# Usage (Git Bash, from the repository root): bash tools/chapter4/run-all-tests.sh > result.txt
R="$(cd "$(dirname "$0")/../.." && pwd)"
sum(){ grep -aE '^ℹ (tests|pass|fail) ' | tr '\n' ' '; }
echo "EduLearn Chapter 4 full test run - $(date '+%Y-%m-%d %H:%M %z') - commit $(git -C "$R" rev-parse --short HEAD) + working-tree changes:"
git -C "$R" status --short | sed 's/^/   /'
echo
echo "== Chapter 4 tests"
cd "$R/supabase" && npm run --silent build:engine >/dev/null
for f in unit integration system; do echo "chapter4/$f: $(node --test tests/chapter4/$f.test.mjs 2>&1 | sum)"; done
echo "chapter4/client (flutter): $(cd "$R/packages/edulearn_backend" && flutter test --no-pub test/chapter4 2>&1 | grep -aoE '\+[0-9]+( -[0-9]+)?: (All tests passed|Some tests failed)[^\r]*' | tail -1)"
echo
echo "== Existing automated suite (regression)"
echo "supabase backend: $(cd "$R/supabase" && npm test 2>&1 | sum)"
echo "legacy edulearn functions (unit + typecheck): $(cd "$R/apps/student_app/firebase/functions" && npm test 2>&1 | sum) typecheck_exit=$(cd "$R/apps/student_app/firebase/functions" && npm run --silent typecheck >/dev/null 2>&1; echo $?)"
echo "legacy teacher-portal functions: $(cd "$R/firebase/functions" && npm test 2>&1 | sum)"
echo "student web logic: $(cd "$R/apps/student_app" && node --test test/*_test.mjs 2>&1 | sum)"
echo "release tooling: $(cd "$R" && node --test tools/release-version.test.mjs tools/release-evidence.test.mjs tools/fingerprint-portal.test.mjs 2>&1 | sum)"
for p in packages/edulearn_backend packages/edulearn_core packages/edulearn_ui apps/admin_web apps/teacher_web apps/student_app; do
  echo "$p (flutter): $(cd "$R/$p" && flutter test --no-pub 2>&1 | grep -aoE '\+[0-9]+( ~[0-9]+)?( -[0-9]+)?: (All tests passed|Some tests failed)[^\r]*' | tail -1)"
done
echo "flutter analyze: $(cd "$R" && flutter analyze --no-pub --no-fatal-warnings --no-fatal-infos 2>&1 | tail -1)"
echo DONE
