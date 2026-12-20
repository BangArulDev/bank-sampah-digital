# Membuat basis data dari awal. Contoh: .\jalankan_semua.ps1 -User postgres
# Berhenti dengan galat bila basis data sudah ada, sehingga data lama tidak tertimpa.
param([string]$Db = 'bank_sampah', [string]$User = 'postgres', [string]$Server = 'localhost', [int]$Port = 5432,
      [string]$Bin = 'C:\Program Files\PostgreSQL\18\bin')
$env:PGUSER = $User; $env:PGHOST = $Server; $env:PGPORT = $Port; $env:PGCLIENTENCODING = 'UTF8'
& "$Bin\createdb.exe" $Db
if ($LASTEXITCODE -ne 0) { throw "Gagal membuat basis data $Db" }
foreach ($f in 'schema', 'data', 'queries', 'optimasi', 'programmability', 'security') {
  "--- $f.sql"
  & "$Bin\psql.exe" -q -X -v ON_ERROR_STOP=1 -P pager=off -d $Db -f "$PSScriptRoot\sql\$f.sql"
  if ($LASTEXITCODE -ne 0) { throw "$f.sql gagal" }
}
"Selesai: basis data $Db siap dipakai"
