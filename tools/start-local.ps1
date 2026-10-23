param([switch]$BuildWeb)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root
New-Item -ItemType Directory -Force -Path 'work' | Out-Null
$cli = Join-Path $root 'apps/student_app/firebase/functions/node_modules/firebase-tools/lib/bin/firebase.js'
if (!(Test-Path -LiteralPath $cli)) { throw 'Run npm ci in apps/student_app/firebase/functions first.' }
# Use Android Studio's bundled Java 21 only when no JAVA_HOME is set.
$jbr = 'C:\Program Files\Android\Android Studio\jbr'
if (!$env:JAVA_HOME -and (Test-Path -LiteralPath $jbr)) { $env:JAVA_HOME = $jbr }
$env:FUNCTIONS_DISCOVERY_TIMEOUT = '90'
New-Item -ItemType Directory -Force -Path 'work/emulator-temp' | Out-Null
$env:TEMP = (Resolve-Path -LiteralPath 'work/emulator-temp').Path
$env:TMP = $env:TEMP
& npm --prefix firebase/functions run build
if ($LASTEXITCODE -ne 0) { throw 'Teacher backend build failed.' }
if (!(Get-NetTCPConnection -State Listen -LocalPort 9099 -ErrorAction SilentlyContinue)) {
  $emulatorArgs = @($cli,'emulators:start','--project','demo-edulearn','--only','auth,functions,firestore,storage','--non-interactive','--export-on-exit', '.emulator-data')
  if (Test-Path -LiteralPath '.emulator-data/firebase-export-metadata.json') { $emulatorArgs += @('--import','.emulator-data') }
  Start-Process -FilePath (Get-Command node).Source -ArgumentList $emulatorArgs -WorkingDirectory $root -WindowStyle Hidden -RedirectStandardOutput (Join-Path $root 'work/emulators.log') -RedirectStandardError (Join-Path $root 'work/emulators-errors.log')
}
if ($BuildWeb) {
  foreach ($app in @('admin_web','teacher_web')) {
    Push-Location -LiteralPath (Join-Path $root "apps/$app")
    try { & flutter build web --debug --no-wasm-dry-run --dart-define=USE_EMULATORS=true --dart-define=STUDENT_APP_CONNECTED=true; if ($LASTEXITCODE -ne 0) { throw "$app build failed" } }
    finally { Pop-Location }
  }
  Push-Location -LiteralPath (Join-Path $root 'apps/student_app')
  try { & flutter build web --debug --no-wasm-dry-run --dart-define-from-file=firebase/emulator.defines.json --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1; if ($LASTEXITCODE -ne 0) { throw 'Student web build failed' } }
  finally { Pop-Location }
}
foreach ($item in @(@('admin_web',5173),@('teacher_web',5174),@('student_app',5175))) {
  if (!(Get-NetTCPConnection -State Listen -LocalPort $item[1] -ErrorAction SilentlyContinue)) {
    $site = Join-Path $root "apps/$($item[0])/build/web"
    if (Test-Path -LiteralPath (Join-Path $site 'index.html')) {
      Start-Process -FilePath (Get-Command node).Source -ArgumentList @((Join-Path $PSScriptRoot 'serve-local.cjs'),$site,$item[1]) -WindowStyle Hidden -RedirectStandardOutput (Join-Path $root "work/$($item[0])-server.log") -RedirectStandardError (Join-Path $root "work/$($item[0])-server-errors.log")
    }
  }
}
Write-Output 'Admin http://127.0.0.1:5173 · Teacher http://127.0.0.1:5174 · Student http://127.0.0.1:5175 · Firebase http://127.0.0.1:4000'

