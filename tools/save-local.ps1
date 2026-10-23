$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $root
try {
  New-Item -ItemType Directory -Force -Path 'work/emulator-temp' | Out-Null
  $env:TEMP=(Resolve-Path -LiteralPath 'work/emulator-temp').Path
  $env:TMP=$env:TEMP
  & node apps/student_app/firebase/functions/node_modules/firebase-tools/lib/bin/firebase.js emulators:export .emulator-data --project demo-edulearn --force
  if($LASTEXITCODE -ne 0){throw 'Local emulator export failed.'}
} finally {Pop-Location}
