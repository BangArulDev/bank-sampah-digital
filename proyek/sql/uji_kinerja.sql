-- 8. uji_kinerja.sql : perbandingan EXPLAIN sebelum dan sesudah indeks
-- Jalankan di basis data TERPISAH yang baru berisi schema.sql:
--   createdb bank_sampah_kinerja
--   psql -d bank_sampah_kinerja -f schema.sql -f uji_kinerja.sql
SELECT setseed(0.2026);
INSERT INTO nasabah (nama, alamat) SELECT 'Nasabah ' || g, 'Alamat ' || g FROM generate_series(1, 5000) g;
INSERT INTO petugas (nama, username) SELECT 'Petugas ' || g, 'petugas' || g FROM generate_series(1, 15) g;
INSERT INTO kategori_sampah (nama_kategori) VALUES ('Uji');
INSERT INTO jenis_sampah (id_kategori, nama_jenis) SELECT 1, 'Jenis ' || g FROM generate_series(1, 15) g;
INSERT INTO setoran (id_nasabah, id_petugas, tgl_setoran)
SELECT 1 + FLOOR(RANDOM() * 5000)::INT, 1 + FLOOR(RANDOM() * 15)::INT,
       DATE '2022-01-01' + FLOOR(RANDOM() * 1800)::INT
FROM generate_series(1, 200000);
INSERT INTO detail_setoran
SELECT s.id_setoran, 1 + (s.id_setoran + k * 4) % 15, ROUND((1 + RANDOM() * 15)::NUMERIC, 1), 3000
FROM setoran s CROSS JOIN generate_series(0, 1) k;
VACUUM ANALYZE;

\echo === P1 sebelum indeks: riwayat setoran satu nasabah ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT id_setoran, tgl_setoran FROM setoran WHERE id_nasabah = 1234 ORDER BY tgl_setoran DESC;
\echo === P2 sebelum indeks: total berat setoran dalam satu minggu ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(d.berat_kg) FROM setoran s JOIN detail_setoran d ON d.id_setoran = s.id_setoran
WHERE s.tgl_setoran BETWEEN DATE '2026-03-01' AND DATE '2026-03-07';
\echo === P3 sebelum indeks: rincian setoran pada satu hari ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT s.id_setoran, s.id_nasabah, d.id_jenis, d.berat_kg FROM setoran s
JOIN detail_setoran d ON d.id_setoran = s.id_setoran WHERE s.tgl_setoran = DATE '2026-03-05';

CREATE INDEX idx_setoran_nasabah_tgl ON setoran (id_nasabah, tgl_setoran DESC);
CREATE INDEX idx_setoran_tgl ON setoran (tgl_setoran);
VACUUM ANALYZE;

\echo === P1 sesudah indeks ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT id_setoran, tgl_setoran FROM setoran WHERE id_nasabah = 1234 ORDER BY tgl_setoran DESC;
\echo === P2 sesudah indeks ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(d.berat_kg) FROM setoran s JOIN detail_setoran d ON d.id_setoran = s.id_setoran
WHERE s.tgl_setoran BETWEEN DATE '2026-03-01' AND DATE '2026-03-07';
\echo === P3 sesudah indeks: rincian setoran pada satu hari ===
EXPLAIN (ANALYZE, BUFFERS)
SELECT s.id_setoran, s.id_nasabah, d.id_jenis, d.berat_kg FROM setoran s
JOIN detail_setoran d ON d.id_setoran = s.id_setoran WHERE s.tgl_setoran = DATE '2026-03-05';
