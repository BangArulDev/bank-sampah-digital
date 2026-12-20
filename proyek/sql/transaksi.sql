-- 7. transaksi.sql : skenario transaksi dan konkurensi
-- Jalankan pada SALINAN basis data agar data utama tidak berubah:
--   createdb -T bank_sampah bank_sampah_uji
--   psql -d bank_sampah_uji -f transaksi.sql
-- Galat pada T2 memang disengaja.

\echo === T1: setoran atomik (COMMIT) ===
SELECT saldo AS saldo_awal FROM rekening_tabungan WHERE no_rekening = 'BS-0001';
BEGIN;
INSERT INTO setoran (id_nasabah, id_petugas, tgl_setoran)
VALUES (1, 4, DATE '2026-12-15') RETURNING id_setoran \gset
INSERT INTO detail_setoran (id_setoran, id_jenis, berat_kg) VALUES (:id_setoran, 1, 2.5);
INSERT INTO detail_setoran (id_setoran, id_jenis, berat_kg) VALUES (:id_setoran, 5, 4.0);
COMMIT;
SELECT saldo AS saldo_akhir FROM rekening_tabungan WHERE no_rekening = 'BS-0001';

\echo === T2: penjualan dengan SAVEPOINT, lalu ROLLBACK penuh ===
SELECT id_jenis, stok_kg FROM jenis_sampah WHERE id_jenis IN (13, 15) ORDER BY id_jenis;
BEGIN;
INSERT INTO penjualan (id_pengepul, id_petugas, tgl_penjualan)
VALUES (8, 2, DATE '2026-12-15') RETURNING id_penjualan \gset
INSERT INTO detail_penjualan VALUES (:id_penjualan, 13, 5, 400);
SAVEPOINT sebelum_minyak;
INSERT INTO detail_penjualan VALUES (:id_penjualan, 15, 99999, 6000);   -- ditolak: stok kurang
ROLLBACK TO SAVEPOINT sebelum_minyak;
COMMIT;                                                                  -- jenis 13 tetap tersimpan
SELECT id_jenis, stok_kg FROM jenis_sampah WHERE id_jenis IN (13, 15) ORDER BY id_jenis;
BEGIN;
DELETE FROM detail_penjualan WHERE id_penjualan = :id_penjualan;
ROLLBACK;                                                                -- penghapusan dibatalkan
SELECT COUNT(*) AS baris_setelah_rollback FROM detail_penjualan WHERE id_penjualan = :id_penjualan;

-- Skenario berikut membutuhkan DUA sesi psql (A dan B). Jalankan sesuai nomor urut.
--
-- T3: LOST UPDATE (READ COMMITTED, tanpa penguncian). Catat saldo awal S.
--   1 A: BEGIN;  SELECT saldo FROM rekening_tabungan WHERE no_rekening = 'BS-0002';   -- S
--   2 B: BEGIN;  SELECT saldo FROM rekening_tabungan WHERE no_rekening = 'BS-0002';   -- S
--   3 A: UPDATE rekening_tabungan SET saldo = <S - 50000> WHERE no_rekening = 'BS-0002';  COMMIT;
--   4 B: UPDATE rekening_tabungan SET saldo = <S - 30000> WHERE no_rekening = 'BS-0002';  COMMIT;
--   Hasil S - 30000: penarikan sesi A hilang.
--
-- T4: PENCEGAHAN dengan SELECT ... FOR UPDATE (dipakai di sp_penarikan_saldo)
--   1 A: BEGIN;  CALL sp_penarikan_saldo('BS-0003', 2, 50000);
--   2 B: CALL sp_penarikan_saldo('BS-0003', 2, 30000);      -- menunggu sesi A
--   3 A: COMMIT;                                            -- sesi B lanjut
--   Hasil S - 80000: kedua penarikan tercatat.
--
-- T5: DEADLOCK
--   1 A: BEGIN;  UPDATE jenis_sampah SET stok_kg = stok_kg WHERE id_jenis = 1;
--   2 B: BEGIN;  UPDATE jenis_sampah SET stok_kg = stok_kg WHERE id_jenis = 5;
--   3 A: UPDATE jenis_sampah SET stok_kg = stok_kg WHERE id_jenis = 5;   -- menunggu B
--   4 B: UPDATE jenis_sampah SET stok_kg = stok_kg WHERE id_jenis = 1;   -- deadlock terdeteksi
--   Salah satu sesi dibatalkan PostgreSQL (SQLSTATE 40P01), sesi lain dapat COMMIT.
