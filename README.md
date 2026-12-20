# Bank Sampah Digital

Proyek basis data untuk pengelolaan bank sampah: nasabah, tabungan, setoran, harga, stok, dan penjualan ke pengepul. DBMS utama PostgreSQL 18, dengan MongoDB untuk log timbangan dan kegiatan edukasi. Seluruh data bersifat fiktif.

![ERD](erd/ERD_BankSampah.png)

## Menjalankan di PostgreSQL (Windows)

```powershell
cd proyek
.\jalankan_semua.ps1 -User postgres
```

Skrip membuat basis data `bank_sampah`, lalu menjalankan file berikut secara berurutan: `schema.sql`, `data.sql`, `queries.sql`, `optimasi.sql`, `programmability.sql`, `security.sql`. Skrip berhenti bila basis data sudah ada.

## Isi

| Lokasi | Isi |
|---|---|
| `erd/` | ERD (PNG dan sumber draw.io) |
| `proyek/sql/` | Skema, data, 12 query, view, indeks, trigger, procedure, dan hak akses |
| `proyek/sql/transaksi.sql` | Skenario transaksi dan konkurensi; jalankan pada salinan basis data |
| `proyek/sql/uji_kinerja.sql` | Perbandingan EXPLAIN; jalankan pada basis data terpisah |
| `proyek/mongodb/` | Skrip CRUD dan aggregation beserta hasilnya |
| `proyek/backup/` | Dump, skrip backup, dan uji restore |
| `proyek/alat/` | Pembuat data uji, pengujian otomatis (Python, psycopg), dan `uji_lampiran.ps1` untuk mengulang pengujian Lampiran B.4 sampai B.7 |

## MongoDB

```powershell
mongosh "mongodb://localhost:27017/bank_sampah_uji" proyek/mongodb/bank_sampah.mongodb.js
```

Skrip ini menghapus lalu membuat ulang koleksi `log_timbangan` dan `kegiatan_edukasi`, jadi gunakan basis data khusus uji.
