$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
if (-not $env:ANDROID_HOME) {
  $env:ANDROID_HOME = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Android\Sdk'
}
if (-not $env:JAVA_HOME -and (Test-Path 'C:\Program Files\Android\Android Studio\jbr')) {
  $env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
}
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'Flutter dependency download failed.' }
flutter build apk --debug
if ($LASTEXITCODE -ne 0) { throw 'Android build failed. See the compiler output above.' }
Write-Host 'Installable test APK: build\app\outputs\flutter-apk\app-debug.apk'
