-- 6. security.sql : peran, pengguna, dan hak akses (least privilege)
-- Kata sandi tidak ditulis di skrip. Setelah dijalankan, atur dengan: \password nama_pengguna

DO $$
DECLARE r TEXT;
BEGIN
  FOREACH r IN ARRAY ARRAY['bs_admin', 'bs_petugas', 'bs_bendahara', 'bs_nasabah'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('CREATE ROLE %I NOLOGIN', r);
    END IF;
  END LOOP;
  FOREACH r IN ARRAY ARRAY['ahmad01', 'indah04', 'maya02', 'nasabah_1'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('CREATE ROLE %I LOGIN', r);
    END IF;
  END LOOP;
END $$;
GRANT bs_admin     TO ahmad01;
GRANT bs_petugas   TO indah04;
GRANT bs_bendahara TO maya02;
GRANT bs_nasabah   TO nasabah_1;

-- View milik nasabah: hanya baris yang cocok dengan pengguna nasabah_<id>
CREATE VIEW v_saldo_saya WITH (security_barrier) AS
SELECT r.no_rekening, n.nama, r.saldo
FROM rekening_tabungan r JOIN nasabah n ON n.id_nasabah = r.id_nasabah
WHERE CURRENT_USER = 'nasabah_' || n.id_nasabah;

CREATE VIEW v_setoran_saya WITH (security_barrier) AS
SELECT id_setoran, tgl_setoran, nama_jenis, berat_kg, harga_per_kg, subtotal
FROM v_rincian_setoran
WHERE CURRENT_USER = 'nasabah_' || id_nasabah;

-- Cabut hak bawaan PUBLIC, lalu berikan seperlunya
REVOKE ALL ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO bs_admin, bs_petugas, bs_bendahara, bs_nasabah;

-- Admin: penuh, tetapi log audit hanya boleh dibaca
GRANT ALL ON ALL TABLES IN SCHEMA public TO bs_admin;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON log_harga FROM bs_admin;
GRANT EXECUTE ON ALL ROUTINES IN SCHEMA public TO bs_admin;

-- Petugas timbang: baca data master, catat setoran, daftarkan nasabah
GRANT SELECT ON nasabah, telepon_nasabah, kategori_sampah, jenis_sampah, riwayat_harga,
                petugas, v_rincian_setoran TO bs_petugas;
GRANT SELECT, INSERT ON setoran, detail_setoran TO bs_petugas;
GRANT UPDATE (berat_kg) ON detail_setoran TO bs_petugas;   -- koreksi berat saja, harga tidak
GRANT EXECUTE ON FUNCTION fn_harga_berlaku TO bs_petugas;
GRANT EXECUTE ON PROCEDURE sp_daftar_nasabah TO bs_petugas;

-- Bendahara: catat penjualan; penarikan hanya lewat procedure
GRANT SELECT ON nasabah, rekening_tabungan, petugas, kategori_sampah, jenis_sampah, pengepul,
                penarikan, v_rekap_penjualan, v_rekonsiliasi_saldo TO bs_bendahara;
GRANT SELECT, INSERT, UPDATE ON penjualan, detail_penjualan TO bs_bendahara;
GRANT EXECUTE ON PROCEDURE sp_penarikan_saldo TO bs_bendahara;

-- Nasabah: hanya view miliknya sendiri
GRANT SELECT ON v_saldo_saya, v_setoran_saya TO bs_nasabah;
