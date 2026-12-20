-- 4. optimasi.sql : view dan indeks

CREATE VIEW v_rincian_setoran AS          -- menyediakan atribut turunan subtotal
SELECT s.id_setoran, s.tgl_setoran, n.id_nasabah, n.nama AS nama_nasabah,
       j.nama_jenis, k.nama_kategori, d.berat_kg, d.harga_per_kg,
       ROUND(d.berat_kg * d.harga_per_kg, 2) AS subtotal
FROM setoran s
JOIN nasabah n         ON n.id_nasabah = s.id_nasabah
JOIN detail_setoran d  ON d.id_setoran = s.id_setoran
JOIN jenis_sampah j    ON j.id_jenis = d.id_jenis
JOIN kategori_sampah k ON k.id_kategori = j.id_kategori;

CREATE VIEW v_rekap_penjualan AS          -- menyediakan atribut turunan total_nilai
SELECT p.id_penjualan, p.tgl_penjualan, g.nama AS nama_pengepul,
       SUM(d.berat_kg) AS total_kg,
       SUM(ROUND(d.berat_kg * d.harga_jual_per_kg, 2)) AS total_nilai
FROM penjualan p
JOIN pengepul g         ON g.id_pengepul = p.id_pengepul
JOIN detail_penjualan d ON d.id_penjualan = p.id_penjualan
GROUP BY p.id_penjualan, p.tgl_penjualan, g.nama;

CREATE VIEW v_rekonsiliasi_saldo AS       -- selisih harus selalu 0
SELECT r.no_rekening, n.nama, r.saldo,
       COALESCE(m.masuk, 0) AS total_setoran, COALESCE(t.keluar, 0) AS total_penarikan,
       r.saldo - (COALESCE(m.masuk, 0) - COALESCE(t.keluar, 0)) AS selisih
FROM rekening_tabungan r
JOIN nasabah n ON n.id_nasabah = r.id_nasabah
LEFT JOIN (SELECT s.id_nasabah, SUM(ROUND(d.berat_kg * d.harga_per_kg, 2)) AS masuk
           FROM setoran s JOIN detail_setoran d ON d.id_setoran = s.id_setoran
           GROUP BY s.id_nasabah) m ON m.id_nasabah = r.id_nasabah
LEFT JOIN (SELECT no_rekening, SUM(jumlah) AS keluar
           FROM penarikan GROUP BY no_rekening) t ON t.no_rekening = r.no_rekening;

-- riwayat setoran satu nasabah, terbaru lebih dulu (Q1, Q6)
CREATE INDEX idx_setoran_nasabah_tgl ON setoran (id_nasabah, tgl_setoran DESC);
-- laporan setoran pada rentang tanggal tertentu
CREATE INDEX idx_setoran_tgl ON setoran (tgl_setoran);
