-- 5. programmability.sql : function, trigger, dan stored procedure
-- SECURITY DEFINER dipakai agar pengguna tidak perlu hak UPDATE langsung pada saldo dan stok.

-- FUNCTION: harga yang berlaku pada tanggal tertentu (AB-03)
CREATE FUNCTION fn_harga_berlaku(p_id_jenis INTEGER, p_tanggal DATE)
RETURNS NUMERIC LANGUAGE plpgsql STABLE AS $$
DECLARE v_harga NUMERIC;
BEGIN
  SELECT harga_per_kg INTO v_harga
  FROM riwayat_harga
  WHERE id_jenis = p_id_jenis AND tgl_berlaku <= p_tanggal
  ORDER BY tgl_berlaku DESC LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Harga jenis % belum ada pada %', p_id_jenis, p_tanggal;
  END IF;
  RETURN v_harga;
END $$;

-- TRIGGER 1: mengisi harga detail setoran secara otomatis (AB-03)
CREATE FUNCTION tf_isi_harga() RETURNS TRIGGER LANGUAGE plpgsql
SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  SELECT fn_harga_berlaku(NEW.id_jenis, s.tgl_setoran) INTO NEW.harga_per_kg
  FROM setoran s WHERE s.id_setoran = NEW.id_setoran;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_isi_harga BEFORE INSERT ON detail_setoran
FOR EACH ROW EXECUTE FUNCTION tf_isi_harga();

-- TRIGGER 2: setoran menambah saldo dan stok (AB-04); koreksi/hapus ikut disesuaikan
CREATE FUNCTION tf_setoran_saldo_stok() RETURNS TRIGGER LANGUAGE plpgsql
SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF TG_OP IN ('UPDATE', 'DELETE') THEN
    UPDATE jenis_sampah SET stok_kg = stok_kg - OLD.berat_kg WHERE id_jenis = OLD.id_jenis;
    UPDATE rekening_tabungan r SET saldo = saldo - ROUND(OLD.berat_kg * OLD.harga_per_kg, 2)
    FROM setoran s WHERE s.id_setoran = OLD.id_setoran AND r.id_nasabah = s.id_nasabah;
  END IF;
  IF TG_OP IN ('INSERT', 'UPDATE') THEN
    UPDATE jenis_sampah SET stok_kg = stok_kg + NEW.berat_kg WHERE id_jenis = NEW.id_jenis;
    UPDATE rekening_tabungan r SET saldo = saldo + ROUND(NEW.berat_kg * NEW.harga_per_kg, 2)
    FROM setoran s WHERE s.id_setoran = NEW.id_setoran AND r.id_nasabah = s.id_nasabah;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Nasabah pada setoran % belum memiliki rekening', NEW.id_setoran;
    END IF;
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_setoran_saldo_stok AFTER INSERT OR UPDATE OR DELETE ON detail_setoran
FOR EACH ROW EXECUTE FUNCTION tf_setoran_saldo_stok();

-- TRIGGER 3: penjualan mengurangi stok dan ditolak bila stok kurang (AB-06)
CREATE FUNCTION tf_penjualan_stok() RETURNS TRIGGER LANGUAGE plpgsql
SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF TG_OP IN ('UPDATE', 'DELETE') THEN
    UPDATE jenis_sampah SET stok_kg = stok_kg + OLD.berat_kg WHERE id_jenis = OLD.id_jenis;
  END IF;
  IF TG_OP IN ('INSERT', 'UPDATE') THEN
    UPDATE jenis_sampah SET stok_kg = stok_kg - NEW.berat_kg
    WHERE id_jenis = NEW.id_jenis AND stok_kg >= NEW.berat_kg;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Stok jenis % tidak mencukupi untuk penjualan % kg', NEW.id_jenis, NEW.berat_kg;
    END IF;
  END IF;
  RETURN NULL;
END $$;
CREATE TRIGGER trg_penjualan_stok AFTER INSERT OR UPDATE OR DELETE ON detail_penjualan
FOR EACH ROW EXECUTE FUNCTION tf_penjualan_stok();

-- TRIGGER 4: audit perubahan harga (AB-07)
CREATE FUNCTION tf_log_harga() RETURNS TRIGGER LANGUAGE plpgsql
SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  INSERT INTO log_harga (id_jenis, tgl_berlaku, aksi, harga_lama, harga_baru)
  VALUES (COALESCE(NEW.id_jenis, OLD.id_jenis), COALESCE(NEW.tgl_berlaku, OLD.tgl_berlaku),
          TG_OP, OLD.harga_per_kg, NEW.harga_per_kg);
  RETURN NULL;
END $$;
CREATE TRIGGER trg_log_harga AFTER INSERT OR UPDATE OR DELETE ON riwayat_harga
FOR EACH ROW EXECUTE FUNCTION tf_log_harga();

-- PROCEDURE 1: pendaftaran nasabah sekaligus rekening dan telepon (AB-01)
CREATE PROCEDURE sp_daftar_nasabah(p_nama VARCHAR, p_alamat VARCHAR, p_telepon VARCHAR[],
                                   INOUT p_no_rekening VARCHAR DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_id INTEGER;
BEGIN
  INSERT INTO nasabah (nama, alamat) VALUES (p_nama, p_alamat) RETURNING id_nasabah INTO v_id;
  INSERT INTO telepon_nasabah SELECT DISTINCT v_id, t FROM unnest(p_telepon) AS t;
  p_no_rekening := 'BS-' || LPAD(v_id::TEXT, GREATEST(4, LENGTH(v_id::TEXT)), '0');
  INSERT INTO rekening_tabungan (no_rekening, id_nasabah) VALUES (p_no_rekening, v_id);
END $$;

-- PROCEDURE 2: penarikan saldo dengan penguncian baris (AB-05, AB-08)
CREATE PROCEDURE sp_penarikan_saldo(p_no_rekening VARCHAR, p_id_petugas INTEGER, p_jumlah NUMERIC)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  c_saldo_minimal CONSTANT NUMERIC := 5000;
  v_saldo NUMERIC;
BEGIN
  IF p_jumlah IS NULL OR p_jumlah <= 0 THEN
    RAISE EXCEPTION 'Jumlah penarikan harus lebih dari 0';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM petugas
                 WHERE id_petugas = p_id_petugas AND peran IN ('bendahara', 'admin')) THEN
    RAISE EXCEPTION 'Petugas % tidak berwenang memproses penarikan', p_id_petugas;
  END IF;
  SELECT saldo INTO v_saldo FROM rekening_tabungan
  WHERE no_rekening = p_no_rekening FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Rekening % tidak ditemukan', p_no_rekening;
  END IF;
  IF v_saldo - p_jumlah < c_saldo_minimal THEN
    RAISE EXCEPTION 'Saldo tidak cukup: saldo %, saldo minimal %', v_saldo, c_saldo_minimal;
  END IF;
  UPDATE rekening_tabungan SET saldo = saldo - p_jumlah WHERE no_rekening = p_no_rekening;
  INSERT INTO penarikan (no_rekening, id_petugas, jumlah)
  VALUES (p_no_rekening, p_id_petugas, p_jumlah);
END $$;
