param([string]$Flutter = 'C:\flutter\bin\flutter.bat')

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$qaConfig = Join-Path $repo 'supabase\client.qa.local.json'
if (-not (Test-Path -LiteralPath $qaConfig)) {
    throw 'The ignored supabase/client.qa.local.json file is required for a Phase build.'
}
$config = Get-Content -LiteralPath $qaConfig -Raw | ConvertFrom-Json
if (([uri]$config.SUPABASE_URL).Host -ne 'iylqcdwiodeaamiruhtc.supabase.co') {
    throw 'The Phase build must target the disposable EduLearn QA project.'
}

Push-Location $repo
try {
    & $Flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'Flutter package and plugin generation failed.' }
    $registrant = Join-Path $repo 'apps\student_app\android\app\src\main\java\io\flutter\plugins\GeneratedPluginRegistrant.java'
    if (-not (Test-Path -LiteralPath $registrant) -or
        -not (Select-String -LiteralPath $registrant -Pattern 'WebViewFlutterPlugin' -Quiet)) {
        throw 'Android WebView registration is missing; refusing to build a broken character viewer.'
    }
    Push-Location (Join-Path $repo 'apps\student_app')
    try {
        & $Flutter build apk --debug --no-pub `
            --dart-define-from-file=../../supabase/client.qa.local.json `
            --dart-define=EDULEARN_PHASE=true
        if ($LASTEXITCODE -ne 0) { throw 'Phase APK build failed.' }
    } finally {
        Pop-Location
    }
} finally {
    Pop-Location
}
