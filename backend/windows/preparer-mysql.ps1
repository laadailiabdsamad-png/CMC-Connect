# Prépare MySQL pour CMC Connect, sans installateur ni droits administrateur.
#
#   powershell -ExecutionPolicy Bypass -File backend\windows\preparer-mysql.ps1
#
# - crée le dossier de données (première fois seulement) ;
# - démarre MySQL sur 127.0.0.1 (jamais exposé au réseau) ;
# - crée les bases cmc_connect_demo et cmc_connect_test et le compte cmc_api ;
# - écrit backend\config.local.php (ignoré par Git) avec ce mot de passe.
#
# Relancer le script ne supprime rien : il redémarre MySQL au besoin et garde
# le mot de passe déjà enregistré.

param(
  [string]$MysqlDir = "$env:USERPROFILE\dev\mysql",
  [string]$DataDir = "$env:USERPROFILE\dev\mysql-data",
  [int]$Port = 3306
)

$ErrorActionPreference = 'Stop'
$backend = Split-Path -Parent $PSScriptRoot
$configLocale = Join-Path $backend 'config.local.php'
$secretRoot = Join-Path (Split-Path -Parent $DataDir) 'mysql-root.txt'
$mysqld = Join-Path $MysqlDir 'bin\mysqld.exe'
$mysql = Join-Path $MysqlDir 'bin\mysql.exe'
$monIni = Join-Path (Split-Path -Parent $DataDir) 'mysql-cmc.ini'

if (-not (Test-Path $mysqld)) {
  throw "MySQL introuvable dans $MysqlDir. Passez -MysqlDir <dossier de MySQL>."
}

function Nouveau-MotDePasse {
  $octets = New-Object byte[] 18
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($octets)
  return ([Convert]::ToBase64String($octets) -replace '[+/=]', 'x')
}

# 1. Fichier de configuration de MySQL, hors du dépôt.
$ini = @"
[mysqld]
basedir=$($MysqlDir -replace '\\', '/')
datadir=$($DataDir -replace '\\', '/')
port=$Port
bind-address=127.0.0.1
character-set-server=utf8mb4
collation-server=utf8mb4_unicode_ci
max_allowed_packet=64M
"@
Set-Content -Path $monIni -Value $ini -Encoding ascii

# 2. Dossier de données, créé une seule fois.
$premiereFois = -not (Test-Path (Join-Path $DataDir 'mysql'))
if ($premiereFois) {
  Write-Host "Initialisation de MySQL dans $DataDir..."
  & $mysqld "--defaults-file=$monIni" --initialize-insecure --console
  if ($LASTEXITCODE -ne 0) { throw 'Initialisation de MySQL impossible.' }
}

# 3. Démarrage, si MySQL ne répond pas déjà.
function MySql-Repond {
  $client = New-Object Net.Sockets.TcpClient
  try { $client.Connect('127.0.0.1', $Port); return $true } catch { return $false } finally { $client.Dispose() }
}
if (-not (MySql-Repond)) {
  Write-Host "Démarrage de MySQL sur 127.0.0.1:$Port..."
  Start-Process -FilePath $mysqld -ArgumentList "--defaults-file=`"$monIni`"" -WindowStyle Hidden
  $limite = (Get-Date).AddSeconds(60)
  while (-not (MySql-Repond)) {
    if ((Get-Date) -gt $limite) { throw 'MySQL ne répond pas après 60 secondes.' }
    Start-Sleep -Milliseconds 500
  }
}

# 4. Mot de passe root : généré la première fois, conservé hors du dépôt.
if ($premiereFois) {
  $root = Nouveau-MotDePasse
  & $mysql -h 127.0.0.1 -P $Port -u root --skip-password -e "ALTER USER 'root'@'localhost' IDENTIFIED BY '$root';"
  if ($LASTEXITCODE -ne 0) { throw 'Mot de passe root non défini.' }
  Set-Content -Path $secretRoot -Value $root -Encoding ascii
  Write-Host "Mot de passe root enregistré dans $secretRoot"
}
if (-not (Test-Path $secretRoot)) { throw "Mot de passe root introuvable : $secretRoot" }
$root = (Get-Content $secretRoot -Raw).Trim()

# 5. Compte de l'API : mot de passe repris de config.local.php s'il existe.
$motDePasse = $null
if (Test-Path $configLocale) {
  $m = Select-String -Path $configLocale -Pattern "'mot_de_passe'\s*=>\s*'([^']+)'" | Select-Object -First 1
  if ($m) { $motDePasse = $m.Matches[0].Groups[1].Value }
}
if (-not $motDePasse) { $motDePasse = Nouveau-MotDePasse }

$sql = @"
CREATE DATABASE IF NOT EXISTS cmc_connect_demo CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE DATABASE IF NOT EXISTS cmc_connect_test CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'cmc_api'@'localhost' IDENTIFIED BY '$motDePasse';
CREATE USER IF NOT EXISTS 'cmc_api'@'127.0.0.1' IDENTIFIED BY '$motDePasse';
ALTER USER 'cmc_api'@'localhost' IDENTIFIED BY '$motDePasse';
ALTER USER 'cmc_api'@'127.0.0.1' IDENTIFIED BY '$motDePasse';
GRANT ALL PRIVILEGES ON cmc_connect_demo.* TO 'cmc_api'@'localhost', 'cmc_api'@'127.0.0.1';
GRANT ALL PRIVILEGES ON cmc_connect_test.* TO 'cmc_api'@'localhost', 'cmc_api'@'127.0.0.1';
FLUSH PRIVILEGES;
"@
$env:MYSQL_PWD = $root
try {
  & $mysql -h 127.0.0.1 -P $Port -u root -e $sql
  if ($LASTEXITCODE -ne 0) { throw 'Création des bases ou du compte cmc_api impossible.' }
} finally {
  Remove-Item Env:MYSQL_PWD
}

# 6. Configuration de l'API, à partir de l'exemple.
if (-not (Test-Path $configLocale)) {
  $utf8 = New-Object Text.UTF8Encoding $false
  $exemple = [IO.File]::ReadAllText((Join-Path $backend 'config.exemple.php'), $utf8)
  $exemple = $exemple -replace "'mot_de_passe' => '[^']*'", "'mot_de_passe' => '$motDePasse'"
  $exemple = $exemple -replace "'port' => 3306", "'port' => $Port"
  # Sans BOM : PHP l'enverrait avant les en-têtes HTTP.
  [IO.File]::WriteAllText($configLocale, $exemple, $utf8)
  Write-Host "Configuration écrite : $configLocale (hors Git)"
}

Write-Host "MySQL prêt sur 127.0.0.1:$Port, bases cmc_connect_demo et cmc_connect_test."
