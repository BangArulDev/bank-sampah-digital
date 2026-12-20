-- 3. queries.sql : 12 query untuk menjawab KI-01 sampai KI-12

-- ===== JOIN =====
-- Q1 (KI-01) INNER JOIN: rincian setoran nasabah nomor 1
SELECT s.id_setoran, s.tgl_setoran, j.nama_jenis, d.berat_kg, d.harga_per_kg,
       ROUND(d.berat_kg * d.harga_per_kg, 2) AS subtotal
FROM setoran s
JOIN detail_setoran d ON d.id_setoran = s.id_setoran
JOIN jenis_sampah j   ON j.id_jenis = d.id_jenis
WHERE s.id_nasabah = 1
ORDER BY s.tgl_setoran DESC, s.id_setoran DESC, j.nama_jenis;

-- Q2 (KI-02) LEFT JOIN: nasabah yang belum pernah menyetor
SELECT n.id_nasabah, n.nama, n.tgl_daftar
FROM nasabah n
LEFT JOIN setoran s ON s.id_nasabah = n.id_nasabah
WHERE s.id_setoran IS NULL
ORDER BY n.id_nasabah;

-- Q3 (KI-03) SELF JOIN: perubahan harga dibanding harga sebelumnya
SELECT j.nama_jenis, baru.tgl_berlaku, lama.harga_per_kg AS harga_lama,
       baru.harga_per_kg AS harga_baru,
       ROUND((baru.harga_per_kg - lama.harga_per_kg) * 100 / lama.harga_per_kg, 1) AS persen
FROM riwayat_harga baru
JOIN riwayat_harga lama
  ON lama.id_jenis = baru.id_jenis
 AND lama.tgl_berlaku = (SELECT MAX(x.tgl_berlaku) FROM riwayat_harga x
                         WHERE x.id_jenis = baru.id_jenis
                           AND x.tgl_berlaku < baru.tgl_berlaku)
JOIN jenis_sampah j ON j.id_jenis = baru.id_jenis
ORDER BY j.nama_jenis, baru.tgl_berlaku;

-- Q4 (KI-04) JOIN lima tabel: rincian penjualan ke tiap pengepul
SELECT g.nama AS pengepul, p.id_penjualan, p.tgl_penjualan, j.nama_jenis, d.berat_kg,
       ROUND(d.berat_kg * d.harga_jual_per_kg, 2) AS subtotal, t.nama AS petugas
FROM pengepul g
JOIN penjualan p        ON p.id_pengepul = g.id_pengepul
JOIN detail_penjualan d ON d.id_penjualan = p.id_penjualan
JOIN jenis_sampah j     ON j.id_jenis = d.id_jenis
JOIN petugas t          ON t.id_petugas = p.id_petugas
ORDER BY g.nama, p.tgl_penjualan, p.id_penjualan, j.nama_jenis;

-- ===== SUBQUERY =====
-- Q5 (KI-05) subquery skalar: saldo di atas rata-rata
SELECT n.nama, r.no_rekening, r.saldo
FROM rekening_tabungan r
JOIN nasabah n ON n.id_nasabah = r.id_nasabah
WHERE r.saldo > (SELECT AVG(saldo) FROM rekening_tabungan)
ORDER BY r.saldo DESC;

-- Q6 (KI-06) correlated subquery: setoran terakhir tiap nasabah
SELECT n.nama, s.id_setoran, s.tgl_setoran
FROM setoran s
JOIN nasabah n ON n.id_nasabah = s.id_nasabah
WHERE s.id_setoran = (SELECT x.id_setoran FROM setoran x
                      WHERE x.id_nasabah = s.id_nasabah
                      ORDER BY x.tgl_setoran DESC, x.id_setoran DESC
                      LIMIT 1)
ORDER BY s.tgl_setoran DESC, n.nama;

-- Q7 (KI-07) NOT EXISTS: jenis sampah yang belum pernah dijual
SELECT j.nama_jenis, j.stok_kg
FROM jenis_sampah j
WHERE NOT EXISTS (SELECT 1 FROM detail_penjualan d WHERE d.id_jenis = j.id_jenis)
ORDER BY j.nama_jenis;

-- Q8 (KI-08) IN: nasabah yang pernah menyetor kategori logam
SELECT n.id_nasabah, n.nama
FROM nasabah n
WHERE n.id_nasabah IN (SELECT s.id_nasabah
                       FROM setoran s
                       JOIN detail_setoran d  ON d.id_setoran = s.id_setoran
                       JOIN jenis_sampah j    ON j.id_jenis = d.id_jenis
                       JOIN kategori_sampah k ON k.id_kategori = j.id_kategori
                       WHERE k.nama_kategori = 'Logam')
ORDER BY n.id_nasabah;

-- ===== AGREGASI =====
-- Q9 (KI-09) GROUP BY: berat setoran per kategori tiap bulan
SELECT TO_CHAR(s.tgl_setoran, 'YYYY-MM') AS bulan, k.nama_kategori,
       SUM(d.berat_kg) AS total_kg
FROM setoran s
JOIN detail_setoran d  ON d.id_setoran = s.id_setoran
JOIN jenis_sampah j    ON j.id_jenis = d.id_jenis
JOIN kategori_sampah k ON k.id_kategori = j.id_kategori
GROUP BY TO_CHAR(s.tgl_setoran, 'YYYY-MM'), k.nama_kategori
ORDER BY bulan, total_kg DESC;

-- Q10 (KI-10) GROUP BY + HAVING: total setoran di atas 50 kg
SELECT n.nama, COUNT(DISTINCT s.id_setoran) AS jumlah_setoran, SUM(d.berat_kg) AS total_kg
FROM nasabah n
JOIN setoran s        ON s.id_nasabah = n.id_nasabah
JOIN detail_setoran d ON d.id_setoran = s.id_setoran
GROUP BY n.id_nasabah, n.nama
HAVING SUM(d.berat_kg) > 50
ORDER BY total_kg DESC;

-- Q11 (KI-11) GROUP BY: transaksi setoran yang dilayani tiap petugas timbang
SELECT p.nama, COUNT(s.id_setoran) AS jumlah_transaksi
FROM petugas p
LEFT JOIN setoran s ON s.id_petugas = p.id_petugas
WHERE p.peran = 'petugas_timbang'
GROUP BY p.id_petugas, p.nama
ORDER BY jumlah_transaksi DESC, p.nama;

-- Q12 (KI-12) GROUP BY + HAVING: pengepul dengan pembelian di atas Rp1.000.000
SELECT g.nama, COUNT(DISTINCT p.id_penjualan) AS jumlah_transaksi,
       SUM(ROUND(d.berat_kg * d.harga_jual_per_kg, 2)) AS total_pembelian
FROM pengepul g
JOIN penjualan p        ON p.id_pengepul = g.id_pengepul
JOIN detail_penjualan d ON d.id_penjualan = p.id_penjualan
GROUP BY g.id_pengepul, g.nama
HAVING SUM(ROUND(d.berat_kg * d.harga_jual_per_kg, 2)) > 1000000
ORDER BY total_pembelian DESC;
