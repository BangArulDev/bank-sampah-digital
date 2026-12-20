# Menjalankan pengujian Lampiran B.4 sampai B.7 satu per satu, dengan jeda untuk tangkapan layar.
# Contoh: .\uji_lampiran.ps1 -Port 5433
# Hanya membuat ulang basis data uji: bank_sampah_kinerja, bank_sampah_uji, bank_sampah_restore.
param([string]$User = 'postgres', [int]$Port = 5433, [int[]]$Bagian = @(4, 5, 6, 7), [switch]$TanpaJeda,
      [string]$Bin = 'C:\Program Files\PostgreSQL\18\bin', [string]$Mongo = "$HOME\mongodb-banksampah", [int]$PortMongo = 27018)
$proyek = Split-Path $PSScriptRoot
$env:PGUSER = $User; $env:PGHOST = 'localhost'; $env:PGPORT = $Port; $env:PGCLIENTENCODING = 'UTF8'
$sandiDiisi = $false
$kerja = Join-Path ([IO.Path]::GetTempPath()) "lampiran_b_$PID"
New-Item -ItemType Directory -Force "$kerja\proyek\alat" | Out-Null
function Cek([string]$Apa) { if ($LASTEXITCODE -ne 0) { throw "$Apa gagal (kode $LASTEXITCODE)" } }
function Mulai([string]$Judul) { if (-not $TanpaJeda) { Clear-Host }; Write-Host "=== $Judul ===  $(Get-Date -Format 'yyyy-MM-dd HH:mm')" }
function Jeda { if (-not $TanpaJeda) { Write-Host ''; Read-Host 'Ambil tangkapan layar (Win+Shift+S), lalu tekan Enter di sini' | Out-Null } }
try {
  if (($Bagian | Where-Object { $_ -le 6 }) -and -not $env:PGPASSWORD) {
    $s = Read-Host "Kata sandi PostgreSQL untuk $User (port $Port)" -AsSecureString
    $env:PGPASSWORD = (New-Object Management.Automation.PSCredential('x', $s)).GetNetworkCredential().Password
    $sandiDiisi = $true
    & "$Bin\psql.exe" -X -q -w -d bank_sampah -c 'SELECT 1' | Out-Null; Cek 'Masuk ke PostgreSQL'
  }

  if ($Bagian -contains 4) {
    Write-Host 'Menyiapkan 200.000 setoran uji, tunggu sebentar...'
    & "$Bin\dropdb.exe" --if-exists bank_sampah_kinerja 2>$null; Cek 'dropdb'
    & "$Bin\createdb.exe" bank_sampah_kinerja; Cek 'createdb'
    & "$Bin\psql.exe" -X -q -v ON_ERROR_STOP=1 -d bank_sampah_kinerja -f "$proyek\sql\schema.sql" -f "$proyek\sql\uji_kinerja.sql" | Out-Null; Cek 'uji_kinerja.sql'
    $q = "EXPLAIN (ANALYZE, BUFFERS OFF)`nSELECT id_setoran, tgl_setoran FROM setoran WHERE id_nasabah = 1234 ORDER BY tgl_setoran DESC;"
    @('BEGIN;', 'DROP INDEX idx_setoran_nasabah_tgl, idx_setoran_tgl;', '\echo', '\echo --- P1 sebelum indeks', $q, 'ROLLBACK;', '\echo', '\echo --- P1 sesudah indeks', $q) |
      Set-Content -Encoding ascii "$kerja\p1.sql"
    Mulai 'B.4 EXPLAIN query P1'
    & "$Bin\psql.exe" -X -q -A -t -v ON_ERROR_STOP=1 -d bank_sampah_kinerja -f "$kerja\p1.sql"; Cek 'EXPLAIN'
    Jeda
  }

  if ($Bagian -contains 5) {
    & python -c 'import psycopg' 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'Paket psycopg belum ada. Jalankan: python -m pip install --user "psycopg[binary]"' }
    & "$Bin\dropdb.exe" --if-exists bank_sampah_uji 2>$null; Cek 'dropdb'
    & "$Bin\createdb.exe" -T bank_sampah bank_sampah_uji; Cek 'createdb'
    # Pengguna uji tidak punya kata sandi, jadi sesinya dibuka oleh admin lalu dialihkan ke pengguna itu.
    @'
import os, runpy, sys, psycopg
from psycopg import sql
asli = psycopg.connect
def connect(*a, user=None, **k):
    c = asli(*a, user=os.environ['PGUSER'], **k)
    if user not in (None, 'postgres'):
        c.execute(sql.SQL('SET SESSION AUTHORIZATION {}').format(sql.Identifier(user)))
    return c
psycopg.connect = connect
runpy.run_path(sys.argv[1], run_name='__main__')
'@ | Set-Content -Encoding ascii "$kerja\jalan.py"
    Mulai 'B.5 Pengujian otomatis (uji.py)'
    Push-Location $kerja
    try { & python "$kerja\jalan.py" "$proyek\alat\uji.py"; Cek 'uji.py' } finally { Pop-Location }
    Jeda
  }

  if ($Bagian -contains 6) {
    Copy-Item "$proyek\backup\backup_restore.ps1", "$proyek\backup\verifikasi.sql" $kerja
    Mulai 'B.6 Backup dan verifikasi restore'
    & "$kerja\backup_restore.ps1" -User $User -Port $Port -Bin $Bin
    Jeda
  }

  if ($Bagian -contains 7) {
    foreach ($f in 'mongod.exe', 'mongosh.exe') { if (-not (Test-Path "$Mongo\$f")) { throw "$f tidak ada di $Mongo" } }
    New-Item -ItemType Directory -Force "$Mongo\data" | Out-Null
    $m = Start-Process "$Mongo\mongod.exe" -PassThru -WindowStyle Hidden -ArgumentList "--dbpath `"$Mongo\data`" --port $PortMongo --bind_ip 127.0.0.1 --logpath `"$Mongo\mongod.log`""
    try {
      $siap = $false
      foreach ($i in 1..40) {
        if ($m.HasExited) { throw "mongod berhenti, lihat $Mongo\mongod.log" }
        & "$Mongo\mongosh.exe" --quiet "mongodb://127.0.0.1:$PortMongo/admin" --eval 1 *> $null
        if ($LASTEXITCODE -eq 0) { $siap = $true; break }
        Start-Sleep -Milliseconds 500
      }
      if (-not $siap) { throw 'mongod tidak siap' }
      Mulai 'B.7 MongoDB'
      & "$Mongo\mongosh.exe" --quiet "mongodb://127.0.0.1:$PortMongo/bank_sampah_uji" "$proyek\mongodb\bank_sampah.mongodb.js"; Cek 'mongosh'
      Jeda
    } finally {
      & "$Mongo\mongosh.exe" --quiet "mongodb://127.0.0.1:$PortMongo/admin" --eval 'db.shutdownServer()' *> $null
      if (-not $m.WaitForExit(15000)) { Stop-Process -Id $m.Id }
    }
  }
  Write-Host 'Selesai: semua bagian sudah dijalankan'
} finally {
  if ($sandiDiisi) { Remove-Item Env:PGPASSWORD }
  Remove-Item -Recurse -Force $kerja -ErrorAction SilentlyContinue
}
