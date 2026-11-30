# Lance les tests de l'API sur la base cmc_connect_test.
# L'API de test doit tourner à côté :
#   powershell -ExecutionPolicy Bypass -File backend\windows\demarrer-api.ps1 -Port 8001 -Hote 127.0.0.1 -Base cmc_connect_test
#   powershell -ExecutionPolicy Bypass -File backend\windows\tester-api.ps1

param(
  [string]$Php = "$env:USERPROFILE\dev\php\php.exe",
  [string]$Url = 'http://127.0.0.1:8001'
)

$backend = Split-Path -Parent $PSScriptRoot
$ext = Join-Path (Split-Path -Parent $Php) 'ext'
$env:CMC_BDD = 'cmc_connect_test'
& $Php -n -d "extension_dir=$ext" -d extension=pdo_mysql -d extension=mbstring `
  (Join-Path $backend 'tests\tests_api.php') $Url
exit $LASTEXITCODE
