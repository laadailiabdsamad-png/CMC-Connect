# Démarre l'API de CMC Connect avec le serveur intégré de PHP.
#
#   powershell -ExecutionPolicy Bypass -File backend\windows\demarrer-api.ps1
#
# Par défaut, l'API écoute sur toutes les interfaces (0.0.0.0) au port 8000,
# pour qu'un téléphone sur le même Wi-Fi la joigne. -Base cmc_connect_test
# sert aux tests automatiques.

param(
  [string]$Php = "$env:USERPROFILE\dev\php\php.exe",
  [int]$Port = 8000,
  [string]$Hote = '0.0.0.0',
  [string]$Base = 'cmc_connect_demo'
)

$ErrorActionPreference = 'Stop'
$backend = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path $Php)) { throw "PHP introuvable : $Php. Passez -Php <chemin de php.exe>." }
if (-not (Test-Path (Join-Path $backend 'config.local.php'))) {
  throw 'backend\config.local.php manquant : lancez d''abord backend\windows\preparer-mysql.ps1.'
}
$ext = Join-Path (Split-Path -Parent $Php) 'ext'
$env:CMC_BDD = $Base

# Adresses à donner à l'application.
$ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
  Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' -and $_.PrefixOrigin -ne 'WellKnown' } |
  Select-Object -ExpandProperty IPAddress
Write-Host "API CMC Connect, base $Base, port $Port"
Write-Host "  Emulateur Android : --dart-define=CMC_API_URL=http://10.0.2.2:$Port"
foreach ($ip in $ips) { Write-Host "  Telephone (meme Wi-Fi) : --dart-define=CMC_API_URL=http://${ip}:$Port" }
Write-Host "  Telephone en USB (adb reverse tcp:$Port tcp:$Port) : --dart-define=CMC_API_URL=http://127.0.0.1:$Port"
Write-Host 'Ctrl+C pour arreter.'

& $Php -n `
  -d "extension_dir=$ext" -d extension=pdo_mysql -d extension=mbstring -d extension=fileinfo `
  -d upload_max_filesize=21M -d post_max_size=25M -d memory_limit=128M `
  -d display_errors=0 -d log_errors=1 -d variables_order=EGPCS `
  -S "${Hote}:$Port" (Join-Path $backend 'public\index.php')
