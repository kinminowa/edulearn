# Exports every page of every diagram to PNG (and optionally SVG) with draw.io Desktop.
param([string]$Formats = 'png', [double]$Scale = 2, [string]$Only = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$exe = "$env:ProgramFiles\draw.io\draw.io.exe"
$manifest = Get-Content (Join-Path $PSScriptRoot 'manifest.json') -Raw | ConvertFrom-Json
foreach ($file in $manifest.PSObject.Properties) {
  if ($Only -and $file.Name -notlike "*$Only*") { continue }
  $src = Join-Path $root "$($file.Name).drawio"
  $i = 1
  foreach ($page in $file.Value) {
    foreach ($fmt in $Formats.Split(',')) {
      $dir = Join-Path $root $fmt; New-Item -ItemType Directory -Force $dir | Out-Null
      $out = Join-Path $dir "$($file.Name)--$page.$fmt"
      $args = @('-x', '-f', $fmt, '-p', "$i", '-o', $out)
      if ($fmt -eq 'png') { $args += @('-s', "$Scale", '-b', '20') }
      if ($fmt -eq 'svg') { $args += @('-b', '20') }
      $ErrorActionPreference='Continue'; & $exe @args $src 2>&1 | Out-Null; $ErrorActionPreference='Stop'
      if (-not (Test-Path $out)) { throw "export failed: $out" }
    }
    $i++
  }
}
if ($Formats -like '*svg*') { & python (Join-Path $PSScriptRoot 'fix_svg.py') $root }
"exported"

