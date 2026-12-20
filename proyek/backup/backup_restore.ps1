# Backup penuh dan uji restore. Contoh: .\backup_restore.ps1 -User postgres
param([string]$Db = 'bank_sampah', [string]$User = 'postgres', [string]$Server = 'localhost', [int]$Port = 5432,
      [string]$Bin = 'C:\Program Files\PostgreSQL\18\bin')
$ErrorActionPreference = 'Stop'
$env:PGUSER = $User; $env:PGHOST = $Server; $env:PGPORT = $Port; $env:PGCLIENTENCODING = 'UTF8'
$uji = "${Db}_restore"
function Invoke-Pg([string]$Exe, [string[]]$Argumen) {
  & "$Bin\$Exe.exe" @Argumen
  if ($LASTEXITCODE -ne 0) { throw "$Exe gagal (kode $LASTEXITCODE)" }
}
Push-Location $PSScriptRoot
try {
  Invoke-Pg pg_dump    @('-Fc', '-d', $Db, '-f', "$Db.dump")            # format custom untuk pg_restore
  Invoke-Pg pg_dump    @('-Fp', '-d', $Db, '-f', "$Db.sql")             # format teks agar mudah dibaca
  Invoke-Pg dropdb     @('--if-exists', $uji)                           # hanya basis data uji restore
  Invoke-Pg createdb   @($uji)
  Invoke-Pg pg_restore @('--exit-on-error', '-d', $uji, "$Db.dump")
  $asal  = Invoke-Pg psql @('-X', '-A', '-t', '-d', $Db,  '-f', 'verifikasi.sql')
  $hasil = Invoke-Pg psql @('-X', '-A', '-t', '-d', $uji, '-f', 'verifikasi.sql')
  $hasil
  if (Compare-Object $asal $hasil) { throw 'Data hasil restore BERBEDA dari asal' }
  "IDENTIK: $(@($asal).Count) tabel cocok"
} finally { Pop-Location }
