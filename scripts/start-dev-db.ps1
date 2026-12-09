# Starts the project's private development MySQL instance (port 3307, data in .mysql-dev/).
# It is independent of the system MySQL80 service. First run initialises it with an empty root password
# and creates the foundermatch/foundermatch_dev user used by backend/.env.
$bin = 'C:\Program Files\MySQL\MySQL Server 8.0\bin'
$root = Split-Path -Parent $PSScriptRoot
$data = Join-Path $root '.mysql-dev\data'
$conn = @('--host=127.0.0.1', '--port=3307', '--user=root')

function Test-DevDb { & "$bin\mysql.exe" @conn -e 'select 1' 2>$null | Out-Null; return $LASTEXITCODE -eq 0 }

if (Test-DevDb) { Write-Host 'Dev MySQL already running on 127.0.0.1:3307'; exit 0 }

$init = $false
if (-not (Test-Path $data)) {
  & "$bin\mysqld.exe" --no-defaults --initialize-insecure "--datadir=$data"
  $init = $true
}
Start-Process -FilePath "$bin\mysqld.exe" -ArgumentList '--no-defaults', "--datadir=`"$data`"", '--port=3307', '--bind-address=127.0.0.1', '--mysqlx=OFF' -WindowStyle Hidden
for ($i = 0; $i -lt 60; $i++) { if (Test-DevDb) { break }; Start-Sleep 1 }
if (-not (Test-DevDb)) { Write-Error 'Dev MySQL did not start (check .mysql-dev\data\*.err)'; exit 1 }
if ($init) {
  & "$bin\mysql.exe" @conn -e "CREATE USER 'foundermatch'@'127.0.0.1' IDENTIFIED BY 'foundermatch_dev'; GRANT ALL PRIVILEGES ON *.* TO 'foundermatch'@'127.0.0.1'; FLUSH PRIVILEGES;"
}
Write-Host 'Dev MySQL running on 127.0.0.1:3307'
