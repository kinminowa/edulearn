$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force -Path (Join-Path $root 'work') | Out-Null
$results = @()
foreach ($package in @('packages/edulearn_core','apps/admin_web','apps/teacher_web','apps/student_app')) {
  Push-Location -LiteralPath (Join-Path $root $package)
  try {
    $log = Join-Path $root ('work/test-' + ($package.Replace('/','-')) + '.log')
    & flutter test --no-pub --reporter expanded *> $log
    $results += [pscustomobject]@{package=$package;exitCode=$LASTEXITCODE;log=$log}
  } finally { Pop-Location }
}
$results | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $root 'work/flutter-tests.json') -Encoding utf8
$results | Format-Table
if ($results.Where({$_.exitCode -ne 0}).Count -gt 0) { exit 1 }
