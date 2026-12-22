# Bank Sampah Digital

Perancangan dan implementasi basis data untuk bank sampah: nasabah menyetor sampah, sampah ditimbang dan dihargai sesuai harga yang berlaku, nilainya masuk ke tabungan nasabah, lalu sampah yang terkumpul dijual ke pengepul.

Proyek ini dibuat untuk Ujian Akhir Semester mata kuliah Sistem Basis Data (GA07303), Program Studi S1 Ilmu Komputer, Universitas An Nuur.

- **Penulis:** Amrully Arun Hadi
- **DBMS utama:** PostgreSQL 18
- **NoSQL:** MongoDB 8.0 untuk log timbangan dan kegiatan edukasi
- **Data:** seluruhnya fiktif dan dibuat dengan skrip ber-*seed* tetap, sehingga hasilnya selalu sama

## Daftar isi

1. [Masalah yang diselesaikan](#masalah-yang-diselesaikan)
2. [Rancangan basis data](#rancangan-basis-data)
3. [Struktur repositori](#struktur-repositori)
4. [Menjalankan proyek](#menjalankan-proyek)
5. [Query, view, dan indeks](#query-view-dan-indeks)
6. [Trigger, function, dan stored procedure](#trigger-function-dan-stored-procedure)
7. [Transaksi dan konkurensi](#transaksi-dan-konkurensi)
8. [Keamanan, backup, dan restore](#keamanan-backup-dan-restore)
9. [MongoDB](#mongodb)
10. [Pengujian](#pengujian)
11. [Keterbatasan](#keterbatasan)
12. [Penggunaan alat bantu AI](#penggunaan-alat-bantu-ai)

## Masalah yang diselesaikan

Banyak bank sampah masih mencatat setoran di buku tulis. Akibatnya saldo nasabah sulit dicek, harga lama dan harga baru sering tercampur, dan stok gudang tidak cocok dengan catatan penjualan. Basis data ini menjaga aturan berikut secara otomatis:

| Aturan | Cara dijaga |
|---|---|
| Satu nasabah hanya punya satu rekening | `UNIQUE` pada `rekening_tabungan.id_nasabah` |
| Harga setoran mengikuti harga yang berlaku pada tanggal setoran | Function `fn_harga_berlaku` dan trigger `trg_isi_harga` |
| Setoran menambah saldo dan stok; penjualan mengurangi stok | Trigger `trg_setoran_saldo_stok` dan `trg_penjualan_stok` |
| Saldo tidak boleh kurang dari Rp5.000 setelah penarikan | Procedure `sp_penarikan_saldo` dengan `SELECT ... FOR UPDATE` |
| Setiap perubahan harga tercatat | Trigger `trg_log_harga` ke tabel `log_harga` |

## Rancangan basis data

![ERD Bank Sampah Digital](erd/ERD_BankSampah.png)

Skema terdiri atas 14 tabel dan sudah dinormalisasi sampai BCNF. Unsur ERD yang diminta tugas tercakup:

- **1:1** nasabah dan rekening tabungan
- **1:N** nasabah dan setoran, petugas dan setoran
- **M:N** setoran dan jenis sampah (melalui `detail_setoran`), penjualan dan jenis sampah (melalui `detail_penjualan`)
- **Atribut multivalued** nomor telepon nasabah (`telepon_nasabah`)
- **Entitas lemah** `riwayat_harga`, yang dikenali dari jenis sampah dan tanggal berlaku
- **Atribut turunan** subtotal dan total nilai, disediakan lewat view

| Kelompok | Tabel |
|---|---|
| Nasabah | `nasabah`, `telepon_nasabah`, `rekening_tabungan`, `penarikan` |
| Sampah dan harga | `kategori_sampah`, `jenis_sampah`, `riwayat_harga`, `log_harga` |
| Setoran | `setoran`, `detail_setoran` |
| Penjualan | `pengepul`, `penjualan`, `detail_penjualan` |
| Pengguna | `petugas` |

File sumber ERD: [`erd/ERD_BankSampah.drawio`](erd/ERD_BankSampah.drawio), bisa dibuka di [draw.io](https://app.diagrams.net/).

## Struktur repositori

| Lokasi | Isi |
|---|---|
| `erd/` | ERD dalam PNG dan sumber draw.io |
| `proyek/jalankan_semua.ps1` | Membuat basis data dan menjalankan semua skrip utama secara berurutan |
| `proyek/sql/schema.sql` | 14 tabel beserta PK, FK, `UNIQUE`, `CHECK`, dan `DEFAULT` |
| `proyek/sql/data.sql` | Data uji fiktif |
| `proyek/sql/queries.sql` | 12 query untuk kebutuhan informasi KI-01 sampai KI-12 |
| `proyek/sql/optimasi.sql` | View dan 2 indeks |
| `proyek/sql/programmability.sql` | 1 function, 4 trigger, dan 2 stored procedure |
| `proyek/sql/security.sql` | Peran, pengguna, hak akses, dan view khusus nasabah |
| `proyek/sql/transaksi.sql` | Skenario transaksi dan konkurensi |
| `proyek/sql/uji_kinerja.sql` | Data 200.000 setoran untuk membandingkan `EXPLAIN` sebelum dan sesudah indeks |
| `proyek/backup/` | Dump basis data, skrip backup, dan verifikasi restore |
| `proyek/mongodb/` | Skrip koleksi MongoDB dan hasilnya |
| `proyek/alat/` | Pembuat data uji, pengujian otomatis, pengukuran kinerja, dan `uji_lampiran.ps1` |

## Menjalankan proyek

### Prasyarat

- Windows dengan PowerShell
- PostgreSQL 18 (alat `psql`, `createdb`, dan `pg_dump` ada di `C:\Program Files\PostgreSQL\18\bin`)
- Python 3 dengan paket `psycopg`, untuk pengujian otomatis: `python -m pip install --user "psycopg[binary]"`
- MongoDB 8 dan `mongosh`, untuk bagian NoSQL

### Membuat basis data

```powershell
cd proyek
.\jalankan_semua.ps1 -User postgres
```

Tambahkan `-Port 5433` bila server PostgreSQL tidak memakai port bawaan. Skrip membuat basis data `bank_sampah` lalu menjalankan `schema.sql`, `data.sql`, `queries.sql`, `optimasi.sql`, `programmability.sql`, dan `security.sql` secara berurutan. Skrip berhenti bila basis data sudah ada, sehingga data lama tidak tertimpa.

Hasil yang diharapkan pada baris terakhir:

```
Selesai: basis data bank_sampah siap dipakai
```

### Menjalankan semua pengujian

```powershell
.\alat\uji_lampiran.ps1 -Port 5433
```

Skrip ini meminta kata sandi PostgreSQL satu kali, lalu menjalankan perbandingan `EXPLAIN`, 26 uji otomatis, backup dan restore, serta skrip MongoDB. Yang dibuat ulang hanya basis data uji (`bank_sampah_kinerja`, `bank_sampah_uji`, `bank_sampah_restore`), bukan `bank_sampah`. Bagian MongoDB membutuhkan `mongod.exe` dan `mongosh.exe` di folder `%USERPROFILE%\mongodb-banksampah`, atau di folder lain melalui parameter `-Mongo`.

## Query, view, dan indeks

Dua belas query di [`queries.sql`](proyek/sql/queries.sql) masing-masing menjawab satu kebutuhan informasi:

| Jenis | Query |
|---|---|
| Join | Q1 `INNER JOIN` rincian setoran, Q2 `LEFT JOIN` nasabah yang belum pernah menyetor, Q3 `SELF JOIN` perubahan harga, Q4 join lima tabel rincian penjualan |
| Subquery | Q5 subquery skalar saldo di atas rata-rata, Q6 *correlated subquery* setoran terakhir, Q7 `NOT EXISTS` jenis yang belum pernah dijual, Q8 `IN` penyetor sampah logam |
| Agregasi | Q9 berat per kategori tiap bulan, Q10 `HAVING` total setoran di atas 50 kg, Q11 transaksi per petugas, Q12 `HAVING` pengepul dengan pembelian di atas Rp1.000.000 |

View di [`optimasi.sql`](proyek/sql/optimasi.sql) dan [`security.sql`](proyek/sql/security.sql):

| View | Kegunaan |
|---|---|
| `v_rincian_setoran` | Rincian setoran beserta subtotal |
| `v_rekap_penjualan` | Rekap penjualan beserta total nilai |
| `v_rekonsiliasi_saldo` | Membandingkan saldo tersimpan dengan hasil hitung ulang; selisihnya harus 0 |
| `v_saldo_saya`, `v_setoran_saya` | Hanya data milik nasabah yang sedang masuk |

Indeks `idx_setoran_nasabah_tgl` dan `idx_setoran_tgl` diuji pada 200.000 setoran. Median dari tujuh kali pengukuran:

| Query | Sebelum indeks | Sesudah indeks |
|---|---|---|
| P1 riwayat setoran satu nasabah | 83,2 ms | 0,13 ms |
| P2 total berat dalam satu minggu | 80,2 ms | 89,6 ms |
| P3 rincian setoran pada satu hari | 80,9 ms | 0,61 ms |

P2 tidak membaik dengan pengaturan bawaan, karena perencana memilih eksekusi paralel. Tanpa paralel, waktunya turun dari 25,1 ms menjadi 5,8 ms. Analisis lengkapnya ada di Bab 4 laporan.

## Trigger, function, dan stored procedure

| Objek | Fungsi |
|---|---|
| `fn_harga_berlaku(id_jenis, tanggal)` | Mengembalikan harga per kg yang berlaku pada tanggal tertentu |
| `trg_isi_harga` | Mengisi harga detail setoran otomatis, sehingga harga tidak diketik manual |
| `trg_setoran_saldo_stok` | Menambah saldo dan stok saat setoran dicatat, dan menyesuaikannya saat berat dikoreksi atau setoran dihapus |
| `trg_penjualan_stok` | Mengurangi stok saat penjualan, dan menolak penjualan yang melebihi stok |
| `trg_log_harga` | Mencatat setiap perubahan harga ke `log_harga` |
| `sp_daftar_nasabah` | Mendaftarkan nasabah, rekening, dan nomor teleponnya dalam satu langkah |
| `sp_penarikan_saldo` | Memproses penarikan dengan penguncian baris dan batas saldo minimal |

## Transaksi dan konkurensi

[`transaksi.sql`](proyek/sql/transaksi.sql) berisi lima skenario. Jalankan pada salinan basis data:

```powershell
createdb -T bank_sampah bank_sampah_trx
psql -d bank_sampah_trx -f sql/transaksi.sql
```

| Skenario | Yang ditunjukkan |
|---|---|
| T1 | Setoran beberapa jenis sampah tersimpan utuh dengan `COMMIT` |
| T2 | `SAVEPOINT` saat penjualan melebihi stok, lalu `ROLLBACK` penuh |
| T3 | *Lost update* saat dua sesi mengubah saldo tanpa penguncian |
| T4 | Pencegahan *lost update* dengan `SELECT ... FOR UPDATE` |
| T5 | *Deadlock* dua sesi; PostgreSQL membatalkan salah satunya (`40P01`) |

T3 sampai T5 membutuhkan dua sesi `psql`; langkahnya tertulis sebagai komentar di dalam file. Uji otomatis U23 sampai U25 menjalankan ketiganya dengan dua koneksi sungguhan.

## Keamanan, backup, dan restore

Hak akses mengikuti prinsip *least privilege*:

| Peran | Contoh pengguna | Hak akses |
|---|---|---|
| `bs_admin` | `ahmad01` | Semua tabel, tetapi log audit harga hanya boleh dibaca |
| `bs_petugas` | `indah04` | Mencatat setoran dan mengoreksi berat; tidak boleh mengubah harga atau memproses penarikan |
| `bs_bendahara` | `maya02` | Mencatat penjualan dan memproses penarikan lewat procedure; tidak boleh menulis langsung ke tabel penarikan |
| `bs_nasabah` | `nasabah_1` | Hanya melihat saldo dan setoran miliknya sendiri lewat view |

Skrip tidak menyimpan kata sandi. Setelah `security.sql` dijalankan, atur kata sandi tiap pengguna dengan `\password nama_pengguna` di `psql`.

Backup dan uji restore:

```powershell
cd proyek\backup
.\backup_restore.ps1 -User postgres
```

Skrip membuat dump format *custom* dan teks, me-*restore* ke `bank_sampah_restore`, lalu membandingkan jumlah baris dan *checksum* ke-14 tabel. Hasil yang diharapkan: `IDENTIK: 14 tabel cocok`.

## MongoDB

Dua kebutuhan data disimpan di MongoDB karena bentuk dokumennya berbeda-beda:

- **`log_timbangan`**: hasil penimbangan dari alat, kadang disertai foto, percobaan ulang, atau kode galat alat
- **`kegiatan_edukasi`**: kegiatan sosialisasi dengan topik, materi, perlengkapan, dan umpan balik yang tidak seragam

```powershell
mongosh "mongodb://localhost:27017/bank_sampah_uji" proyek/mongodb/bank_sampah.mongodb.js
```

Skrip menjalankan *create*, *read*, *update*, *delete*, dan *aggregation* ringkasan per alat timbang. Skrip ini menghapus lalu membuat ulang kedua koleksi, jadi gunakan basis data khusus uji. Rencana replikasi dan *sharding* dibahas di Bab 6 laporan.

## Pengujian

[`uji.py`](proyek/alat/uji.py) menjalankan 26 uji otomatis terhadap salinan basis data:

| Kelompok | Uji |
|---|---|
| Constraint | U01–U03: FK, `UNIQUE`, dan `CHECK` menolak data yang salah |
| Trigger | U04–U09: harga otomatis, saldo dan stok saat *insert*, *update*, *delete*, stok kurang, dan audit harga |
| Procedure | U10–U14: pendaftaran nasabah dan batas penarikan, termasuk kasus pinggir Rp4.999 dan Rp5.000 |
| Hak akses | U15–U22: setiap peran hanya bisa melakukan yang diizinkan |
| Konkurensi | U23–U25: *lost update*, penguncian, dan *deadlock* |
| Konsistensi | U26: tidak ada selisih saldo setelah semua uji |

Hasil terakhir: **26 dari 26 lulus**. Rinciannya tersimpan di [`hasil_uji.json`](proyek/alat/hasil_uji.json).

## Keterbatasan

- Proyek ini hanya basis data, tanpa aplikasi antarmuka.
- Skrip PowerShell ditulis untuk Windows; di Linux atau macOS, jalankan file SQL secara manual dengan urutan yang sama.
- Pengukuran kinerja memakai data sintetis di satu laptop, jadi angkanya bisa berbeda di mesin lain.
- Rencana replikasi dan *sharding* MongoDB masih berupa rancangan dan belum diuji di klaster.

## Penggunaan alat bantu AI

Proyek ini dikerjakan dengan bantuan Claude (Anthropic) untuk analisis kebutuhan, perancangan, penulisan skrip, pengujian, dan penyusunan dokumentasi. Seluruh skrip dijalankan dan diperiksa ulang oleh penulis. Deklarasi lengkapnya ada di Lampiran D laporan proyek.
