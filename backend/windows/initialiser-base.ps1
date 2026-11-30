# Applique les migrations et crée les comptes et le planning de démonstration.
# Relançable : ne duplique pas les comptes et n'efface ni TP, ni rendus, ni
# demandes.
#
#   powershell -ExecutionPolicy Bypass -File backend\windows\initialiser-base.ps1
#   powershell -ExecutionPolicy Bypass -File backend\windows\initialiser-base.ps1 -Replanifier
#
# -Replanifier remet les séances de démonstration à leur état de départ
# (Inès en B12 à 10 h), à partir d'aujourd'hui.

param(
  [string]$Php = "$env:USERPROFILE\dev\php\php.exe",
  [string]$Base = 'cmc_connect_demo',
  [switch]$Replanifier
)

$ErrorActionPreference = 'Stop'
$backend = Split-Path -Parent $PSScriptRoot
$ext = Join-Path (Split-Path -Parent $Php) 'ext'
$env:CMC_BDD = $Base
$options = @()
if ($Replanifier) { $options += '--replanifier' }
& $Php -n -d "extension_dir=$ext" -d extension=pdo_mysql -d extension=mbstring `
  (Join-Path $backend 'scripts\initialiser.php') @options
exit $LASTEXITCODE
