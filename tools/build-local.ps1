$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force -Path (Join-Path $root 'work') | Out-Null
$results=@()
foreach($app in @('admin_web','teacher_web','student_app')) {
  Push-Location -LiteralPath (Join-Path $root "apps/$app")
  try {
    $log=Join-Path $root "work/build-$app.log"
    if($app -eq 'student_app') {
      & flutter build web --debug --no-wasm-dry-run --no-pub --dart-define-from-file=firebase/emulator.defines.json --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 *> $log
    } else {
      & flutter build web --debug --no-wasm-dry-run --no-pub --dart-define=USE_EMULATORS=true --dart-define=STUDENT_APP_CONNECTED=true *> $log
    }
    $results += [pscustomobject]@{app=$app;exitCode=$LASTEXITCODE;log=$log}
    if($LASTEXITCODE -ne 0) { Get-Content -LiteralPath $log -Tail 25; break }
  } finally {Pop-Location}
}
$results|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $root 'work/web-builds.json') -Encoding utf8
$results|Format-Table

