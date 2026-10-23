# Deploys to the LIVE Firebase project. Without -Execute it only runs read-only
# preflight checks and prints the plan. See docs/go-live-runbook.md first.
#   ./tools/deploy-live.ps1                      preflight + plan (safe)
#   ./tools/deploy-live.ps1 -Only rules -Execute deploy one part
#   ./tools/deploy-live.ps1 -Execute             deploy everything
param(
  [ValidateSet('all', 'rules', 'storage', 'functions', 'hosting')][string]$Only = 'all',
  [switch]$Execute
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$project = 'edulearn-students-6f82'
$cli = Join-Path $root 'apps/student_app/firebase/functions/node_modules/firebase-tools/lib/bin/firebase.js'
$parts = if ($Only -eq 'all') { 'rules', 'storage', 'functions', 'hosting' } else { @($Only) }
Set-Location -LiteralPath $root

$problems = @()
function Check([string]$what, [bool]$ok, [string]$fix) {
  Write-Host ("[{0}] {1}" -f ($(if ($ok) { ' ok ' } else { 'FAIL' })), $what)
  if (-not $ok) { $script:problems += "$what -> $fix" }
}

Write-Host "Preflight for $project ($($parts -join ', '))" -ForegroundColor Cyan
Check 'firebase-tools installed' (Test-Path -LiteralPath $cli) 'run 1-setup'
Check 'working tree committed' ([string]::IsNullOrWhiteSpace((git status --porcelain))) 'commit or stash first, so the deploy matches a commit'
$verify = Join-Path $root 'work/verify.json'
$passed = (Test-Path $verify) -and @((Get-Content $verify -Raw | ConvertFrom-Json) | Where-Object { -not $_.ok }).Count -eq 0
Check 'last tools/verify.ps1 run passed' $passed 'run ./tools/verify.ps1 -Integration'
if ($parts -contains 'rules') {
  python tools/merge-rules.py --check | Out-Null
  Check 'firestore.rules generated from current sources' ($LASTEXITCODE -eq 0) 'python tools/merge-rules.py'
}
if ($parts -contains 'hosting') {
  foreach ($app in 'teacher_web', 'admin_web') {
    $options = Get-Content -Raw "apps/$app/lib/firebase_options.dart"
    Check "$app uses the live project" ($options -match [regex]::Escape("projectId: '$project'")) "cd apps/$app; flutterfire configure --project $project"
  }
  Check 'FIREBASE_RECAPTCHA_SITE_KEY set (App Check for web)' (-not [string]::IsNullOrWhiteSpace($env:FIREBASE_RECAPTCHA_SITE_KEY)) '$env:FIREBASE_RECAPTCHA_SITE_KEY = "<site key from App Check>"'
  $rc = Get-Content -Raw .firebaserc | ConvertFrom-Json
  $targets = $rc.targets.$project.hosting
  Check 'hosting targets teacher and admin linked' ($null -ne $targets -and $targets.teacher -and $targets.admin) "firebase target:apply hosting teacher $project; firebase hosting:sites:create <admin-site>; firebase target:apply hosting admin <admin-site>"
}

$plan = @()
if ($parts -contains 'rules') { $plan += , @('Firestore rules + indexes', @('deploy', '--only', 'firestore:rules,firestore:indexes')) }
if ($parts -contains 'storage') { $plan += , @('Storage rules (needs the default bucket)', @('deploy', '--only', 'storage')) }
if ($parts -contains 'functions') { $plan += , @('Cloud Functions (teacher-portal + edulearn; needs Blaze)', @('deploy', '--only', 'functions')) }
if ($parts -contains 'hosting') { $plan += , @('Teacher + admin websites (release builds)', @('deploy', '--only', 'hosting')) }
Write-Host "`nPlan (project $project):" -ForegroundColor Cyan
$plan | ForEach-Object { Write-Host "  - $($_[0])" }

if ($problems.Count -gt 0) {
  Write-Host "`nFix before deploying:" -ForegroundColor Yellow
  $problems | ForEach-Object { Write-Host "  - $_" }
  exit 1
}
if (-not $Execute) { Write-Host "`nDry run only. Re-run with -Execute to deploy." -ForegroundColor Yellow; exit 0 }

if ($parts -contains 'hosting') {
  $ErrorActionPreference = 'Continue'
  foreach ($app in 'teacher_web', 'admin_web') {
    Push-Location -LiteralPath "apps/$app"
    try {
      & flutter build web --release --dart-define=FIREBASE_RECAPTCHA_SITE_KEY=$env:FIREBASE_RECAPTCHA_SITE_KEY
      if ($LASTEXITCODE -ne 0) { throw "$app release build failed" }
    } finally { Pop-Location }
  }
}
# Firebase and Flutter print progress on stderr; Windows PowerShell 5.1 would treat
# that as an error under 'Stop'. Judge each command by its exit code instead.
$ErrorActionPreference = 'Continue'
foreach ($step in $plan) {
  Write-Host "`n== $($step[0])" -ForegroundColor Cyan
  # --non-interactive: never stall on a prompt; Firebase then keeps (does not delete) resources missing from the repo.
  & node $cli @($step[1]) --project $project --non-interactive
  if ($LASTEXITCODE -ne 0) { throw "Deploy failed at: $($step[0])" }
}
Write-Host "`nDeployed: $($parts -join ', ')." -ForegroundColor Green
