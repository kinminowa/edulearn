param([string]$DeviceId)
$ErrorActionPreference = 'Stop'
$adb = Join-Path $env:LOCALAPPDATA 'Android/sdk/platform-tools/adb.exe'
if (!(Test-Path -LiteralPath $adb)) { throw 'Android SDK adb was not found.' }
$devices = @(& $adb devices | Select-String '^\S+\s+device$' | ForEach-Object { ($_.Line -split '\s+')[0] })
if (!$DeviceId) {
  if ($devices.Count -ne 1) { throw 'Connect one authorized Android phone, or supply -DeviceId.' }
  $DeviceId = $devices[0]
}
foreach ($port in @(9099,8080,5001,9199)) {
  & $adb -s $DeviceId reverse "tcp:$port" "tcp:$port"
  if ($LASTEXITCODE -ne 0) { throw "Could not forward port $port." }
}
& $adb -s $DeviceId shell am force-stop ph.edulearn.edulearn
& $adb -s $DeviceId shell am start -W -n ph.edulearn.edulearn/.MainActivity
Write-Output 'USB backend connection restored. Run this again after reconnecting the cable or restarting the phone.'
