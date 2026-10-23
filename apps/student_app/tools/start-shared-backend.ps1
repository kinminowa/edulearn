param([string]$TeacherRepo = '')
$ErrorActionPreference = 'Stop'
$studentRoot = Split-Path -Parent $PSScriptRoot
if (!$TeacherRepo) { $TeacherRepo = Join-Path $studentRoot '..\..\work\teacher-integration-review' }
$teacherRoot = (Resolve-Path -LiteralPath $TeacherRepo).Path
$teacherFunctions = Join-Path $teacherRoot 'firebase\functions'
if (!(Test-Path -LiteralPath (Join-Path $teacherFunctions 'lib\index.js'))) {
  throw 'Build the teacher functions first: npm ci --prefix firebase/functions; npm run build --prefix firebase/functions'
}
$config = Get-Content -LiteralPath (Join-Path $studentRoot 'firebase.json') -Raw | ConvertFrom-Json
$relativeTeacherFunctions = [System.IO.Path]::GetRelativePath($studentRoot, $teacherFunctions).Replace('\','/')
$config.functions = @($config.functions) + @(@{source=$relativeTeacherFunctions;codebase='teacher-portal'})
$generated = Join-Path $studentRoot 'firebase.integration.local.json'
$config | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $generated -Encoding utf8
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$env:FUNCTIONS_DISCOVERY_TIMEOUT = '60'
Push-Location -LiteralPath $studentRoot
try {
  & node firebase/functions/node_modules/firebase-tools/lib/bin/firebase.js emulators:start --config $generated --project demo-edulearn --only auth,functions,firestore,storage --non-interactive
} finally { Pop-Location }
