# Runs every automated check. Logs go to work/verify-*.log; exits 1 if any step fails.
#   ./tools/verify.ps1               analysis, unit/widget tests, rules checks
#   ./tools/verify.ps1 -Integration  also the emulator integration suites (emulator ports must be free)
param([switch]$Integration)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$studentFunctions = Join-Path $root 'apps/student_app/firebase/functions'
$nodeVersion = node --version
$nodeMajor = ([regex]::Match($nodeVersion, '^v(\d+)\.')).Groups[1].Value
if ($LASTEXITCODE -ne 0 -or $nodeMajor -ne '22') { throw 'Verification requires Node 22. Select that runtime before running this script.' }
New-Item -ItemType Directory -Force -Path (Join-Path $root 'work') | Out-Null
$results = @()

function Step([string]$name, [string]$dir, [scriptblock]$command) {
  # Windows PowerShell 5.1 turns native stderr into error records; with 'Stop' that
  # would fail steps that merely print to stderr. Judge each step by its exit code.
  $ErrorActionPreference = 'Continue'
  $log = Join-Path $root ('work/verify-' + ($name -replace '[^A-Za-z0-9]+', '-').Trim('-') + '.log')
  Write-Host "== $name" -ForegroundColor Cyan
  Push-Location -LiteralPath (Join-Path $root $dir)
  $started = Get-Date
  try { & $command *> $log; $code = $LASTEXITCODE } catch { $_ | Out-File -Append $log; $code = 1 }
  finally { Pop-Location }
  if ($code -ne 0) { Get-Content -LiteralPath $log -Tail 20 | Write-Host }
  $script:results += [pscustomobject]@{ step = $name; ok = ($code -eq 0); seconds = [int]((Get-Date) - $started).TotalSeconds; log = $log }
}

Step 'rules generated' '.' { python tools/merge-rules.py --check }
# Errors fail the step; existing warnings/infos are reported in the log only.
foreach ($package in 'packages/edulearn_backend', 'packages/edulearn_core', 'packages/edulearn_ui', 'apps/admin_web', 'apps/teacher_web', 'apps/student_app') {
  # Scope discovery to real packages: ignored work/ may contain SDK checkouts
  # whose Windows paths exceed Flutter's recursive discovery limit.
  Step "dart analyze $package" $package { dart analyze --no-fatal-warnings }
  # One compiler/test worker avoids transient disk and memory spikes on Windows.
  Step "flutter test $package" $package { flutter test --no-pub --concurrency=1 }
}
Step 'student web logic tests' 'apps/student_app' { node --test test/*_test.mjs }
Step 'supabase backend' 'supabase' { npm test }
Step 'teacher-portal functions' 'firebase/functions' { npm test }
Step 'edulearn functions' 'apps/student_app/firebase/functions' { npm test }
Step 'edulearn typecheck' 'apps/student_app/firebase/functions' { npm run typecheck }
Step 'Firebase dependency compatibility' '.' { node --test tools/test-firebase-dependencies.cjs }
Step 'release manifest validation' '.' { node --test tools/release-version.test.mjs tools/release-evidence.test.mjs tools/fingerprint-portal.test.mjs tools/portal-sign-in.test.mjs }
Step 'firestore rules' 'apps/student_app/firebase/functions' { npm run test:rules }

if ($Integration) {
  $busy = Get-NetTCPConnection -State Listen -LocalPort 8080, 9099, 5001, 9199 -ErrorAction SilentlyContinue
  if ($busy) {
    $results += [pscustomobject]@{ step = 'integration (emulators)'; ok = $false; status = 'BLOCKED'; reason = "Emulator ports are in use: $(($busy.LocalPort | Sort-Object -Unique) -join ', ')" }
    $results | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $root 'work/verify.json') -Encoding utf8
    throw "Emulator ports are in use ($(($busy.LocalPort | Sort-Object -Unique) -join ', ')). Stop your emulators first. Completed results were saved to work/verify.json."
  }
  $env:FUNCTIONS_DISCOVERY_TIMEOUT = '90'
  $cli = Join-Path $studentFunctions 'node_modules/firebase-tools/lib/bin/firebase.js'
  Step 'integration (emulators)' '.' {
    node $cli emulators:exec --project demo-edulearn --only auth,firestore,functions,storage `
      'node --test --test-timeout=240000 --test-concurrency=1 apps/student_app/firebase/functions/integration/*.test.js firebase/functions/integration/*.test.mjs'
  }
  Step 'PubSub dependency compatibility (emulator)' '.' {
    node $cli emulators:exec --config tools/firebase-pubsub.json --project demo-edulearn --only pubsub `
      'node --test tools/test-firebase-dependencies.cjs'
  }
  # On Windows the CLI can leave the Java Firestore emulator running after exec.
  foreach ($listener in (Get-NetTCPConnection -State Listen -LocalPort 8080 -ErrorAction SilentlyContinue)) {
    $process = Get-CimInstance Win32_Process -Filter "ProcessId=$($listener.OwningProcess)"
    if ($process.CommandLine -match 'cloud-firestore-emulator.*--project_id demo-edulearn') {
      Stop-Process -Id $listener.OwningProcess
    }
  }
}

$results | Format-Table step, ok, seconds -AutoSize
$results | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $root 'work/verify.json') -Encoding utf8
if ($results.Where({ -not $_.ok }).Count -gt 0) { exit 1 }
