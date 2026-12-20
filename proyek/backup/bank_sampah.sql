--
-- PostgreSQL database dump
--

\restrict fQGMil94Igj732gnghOXQHaK3sEZ1hQ1EHBs03UN6hntIuTYUbDviwsmboIdIZN

-- Dumped from database version 18.4
-- Dumped by pg_dump version 18.4

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: fn_harga_berlaku(integer, date); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.fn_harga_berlaku(p_id_jenis integer, p_tanggal date) RETURNS numeric
    LANGUAGE plpgsql STABLE
    AS $$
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


ALTER FUNCTION public.fn_harga_berlaku(p_id_jenis integer, p_tanggal date) OWNER TO postgres;

--
-- Name: sp_daftar_nasabah(character varying, character varying, character varying[], character varying); Type: PROCEDURE; Schema: public; Owner: postgres
--

CREATE PROCEDURE public.sp_daftar_nasabah(IN p_nama character varying, IN p_alamat character varying, IN p_telepon character varying[], INOUT p_no_rekening character varying DEFAULT NULL::character varying)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
DECLARE v_id INTEGER;
BEGIN
  INSERT INTO nasabah (nama, alamat) VALUES (p_nama, p_alamat) RETURNING id_nasabah INTO v_id;
  INSERT INTO telepon_nasabah SELECT DISTINCT v_id, t FROM unnest(p_telepon) AS t;
  p_no_rekening := 'BS-' || LPAD(v_id::TEXT, GREATEST(4, LENGTH(v_id::TEXT)), '0');
  INSERT INTO rekening_tabungan (no_rekening, id_nasabah) VALUES (p_no_rekening, v_id);
END $$;


ALTER PROCEDURE public.sp_daftar_nasabah(IN p_nama character varying, IN p_alamat character varying, IN p_telepon character varying[], INOUT p_no_rekening character varying) OWNER TO postgres;

--
-- Name: sp_penarikan_saldo(character varying, integer, numeric); Type: PROCEDURE; Schema: public; Owner: postgres
--

CREATE PROCEDURE public.sp_penarikan_saldo(IN p_no_rekening character varying, IN p_id_petugas integer, IN p_jumlah numeric)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


ALTER PROCEDURE public.sp_penarikan_saldo(IN p_no_rekening character varying, IN p_id_petugas integer, IN p_jumlah numeric) OWNER TO postgres;

--
-- Name: tf_isi_harga(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.tf_isi_harga() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
BEGIN
  SELECT fn_harga_berlaku(NEW.id_jenis, s.tgl_setoran) INTO NEW.harga_per_kg
  FROM setoran s WHERE s.id_setoran = NEW.id_setoran;
  RETURN NEW;
END $$;


ALTER FUNCTION public.tf_isi_harga() OWNER TO postgres;

--
-- Name: tf_log_harga(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.tf_log_harga() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
BEGIN
  INSERT INTO log_harga (id_jenis, tgl_berlaku, aksi, harga_lama, harga_baru)
  VALUES (COALESCE(NEW.id_jenis, OLD.id_jenis), COALESCE(NEW.tgl_berlaku, OLD.tgl_berlaku),
          TG_OP, OLD.harga_per_kg, NEW.harga_per_kg);
  RETURN NULL;
END $$;


ALTER FUNCTION public.tf_log_harga() OWNER TO postgres;

--
-- Name: tf_penjualan_stok(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.tf_penjualan_stok() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


ALTER FUNCTION public.tf_penjualan_stok() OWNER TO postgres;

--
-- Name: tf_setoran_saldo_stok(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.tf_setoran_saldo_stok() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


ALTER FUNCTION public.tf_setoran_saldo_stok() OWNER TO postgres;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: detail_penjualan; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.detail_penjualan (
    id_penjualan integer NOT NULL,
    id_jenis integer NOT NULL,
    berat_kg numeric(8,2) NOT NULL,
    harga_jual_per_kg numeric(10,2) NOT NULL,
    CONSTRAINT detail_penjualan_berat_kg_check CHECK ((berat_kg > (0)::numeric)),
    CONSTRAINT detail_penjualan_harga_jual_per_kg_check CHECK ((harga_jual_per_kg > (0)::numeric))
);


ALTER TABLE public.detail_penjualan OWNER TO postgres;

--
-- Name: detail_setoran; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.detail_setoran (
    id_setoran integer NOT NULL,
    id_jenis integer NOT NULL,
    berat_kg numeric(8,2) NOT NULL,
    harga_per_kg numeric(10,2) NOT NULL,
    CONSTRAINT detail_setoran_berat_kg_check CHECK ((berat_kg > (0)::numeric)),
    CONSTRAINT detail_setoran_harga_per_kg_check CHECK ((harga_per_kg > (0)::numeric))
);


ALTER TABLE public.detail_setoran OWNER TO postgres;

--
-- Name: jenis_sampah; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.jenis_sampah (
    id_jenis integer NOT NULL,
    id_kategori integer NOT NULL,
    nama_jenis character varying(80) NOT NULL,
    stok_kg numeric(10,2) DEFAULT 0 NOT NULL,
    CONSTRAINT jenis_sampah_stok_kg_check CHECK ((stok_kg >= (0)::numeric))
);


ALTER TABLE public.jenis_sampah OWNER TO postgres;

--
-- Name: jenis_sampah_id_jenis_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.jenis_sampah ALTER COLUMN id_jenis ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.jenis_sampah_id_jenis_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: kategori_sampah; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.kategori_sampah (
    id_kategori integer NOT NULL,
    nama_kategori character varying(50) NOT NULL
);


ALTER TABLE public.kategori_sampah OWNER TO postgres;

--
-- Name: kategori_sampah_id_kategori_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.kategori_sampah ALTER COLUMN id_kategori ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.kategori_sampah_id_kategori_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: log_harga; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.log_harga (
    id_log integer NOT NULL,
    id_jenis integer NOT NULL,
    tgl_berlaku date NOT NULL,
    aksi character varying(6) NOT NULL,
    harga_lama numeric(10,2),
    harga_baru numeric(10,2),
    diubah_oleh character varying(63) DEFAULT SESSION_USER NOT NULL,
    waktu timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT log_harga_aksi_check CHECK (((aksi)::text = ANY ((ARRAY['INSERT'::character varying, 'UPDATE'::character varying, 'DELETE'::character varying])::text[])))
);


ALTER TABLE public.log_harga OWNER TO postgres;

--
-- Name: log_harga_id_log_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.log_harga ALTER COLUMN id_log ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.log_harga_id_log_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: nasabah; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.nasabah (
    id_nasabah integer NOT NULL,
    nama character varying(100) NOT NULL,
    alamat character varying(200) NOT NULL,
    tgl_daftar date DEFAULT CURRENT_DATE NOT NULL
);


ALTER TABLE public.nasabah OWNER TO postgres;

--
-- Name: nasabah_id_nasabah_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.nasabah ALTER COLUMN id_nasabah ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.nasabah_id_nasabah_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: penarikan; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.penarikan (
    id_penarikan integer NOT NULL,
    no_rekening character varying(10) NOT NULL,
    id_petugas integer NOT NULL,
    tgl_penarikan date DEFAULT CURRENT_DATE NOT NULL,
    jumlah numeric(14,2) NOT NULL,
    CONSTRAINT penarikan_jumlah_check CHECK ((jumlah > (0)::numeric))
);


ALTER TABLE public.penarikan OWNER TO postgres;

--
-- Name: penarikan_id_penarikan_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.penarikan ALTER COLUMN id_penarikan ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.penarikan_id_penarikan_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: pengepul; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.pengepul (
    id_pengepul integer NOT NULL,
    nama character varying(100) NOT NULL,
    alamat character varying(200) NOT NULL,
    no_telepon character varying(15)
);


ALTER TABLE public.pengepul OWNER TO postgres;

--
-- Name: pengepul_id_pengepul_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.pengepul ALTER COLUMN id_pengepul ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.pengepul_id_pengepul_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: penjualan; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.penjualan (
    id_penjualan integer NOT NULL,
    id_pengepul integer NOT NULL,
    id_petugas integer NOT NULL,
    tgl_penjualan date DEFAULT CURRENT_DATE NOT NULL
);


ALTER TABLE public.penjualan OWNER TO postgres;

--
-- Name: penjualan_id_penjualan_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.penjualan ALTER COLUMN id_penjualan ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.penjualan_id_penjualan_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: petugas; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.petugas (
    id_petugas integer NOT NULL,
    nama character varying(100) NOT NULL,
    username character varying(50) NOT NULL,
    peran character varying(20) DEFAULT 'petugas_timbang'::character varying NOT NULL,
    CONSTRAINT petugas_peran_check CHECK (((peran)::text = ANY ((ARRAY['admin'::character varying, 'petugas_timbang'::character varying, 'bendahara'::character varying])::text[])))
);


ALTER TABLE public.petugas OWNER TO postgres;

--
-- Name: petugas_id_petugas_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.petugas ALTER COLUMN id_petugas ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.petugas_id_petugas_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: rekening_tabungan; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.rekening_tabungan (
    no_rekening character varying(10) NOT NULL,
    id_nasabah integer NOT NULL,
    saldo numeric(14,2) DEFAULT 0 NOT NULL,
    tgl_buka date DEFAULT CURRENT_DATE NOT NULL,
    CONSTRAINT rekening_tabungan_saldo_check CHECK ((saldo >= (0)::numeric))
);


ALTER TABLE public.rekening_tabungan OWNER TO postgres;

--
-- Name: riwayat_harga; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.riwayat_harga (
    id_jenis integer NOT NULL,
    tgl_berlaku date NOT NULL,
    harga_per_kg numeric(10,2) NOT NULL,
    CONSTRAINT riwayat_harga_harga_per_kg_check CHECK ((harga_per_kg > (0)::numeric))
);


ALTER TABLE public.riwayat_harga OWNER TO postgres;

--
-- Name: setoran; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.setoran (
    id_setoran integer NOT NULL,
    id_nasabah integer NOT NULL,
    id_petugas integer NOT NULL,
    tgl_setoran date DEFAULT CURRENT_DATE NOT NULL
);


ALTER TABLE public.setoran OWNER TO postgres;

--
-- Name: setoran_id_setoran_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.setoran ALTER COLUMN id_setoran ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.setoran_id_setoran_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: telepon_nasabah; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.telepon_nasabah (
    id_nasabah integer NOT NULL,
    no_telepon character varying(15) NOT NULL,
    CONSTRAINT telepon_nasabah_no_telepon_check CHECK (((no_telepon)::text ~ '^[0-9]{10,15}$'::text))
);


ALTER TABLE public.telepon_nasabah OWNER TO postgres;

--
-- Name: v_rekap_penjualan; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.v_rekap_penjualan AS
 SELECT p.id_penjualan,
    p.tgl_penjualan,
    g.nama AS nama_pengepul,
    sum(d.berat_kg) AS total_kg,
    sum(round((d.berat_kg * d.harga_jual_per_kg), 2)) AS total_nilai
   FROM ((public.penjualan p
     JOIN public.pengepul g ON ((g.id_pengepul = p.id_pengepul)))
     JOIN public.detail_penjualan d ON ((d.id_penjualan = p.id_penjualan)))
  GROUP BY p.id_penjualan, p.tgl_penjualan, g.nama;


ALTER VIEW public.v_rekap_penjualan OWNER TO postgres;

--
-- Name: v_rekonsiliasi_saldo; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.v_rekonsiliasi_saldo AS
 SELECT r.no_rekening,
    n.nama,
    r.saldo,
    COALESCE(m.masuk, (0)::numeric) AS total_setoran,
    COALESCE(t.keluar, (0)::numeric) AS total_penarikan,
    (r.saldo - (COALESCE(m.masuk, (0)::numeric) - COALESCE(t.keluar, (0)::numeric))) AS selisih
   FROM (((public.rekening_tabungan r
     JOIN public.nasabah n ON ((n.id_nasabah = r.id_nasabah)))
     LEFT JOIN ( SELECT s.id_nasabah,
            sum(round((d.berat_kg * d.harga_per_kg), 2)) AS masuk
           FROM (public.setoran s
             JOIN public.detail_setoran d ON ((d.id_setoran = s.id_setoran)))
          GROUP BY s.id_nasabah) m ON ((m.id_nasabah = r.id_nasabah)))
     LEFT JOIN ( SELECT penarikan.no_rekening,
            sum(penarikan.jumlah) AS keluar
           FROM public.penarikan
          GROUP BY penarikan.no_rekening) t ON (((t.no_rekening)::text = (r.no_rekening)::text)));


ALTER VIEW public.v_rekonsiliasi_saldo OWNER TO postgres;

--
-- Name: v_rincian_setoran; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.v_rincian_setoran AS
 SELECT s.id_setoran,
    s.tgl_setoran,
    n.id_nasabah,
    n.nama AS nama_nasabah,
    j.nama_jenis,
    k.nama_kategori,
    d.berat_kg,
    d.harga_per_kg,
    round((d.berat_kg * d.harga_per_kg), 2) AS subtotal
   FROM ((((public.setoran s
     JOIN public.nasabah n ON ((n.id_nasabah = s.id_nasabah)))
     JOIN public.detail_setoran d ON ((d.id_setoran = s.id_setoran)))
     JOIN public.jenis_sampah j ON ((j.id_jenis = d.id_jenis)))
     JOIN public.kategori_sampah k ON ((k.id_kategori = j.id_kategori)));


ALTER VIEW public.v_rincian_setoran OWNER TO postgres;

--
-- Name: v_saldo_saya; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.v_saldo_saya WITH (security_barrier='true') AS
 SELECT r.no_rekening,
    n.nama,
    r.saldo
   FROM (public.rekening_tabungan r
     JOIN public.nasabah n ON ((n.id_nasabah = r.id_nasabah)))
  WHERE (CURRENT_USER = ('nasabah_'::text || n.id_nasabah));


ALTER VIEW public.v_saldo_saya OWNER TO postgres;

--
-- Name: v_setoran_saya; Type: VIEW; Schema: public; Owner: postgres
--

CREATE VIEW public.v_setoran_saya WITH (security_barrier='true') AS
 SELECT id_setoran,
    tgl_setoran,
    nama_jenis,
    berat_kg,
    harga_per_kg,
    subtotal
   FROM public.v_rincian_setoran
  WHERE (CURRENT_USER = ('nasabah_'::text || id_nasabah));


ALTER VIEW public.v_setoran_saya OWNER TO postgres;

--
-- Data for Name: detail_penjualan; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.detail_penjualan (id_penjualan, id_jenis, berat_kg, harga_jual_per_kg) FROM stdin;
1	1	51.10	4550.00
1	6	19.70	2850.00
1	7	34.50	2350.00
1	14	10.80	10400.00
2	2	36.70	3900.00
2	7	21.80	2350.00
2	9	9.20	15600.00
2	10	38.60	5850.00
3	3	52.20	1300.00
4	2	23.20	3900.00
4	3	7.80	1300.00
4	6	7.90	2850.00
5	4	51.40	3900.00
5	5	48.30	3100.00
6	12	33.40	600.00
7	1	14.90	4100.00
7	3	27.00	1450.00
8	10	9.60	5250.00
9	5	16.70	3100.00
9	6	9.70	3450.00
10	10	11.50	5250.00
11	2	26.50	3500.00
11	4	16.70	3900.00
12	1	7.10	4100.00
13	1	10.10	4100.00
14	1	6.40	4100.00
14	5	39.50	3100.00
14	7	14.50	2600.00
14	9	21.30	14050.00
15	3	12.80	1450.00
15	6	8.10	3450.00
15	7	12.80	2600.00
16	2	14.60	3500.00
16	5	8.30	3400.00
16	14	19.90	12500.00
17	1	22.30	5700.00
17	7	6.80	2600.00
17	10	16.20	6100.00
18	2	9.30	3500.00
19	1	9.60	5700.00
19	3	8.20	1450.00
19	6	8.60	3450.00
19	12	13.80	600.00
20	7	9.70	2600.00
21	10	9.50	6100.00
22	3	15.90	1450.00
22	7	13.00	2600.00
23	5	17.90	3400.00
24	5	14.40	3400.00
\.


--
-- Data for Name: detail_setoran; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.detail_setoran (id_setoran, id_jenis, berat_kg, harga_per_kg) FROM stdin;
1	7	3.80	1800.00
1	12	8.10	500.00
2	7	3.50	1800.00
2	8	7.70	900.00
3	2	10.10	3000.00
4	8	13.90	900.00
5	7	8.40	1800.00
6	3	1.30	1000.00
7	5	2.40	2000.00
8	1	3.40	3500.00
9	4	11.30	2500.00
9	7	9.00	1800.00
10	7	10.50	1800.00
10	15	13.80	5000.00
11	1	9.40	3500.00
11	5	8.40	2000.00
11	12	4.10	500.00
12	4	14.80	2500.00
13	7	5.10	1800.00
14	1	10.10	3500.00
14	6	11.60	2200.00
15	3	5.60	1000.00
15	8	14.80	900.00
16	3	8.00	1000.00
16	13	14.80	300.00
17	2	5.50	3000.00
17	3	15.10	1000.00
18	1	7.20	3500.00
18	4	13.00	2500.00
19	8	6.90	900.00
19	9	15.30	12000.00
19	14	8.00	8000.00
20	5	5.80	2000.00
20	8	5.00	900.00
20	13	11.50	300.00
21	10	3.10	4500.00
21	13	8.60	300.00
22	2	1.40	3000.00
23	5	14.00	2000.00
23	7	3.60	1800.00
23	12	3.10	500.00
24	2	10.10	3000.00
24	3	4.40	1000.00
24	4	10.90	2500.00
25	10	14.20	4500.00
25	12	1.70	500.00
25	14	5.50	8000.00
26	2	14.10	3000.00
27	12	10.40	500.00
28	2	10.70	3000.00
28	6	7.70	2200.00
29	1	10.10	3500.00
29	5	12.60	2000.00
29	8	15.90	900.00
30	1	13.60	3500.00
31	2	9.20	3000.00
31	6	13.60	2200.00
31	10	11.30	4500.00
32	3	15.50	1000.00
32	5	4.20	2000.00
32	10	12.00	4500.00
32	12	7.80	500.00
33	3	15.30	1000.00
33	4	4.10	2500.00
34	5	3.40	2000.00
34	7	13.60	1800.00
34	8	14.90	900.00
35	1	13.00	3150.00
35	3	9.70	1100.00
36	3	13.50	1100.00
36	4	4.40	3000.00
36	12	1.50	450.00
37	10	14.00	4050.00
38	15	14.00	4500.00
39	8	1.70	900.00
39	10	12.80	4050.00
40	2	4.80	2700.00
40	5	15.10	2400.00
40	6	4.90	2650.00
41	2	1.80	2700.00
42	13	8.60	300.00
43	13	12.90	300.00
44	2	13.00	2700.00
45	1	5.10	3150.00
45	4	13.80	3000.00
46	2	7.10	2700.00
46	5	6.70	2400.00
47	1	6.00	3150.00
47	14	3.90	9600.00
48	1	7.80	3150.00
48	8	8.30	900.00
48	13	10.30	300.00
49	5	15.30	2400.00
49	10	9.30	4050.00
49	15	7.50	4500.00
50	5	8.00	2400.00
50	6	8.50	2650.00
51	7	14.50	2000.00
52	5	4.90	2400.00
52	8	9.10	900.00
53	1	5.30	3150.00
54	1	2.80	3150.00
55	9	9.20	10800.00
55	15	12.90	4500.00
56	3	12.20	1100.00
56	5	5.80	2400.00
57	6	4.50	2650.00
57	7	8.50	2000.00
57	9	7.10	10800.00
57	14	14.30	9600.00
58	5	3.70	2600.00
58	7	11.60	2000.00
59	3	7.70	1100.00
60	13	10.10	300.00
61	12	5.80	450.00
62	1	5.30	4400.00
63	1	13.60	4400.00
63	6	2.30	2650.00
64	3	1.80	1100.00
64	5	1.30	2600.00
65	2	12.90	2700.00
65	5	3.30	2600.00
65	6	1.40	2650.00
66	11	1.30	80500.00
66	12	5.40	450.00
67	1	14.10	4400.00
67	2	10.10	2700.00
67	8	3.10	900.00
68	1	1.10	4400.00
68	7	14.50	2000.00
69	3	5.30	1100.00
69	5	3.60	2600.00
69	10	15.00	4700.00
69	15	1.70	4500.00
70	3	12.50	1100.00
70	7	7.20	2000.00
70	9	5.40	15600.00
70	13	14.00	300.00
71	5	8.80	2600.00
71	8	1.90	900.00
72	10	9.90	4700.00
72	12	10.90	450.00
72	15	14.40	4500.00
73	5	15.30	2600.00
73	12	15.90	450.00
74	5	12.10	2600.00
74	6	14.10	2650.00
75	5	11.60	2600.00
75	8	7.00	900.00
76	13	2.60	300.00
77	1	5.80	4400.00
77	5	15.10	2600.00
\.


--
-- Data for Name: jenis_sampah; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.jenis_sampah (id_jenis, id_kategori, nama_jenis, stok_kg) FROM stdin;
1	1	Botol PET	12.20
2	1	Gelas Plastik	0.50
3	1	Plastik Campur	4.00
4	1	Tutup Botol	4.20
5	2	Kardus	36.30
6	2	Kertas HVS	14.60
7	2	Koran	0.70
8	2	Kertas Campur	110.20
9	3	Kaleng Aluminium	6.50
10	3	Besi	16.20
11	3	Tembaga	1.30
12	4	Botol Kaca	27.50
13	4	Beling Campur	93.40
14	5	Kabel Bekas	1.00
15	6	Minyak Jelantah	64.30
\.


--
-- Data for Name: kategori_sampah; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.kategori_sampah (id_kategori, nama_kategori) FROM stdin;
1	Plastik
2	Kertas
3	Logam
4	Kaca
5	Elektronik
6	Minyak Jelantah
\.


--
-- Data for Name: log_harga; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.log_harga (id_log, id_jenis, tgl_berlaku, aksi, harga_lama, harga_baru, diubah_oleh, waktu) FROM stdin;
\.


--
-- Data for Name: nasabah; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.nasabah (id_nasabah, nama, alamat, tgl_daftar) FROM stdin;
1	Siti Aminah	RT 01 RW 01 Desa Berseri	2026-06-02
2	Budi Santoso	RT 02 RW 01 Desa Berseri	2026-06-03
3	Rina Wulandari	RT 03 RW 01 Desa Berseri	2026-06-04
4	Agus Prasetyo	RT 04 RW 01 Desa Berseri	2026-06-05
5	Dewi Lestari	RT 05 RW 01 Desa Berseri	2026-06-06
6	Joko Susilo	RT 01 RW 01 Desa Berseri	2026-06-07
7	Sri Rahayu	RT 02 RW 01 Desa Berseri	2026-06-08
8	Hendra Wijaya	RT 03 RW 01 Desa Berseri	2026-06-09
9	Nur Hidayah	RT 04 RW 01 Desa Berseri	2026-06-10
10	Eko Purnomo	RT 05 RW 01 Desa Berseri	2026-06-11
11	Yuni Astuti	RT 01 RW 02 Desa Berseri	2026-06-12
12	Bambang Sutrisno	RT 02 RW 02 Desa Berseri	2026-06-13
13	Fitri Handayani	RT 03 RW 02 Desa Berseri	2026-06-14
14	Slamet Riyadi	RT 04 RW 02 Desa Berseri	2026-06-15
15	Wahyu Nugroho	RT 05 RW 02 Desa Berseri	2026-06-16
16	Endang Suryani	RT 01 RW 02 Desa Berseri	2026-06-17
17	Dian Permata	RT 02 RW 02 Desa Berseri	2026-06-18
18	Rudi Hartono	RT 03 RW 02 Desa Berseri	2026-06-19
19	Lina Marlina	RT 04 RW 02 Desa Berseri	2026-06-20
20	Tono Suharto	RT 05 RW 02 Desa Berseri	2026-06-21
\.


--
-- Data for Name: penarikan; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.penarikan (id_penarikan, no_rekening, id_petugas, tgl_penarikan, jumlah) FROM stdin;
1	BS-0008	2	2026-08-06	20000.00
2	BS-0012	2	2026-08-21	25000.00
3	BS-0013	2	2026-09-03	60000.00
4	BS-0008	3	2026-09-05	35000.00
5	BS-0007	2	2026-09-11	30000.00
6	BS-0013	3	2026-09-14	40000.00
7	BS-0004	3	2026-09-17	25000.00
8	BS-0011	2	2026-09-17	50000.00
9	BS-0014	3	2026-09-18	25000.00
10	BS-0001	2	2026-09-25	20000.00
11	BS-0017	3	2026-10-07	40000.00
12	BS-0006	3	2026-10-09	25000.00
13	BS-0008	3	2026-10-18	10000.00
14	BS-0016	2	2026-10-28	55000.00
15	BS-0003	2	2026-11-07	30000.00
16	BS-0001	2	2026-11-08	30000.00
17	BS-0015	2	2026-11-15	40000.00
18	BS-0008	2	2026-11-15	40000.00
19	BS-0006	2	2026-11-17	15000.00
20	BS-0017	3	2026-11-27	60000.00
21	BS-0015	3	2026-12-02	25000.00
22	BS-0004	3	2026-12-06	10000.00
23	BS-0004	2	2026-12-11	35000.00
24	BS-0017	3	2026-12-14	45000.00
\.


--
-- Data for Name: pengepul; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.pengepul (id_pengepul, nama, alamat, no_telepon) FROM stdin;
1	UD Maju Plastik	Jalan Contoh No. 1, Kabupaten Grobogan	089900000001
2	CV Kertas Lestari	Jalan Contoh No. 2, Kabupaten Grobogan	089900000002
3	UD Logam Jaya	Jalan Contoh No. 3, Kabupaten Grobogan	089900000003
4	Lapak Barokah	Jalan Contoh No. 4, Kabupaten Grobogan	089900000004
5	UD Sumber Rejeki	Jalan Contoh No. 5, Kabupaten Grobogan	089900000005
6	CV Daur Mandiri	Jalan Contoh No. 6, Kabupaten Grobogan	089900000006
7	Lapak Pak Min	Jalan Contoh No. 7, Kabupaten Grobogan	089900000007
8	UD Kaca Bening	Jalan Contoh No. 8, Kabupaten Grobogan	089900000008
9	CV Hijau Abadi	Jalan Contoh No. 9, Kabupaten Grobogan	089900000009
10	Lapak Sejahtera	Jalan Contoh No. 10, Kabupaten Grobogan	089900000010
11	UD Rongsok Makmur	Jalan Contoh No. 11, Kabupaten Grobogan	089900000011
12	CV Resik Bumi	Jalan Contoh No. 12, Kabupaten Grobogan	089900000012
13	Lapak Bu Tini	Jalan Contoh No. 13, Kabupaten Grobogan	089900000013
14	UD Mitra Daur	Jalan Contoh No. 14, Kabupaten Grobogan	089900000014
15	CV Elektronik Ulang	Jalan Contoh No. 15, Kabupaten Grobogan	089900000015
\.


--
-- Data for Name: penjualan; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.penjualan (id_penjualan, id_pengepul, id_petugas, tgl_penjualan) FROM stdin;
1	4	2	2026-08-10
2	3	3	2026-08-21
3	2	3	2026-08-22
4	4	3	2026-08-25
5	1	3	2026-09-01
6	1	3	2026-09-02
7	11	3	2026-09-06
8	3	3	2026-09-14
9	2	3	2026-09-20
10	3	2	2026-09-21
11	6	3	2026-10-05
12	11	2	2026-10-15
13	4	3	2026-10-18
14	3	3	2026-10-31
15	11	2	2026-11-03
16	9	2	2026-11-18
17	6	2	2026-11-19
18	1	3	2026-11-19
19	2	2	2026-11-22
20	1	3	2026-11-24
21	2	2	2026-11-26
22	2	2	2026-11-30
23	3	3	2026-12-10
24	4	2	2026-12-11
\.


--
-- Data for Name: petugas; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.petugas (id_petugas, nama, username, peran) FROM stdin;
1	Ahmad Fauzi	ahmad01	admin
2	Maya Sari	maya02	bendahara
3	Rizky Ramadhan	rizky03	bendahara
4	Indah Puspita	indah04	petugas_timbang
5	Teguh Wibowo	teguh05	petugas_timbang
6	Putri Ayu	putri06	petugas_timbang
7	Arif Budiman	arif07	petugas_timbang
8	Ratna Dewi	ratna08	petugas_timbang
9	Doni Saputra	doni09	petugas_timbang
10	Sari Melati	sari10	petugas_timbang
11	Galih Pratama	galih11	petugas_timbang
12	Wulan Sari	wulan12	petugas_timbang
13	Imam Syafii	imam13	petugas_timbang
14	Nina Kartika	nina14	petugas_timbang
15	Bayu Setiawan	bayu15	petugas_timbang
\.


--
-- Data for Name: rekening_tabungan; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.rekening_tabungan (no_rekening, id_nasabah, saldo, tgl_buka) FROM stdin;
BS-0001	1	290545.00	2026-06-02
BS-0002	2	219115.00	2026-06-03
BS-0003	3	439135.00	2026-06-04
BS-0004	4	60820.00	2026-06-05
BS-0005	5	130540.00	2026-06-06
BS-0006	6	108580.00	2026-06-07
BS-0007	7	63475.00	2026-06-08
BS-0008	8	6860.00	2026-06-09
BS-0009	9	122775.00	2026-06-10
BS-0010	10	185340.00	2026-06-11
BS-0011	11	15810.00	2026-06-12
BS-0012	12	76950.00	2026-06-13
BS-0013	13	114375.00	2026-06-14
BS-0014	14	386220.00	2026-06-15
BS-0015	15	6480.00	2026-06-16
BS-0016	16	400860.00	2026-06-17
BS-0017	17	262585.00	2026-06-18
BS-0018	18	0.00	2026-06-19
BS-0019	19	0.00	2026-06-20
BS-0020	20	0.00	2026-06-21
\.


--
-- Data for Name: riwayat_harga; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.riwayat_harga (id_jenis, tgl_berlaku, harga_per_kg) FROM stdin;
1	2026-06-01	3500.00
1	2026-09-01	3150.00
1	2026-11-01	4400.00
2	2026-06-01	3000.00
2	2026-09-01	2700.00
3	2026-06-01	1000.00
3	2026-09-01	1100.00
4	2026-06-01	2500.00
4	2026-09-01	3000.00
5	2026-06-01	2000.00
5	2026-09-01	2400.00
5	2026-11-01	2600.00
6	2026-06-01	2200.00
6	2026-09-01	2650.00
7	2026-06-01	1800.00
7	2026-09-01	2000.00
8	2026-06-01	900.00
9	2026-06-01	12000.00
9	2026-09-01	10800.00
9	2026-11-01	15600.00
10	2026-06-01	4500.00
10	2026-09-01	4050.00
10	2026-11-01	4700.00
11	2026-06-01	70000.00
11	2026-09-01	80500.00
12	2026-06-01	500.00
12	2026-09-01	450.00
13	2026-06-01	300.00
14	2026-06-01	8000.00
14	2026-09-01	9600.00
15	2026-06-01	5000.00
15	2026-09-01	4500.00
\.


--
-- Data for Name: setoran; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.setoran (id_setoran, id_nasabah, id_petugas, tgl_setoran) FROM stdin;
1	1	4	2026-07-03
2	3	12	2026-07-03
3	2	5	2026-07-04
4	13	15	2026-07-04
5	3	9	2026-07-05
6	4	9	2026-07-06
7	1	10	2026-07-07
8	5	5	2026-07-07
9	10	14	2026-07-07
10	6	13	2026-07-08
11	7	14	2026-07-09
12	8	8	2026-07-10
13	9	9	2026-07-11
14	10	13	2026-07-12
15	2	10	2026-07-13
16	11	4	2026-07-13
17	12	11	2026-07-14
18	13	4	2026-07-15
19	14	4	2026-07-16
20	15	9	2026-07-17
21	16	6	2026-07-17
22	16	9	2026-07-18
23	13	12	2026-07-19
24	17	6	2026-07-19
25	3	7	2026-07-23
26	1	9	2026-07-24
27	17	14	2026-07-27
28	16	8	2026-07-30
29	8	13	2026-07-31
30	2	9	2026-08-01
31	16	8	2026-08-04
32	4	11	2026-08-07
33	6	9	2026-08-09
34	4	8	2026-08-10
35	5	5	2026-09-05
36	17	9	2026-09-05
37	10	13	2026-09-12
38	2	14	2026-09-13
39	11	5	2026-09-16
40	1	15	2026-09-19
41	16	15	2026-09-19
42	3	10	2026-09-28
43	16	7	2026-10-01
44	12	14	2026-10-02
45	16	4	2026-10-03
46	12	7	2026-10-05
47	3	14	2026-10-11
48	6	6	2026-10-17
49	13	6	2026-10-19
50	7	14	2026-10-20
51	16	4	2026-10-20
52	1	11	2026-10-21
53	2	6	2026-10-24
54	5	12	2026-10-26
55	14	15	2026-10-29
56	15	15	2026-10-29
57	17	5	2026-10-31
58	9	9	2026-11-02
59	5	10	2026-11-03
60	4	15	2026-11-05
61	5	15	2026-11-07
62	10	14	2026-11-07
63	16	11	2026-11-09
64	2	12	2026-11-11
65	5	6	2026-11-17
66	1	13	2026-11-18
67	3	11	2026-11-18
68	9	11	2026-11-21
69	1	9	2026-11-25
70	16	6	2026-11-28
71	15	13	2026-12-01
72	3	12	2026-12-04
73	9	12	2026-12-10
74	17	7	2026-12-11
75	2	10	2026-12-13
76	2	9	2026-12-13
77	3	9	2026-12-13
\.


--
-- Data for Name: telepon_nasabah; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.telepon_nasabah (id_nasabah, no_telepon) FROM stdin;
1	080000000001
2	080000000002
3	080000000003
4	080000000004
5	080000000005
6	080000000006
7	080000000007
8	080000000008
9	080000000009
10	080000000010
11	080000000011
12	080000000012
13	080000000013
14	080000000014
15	080000000015
16	080000000016
17	080000000017
18	080000000018
19	080000000019
20	080000000020
1	080000010001
4	080000010004
9	080000010009
13	080000010013
\.


--
-- Name: jenis_sampah_id_jenis_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.jenis_sampah_id_jenis_seq', 15, true);


--
-- Name: kategori_sampah_id_kategori_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.kategori_sampah_id_kategori_seq', 6, true);


--
-- Name: log_harga_id_log_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.log_harga_id_log_seq', 1, false);


--
-- Name: nasabah_id_nasabah_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.nasabah_id_nasabah_seq', 20, true);


--
-- Name: penarikan_id_penarikan_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.penarikan_id_penarikan_seq', 24, true);


--
-- Name: pengepul_id_pengepul_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.pengepul_id_pengepul_seq', 15, true);


--
-- Name: penjualan_id_penjualan_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.penjualan_id_penjualan_seq', 24, true);


--
-- Name: petugas_id_petugas_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.petugas_id_petugas_seq', 15, true);


--
-- Name: setoran_id_setoran_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.setoran_id_setoran_seq', 77, true);


--
-- Name: detail_penjualan detail_penjualan_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.detail_penjualan
    ADD CONSTRAINT detail_penjualan_pkey PRIMARY KEY (id_penjualan, id_jenis);


--
-- Name: detail_setoran detail_setoran_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.detail_setoran
    ADD CONSTRAINT detail_setoran_pkey PRIMARY KEY (id_setoran, id_jenis);


--
-- Name: jenis_sampah jenis_sampah_nama_jenis_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.jenis_sampah
    ADD CONSTRAINT jenis_sampah_nama_jenis_key UNIQUE (nama_jenis);


--
-- Name: jenis_sampah jenis_sampah_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.jenis_sampah
    ADD CONSTRAINT jenis_sampah_pkey PRIMARY KEY (id_jenis);


--
-- Name: kategori_sampah kategori_sampah_nama_kategori_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.kategori_sampah
    ADD CONSTRAINT kategori_sampah_nama_kategori_key UNIQUE (nama_kategori);


--
-- Name: kategori_sampah kategori_sampah_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.kategori_sampah
    ADD CONSTRAINT kategori_sampah_pkey PRIMARY KEY (id_kategori);


--
-- Name: log_harga log_harga_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.log_harga
    ADD CONSTRAINT log_harga_pkey PRIMARY KEY (id_log);


--
-- Name: nasabah nasabah_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.nasabah
    ADD CONSTRAINT nasabah_pkey PRIMARY KEY (id_nasabah);


--
-- Name: penarikan penarikan_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.penarikan
    ADD CONSTRAINT penarikan_pkey PRIMARY KEY (id_penarikan);


--
-- Name: pengepul pengepul_no_telepon_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.pengepul
    ADD CONSTRAINT pengepul_no_telepon_key UNIQUE (no_telepon);


--
-- Name: pengepul pengepul_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.pengepul
    ADD CONSTRAINT pengepul_pkey PRIMARY KEY (id_pengepul);


--
-- Name: penjualan penjualan_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.penjualan
    ADD CONSTRAINT penjualan_pkey PRIMARY KEY (id_penjualan);


--
-- Name: petugas petugas_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.petugas
    ADD CONSTRAINT petugas_pkey PRIMARY KEY (id_petugas);


--
-- Name: petugas petugas_username_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.petugas
    ADD CONSTRAINT petugas_username_key UNIQUE (username);


--
-- Name: rekening_tabungan rekening_tabungan_id_nasabah_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.rekening_tabungan
    ADD CONSTRAINT rekening_tabungan_id_nasabah_key UNIQUE (id_nasabah);


--
-- Name: rekening_tabungan rekening_tabungan_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.rekening_tabungan
    ADD CONSTRAINT rekening_tabungan_pkey PRIMARY KEY (no_rekening);


--
-- Name: riwayat_harga riwayat_harga_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.riwayat_harga
    ADD CONSTRAINT riwayat_harga_pkey PRIMARY KEY (id_jenis, tgl_berlaku);


--
-- Name: setoran setoran_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.setoran
    ADD CONSTRAINT setoran_pkey PRIMARY KEY (id_setoran);


--
-- Name: telepon_nasabah telepon_nasabah_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.telepon_nasabah
    ADD CONSTRAINT telepon_nasabah_pkey PRIMARY KEY (id_nasabah, no_telepon);


--
-- Name: idx_setoran_nasabah_tgl; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_setoran_nasabah_tgl ON public.setoran USING btree (id_nasabah, tgl_setoran DESC);


--
-- Name: idx_setoran_tgl; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_setoran_tgl ON public.setoran USING btree (tgl_setoran);


--
-- Name: detail_setoran trg_isi_harga; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER trg_isi_harga BEFORE INSERT ON public.detail_setoran FOR EACH ROW EXECUTE FUNCTION public.tf_isi_harga();


--
-- Name: riwayat_harga trg_log_harga; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER trg_log_harga AFTER INSERT OR DELETE OR UPDATE ON public.riwayat_harga FOR EACH ROW EXECUTE FUNCTION public.tf_log_harga();


--
-- Name: detail_penjualan trg_penjualan_stok; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER trg_penjualan_stok AFTER INSERT OR DELETE OR UPDATE ON public.detail_penjualan FOR EACH ROW EXECUTE FUNCTION public.tf_penjualan_stok();


--
-- Name: detail_setoran trg_setoran_saldo_stok; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER trg_setoran_saldo_stok AFTER INSERT OR DELETE OR UPDATE ON public.detail_setoran FOR EACH ROW EXECUTE FUNCTION public.tf_setoran_saldo_stok();


--
-- Name: detail_penjualan detail_penjualan_id_jenis_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.detail_penjualan
    ADD CONSTRAINT detail_penjualan_id_jenis_fkey FOREIGN KEY (id_jenis) REFERENCES public.jenis_sampah(id_jenis);


--
-- Name: detail_penjualan detail_penjualan_id_penjualan_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.detail_penjualan
    ADD CONSTRAINT detail_penjualan_id_penjualan_fkey FOREIGN KEY (id_penjualan) REFERENCES public.penjualan(id_penjualan);


--
-- Name: detail_setoran detail_setoran_id_jenis_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.detail_setoran
    ADD CONSTRAINT detail_setoran_id_jenis_fkey FOREIGN KEY (id_jenis) REFERENCES public.jenis_sampah(id_jenis);


--
-- Name: detail_setoran detail_setoran_id_setoran_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.detail_setoran
    ADD CONSTRAINT detail_setoran_id_setoran_fkey FOREIGN KEY (id_setoran) REFERENCES public.setoran(id_setoran);


--
-- Name: jenis_sampah jenis_sampah_id_kategori_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.jenis_sampah
    ADD CONSTRAINT jenis_sampah_id_kategori_fkey FOREIGN KEY (id_kategori) REFERENCES public.kategori_sampah(id_kategori);


--
-- Name: penarikan penarikan_id_petugas_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.penarikan
    ADD CONSTRAINT penarikan_id_petugas_fkey FOREIGN KEY (id_petugas) REFERENCES public.petugas(id_petugas);


--
-- Name: penarikan penarikan_no_rekening_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.penarikan
    ADD CONSTRAINT penarikan_no_rekening_fkey FOREIGN KEY (no_rekening) REFERENCES public.rekening_tabungan(no_rekening);


--
-- Name: penjualan penjualan_id_pengepul_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.penjualan
    ADD CONSTRAINT penjualan_id_pengepul_fkey FOREIGN KEY (id_pengepul) REFERENCES public.pengepul(id_pengepul);


--
-- Name: penjualan penjualan_id_petugas_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.penjualan
    ADD CONSTRAINT penjualan_id_petugas_fkey FOREIGN KEY (id_petugas) REFERENCES public.petugas(id_petugas);


--
-- Name: rekening_tabungan rekening_tabungan_id_nasabah_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.rekening_tabungan
    ADD CONSTRAINT rekening_tabungan_id_nasabah_fkey FOREIGN KEY (id_nasabah) REFERENCES public.nasabah(id_nasabah);


--
-- Name: riwayat_harga riwayat_harga_id_jenis_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.riwayat_harga
    ADD CONSTRAINT riwayat_harga_id_jenis_fkey FOREIGN KEY (id_jenis) REFERENCES public.jenis_sampah(id_jenis);


--
-- Name: setoran setoran_id_nasabah_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.setoran
    ADD CONSTRAINT setoran_id_nasabah_fkey FOREIGN KEY (id_nasabah) REFERENCES public.nasabah(id_nasabah);


--
-- Name: setoran setoran_id_petugas_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.setoran
    ADD CONSTRAINT setoran_id_petugas_fkey FOREIGN KEY (id_petugas) REFERENCES public.petugas(id_petugas);


--
-- Name: telepon_nasabah telepon_nasabah_id_nasabah_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.telepon_nasabah
    ADD CONSTRAINT telepon_nasabah_id_nasabah_fkey FOREIGN KEY (id_nasabah) REFERENCES public.nasabah(id_nasabah) ON DELETE CASCADE;


--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: pg_database_owner
--

REVOKE USAGE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO bs_admin;
GRANT USAGE ON SCHEMA public TO bs_petugas;
GRANT USAGE ON SCHEMA public TO bs_bendahara;
GRANT USAGE ON SCHEMA public TO bs_nasabah;


--
-- Name: FUNCTION fn_harga_berlaku(p_id_jenis integer, p_tanggal date); Type: ACL; Schema: public; Owner: postgres
--

REVOKE ALL ON FUNCTION public.fn_harga_berlaku(p_id_jenis integer, p_tanggal date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.fn_harga_berlaku(p_id_jenis integer, p_tanggal date) TO bs_admin;
GRANT ALL ON FUNCTION public.fn_harga_berlaku(p_id_jenis integer, p_tanggal date) TO bs_petugas;


--
-- Name: PROCEDURE sp_daftar_nasabah(IN p_nama character varying, IN p_alamat character varying, IN p_telepon character varying[], INOUT p_no_rekening character varying); Type: ACL; Schema: public; Owner: postgres
--

REVOKE ALL ON PROCEDURE public.sp_daftar_nasabah(IN p_nama character varying, IN p_alamat character varying, IN p_telepon character varying[], INOUT p_no_rekening character varying) FROM PUBLIC;
GRANT ALL ON PROCEDURE public.sp_daftar_nasabah(IN p_nama character varying, IN p_alamat character varying, IN p_telepon character varying[], INOUT p_no_rekening character varying) TO bs_admin;
GRANT ALL ON PROCEDURE public.sp_daftar_nasabah(IN p_nama character varying, IN p_alamat character varying, IN p_telepon character varying[], INOUT p_no_rekening character varying) TO bs_petugas;


--
-- Name: PROCEDURE sp_penarikan_saldo(IN p_no_rekening character varying, IN p_id_petugas integer, IN p_jumlah numeric); Type: ACL; Schema: public; Owner: postgres
--

REVOKE ALL ON PROCEDURE public.sp_penarikan_saldo(IN p_no_rekening character varying, IN p_id_petugas integer, IN p_jumlah numeric) FROM PUBLIC;
GRANT ALL ON PROCEDURE public.sp_penarikan_saldo(IN p_no_rekening character varying, IN p_id_petugas integer, IN p_jumlah numeric) TO bs_admin;
GRANT ALL ON PROCEDURE public.sp_penarikan_saldo(IN p_no_rekening character varying, IN p_id_petugas integer, IN p_jumlah numeric) TO bs_bendahara;


--
-- Name: FUNCTION tf_isi_harga(); Type: ACL; Schema: public; Owner: postgres
--

REVOKE ALL ON FUNCTION public.tf_isi_harga() FROM PUBLIC;
GRANT ALL ON FUNCTION public.tf_isi_harga() TO bs_admin;


--
-- Name: FUNCTION tf_log_harga(); Type: ACL; Schema: public; Owner: postgres
--

REVOKE ALL ON FUNCTION public.tf_log_harga() FROM PUBLIC;
GRANT ALL ON FUNCTION public.tf_log_harga() TO bs_admin;


--
-- Name: FUNCTION tf_penjualan_stok(); Type: ACL; Schema: public; Owner: postgres
--

REVOKE ALL ON FUNCTION public.tf_penjualan_stok() FROM PUBLIC;
GRANT ALL ON FUNCTION public.tf_penjualan_stok() TO bs_admin;


--
-- Name: FUNCTION tf_setoran_saldo_stok(); Type: ACL; Schema: public; Owner: postgres
--

REVOKE ALL ON FUNCTION public.tf_setoran_saldo_stok() FROM PUBLIC;
GRANT ALL ON FUNCTION public.tf_setoran_saldo_stok() TO bs_admin;


--
-- Name: TABLE detail_penjualan; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.detail_penjualan TO bs_admin;
GRANT SELECT,INSERT,UPDATE ON TABLE public.detail_penjualan TO bs_bendahara;


--
-- Name: TABLE detail_setoran; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.detail_setoran TO bs_admin;
GRANT SELECT,INSERT ON TABLE public.detail_setoran TO bs_petugas;


--
-- Name: COLUMN detail_setoran.berat_kg; Type: ACL; Schema: public; Owner: postgres
--

GRANT UPDATE(berat_kg) ON TABLE public.detail_setoran TO bs_petugas;


--
-- Name: TABLE jenis_sampah; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.jenis_sampah TO bs_admin;
GRANT SELECT ON TABLE public.jenis_sampah TO bs_petugas;
GRANT SELECT ON TABLE public.jenis_sampah TO bs_bendahara;


--
-- Name: TABLE kategori_sampah; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.kategori_sampah TO bs_admin;
GRANT SELECT ON TABLE public.kategori_sampah TO bs_petugas;
GRANT SELECT ON TABLE public.kategori_sampah TO bs_bendahara;


--
-- Name: TABLE log_harga; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE public.log_harga TO bs_admin;


--
-- Name: TABLE nasabah; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.nasabah TO bs_admin;
GRANT SELECT ON TABLE public.nasabah TO bs_petugas;
GRANT SELECT ON TABLE public.nasabah TO bs_bendahara;


--
-- Name: TABLE penarikan; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.penarikan TO bs_admin;
GRANT SELECT ON TABLE public.penarikan TO bs_bendahara;


--
-- Name: TABLE pengepul; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.pengepul TO bs_admin;
GRANT SELECT ON TABLE public.pengepul TO bs_bendahara;


--
-- Name: TABLE penjualan; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.penjualan TO bs_admin;
GRANT SELECT,INSERT,UPDATE ON TABLE public.penjualan TO bs_bendahara;


--
-- Name: TABLE petugas; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.petugas TO bs_admin;
GRANT SELECT ON TABLE public.petugas TO bs_petugas;
GRANT SELECT ON TABLE public.petugas TO bs_bendahara;


--
-- Name: TABLE rekening_tabungan; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.rekening_tabungan TO bs_admin;
GRANT SELECT ON TABLE public.rekening_tabungan TO bs_bendahara;


--
-- Name: TABLE riwayat_harga; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.riwayat_harga TO bs_admin;
GRANT SELECT ON TABLE public.riwayat_harga TO bs_petugas;


--
-- Name: TABLE setoran; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.setoran TO bs_admin;
GRANT SELECT,INSERT ON TABLE public.setoran TO bs_petugas;


--
-- Name: TABLE telepon_nasabah; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.telepon_nasabah TO bs_admin;
GRANT SELECT ON TABLE public.telepon_nasabah TO bs_petugas;


--
-- Name: TABLE v_rekap_penjualan; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.v_rekap_penjualan TO bs_admin;
GRANT SELECT ON TABLE public.v_rekap_penjualan TO bs_bendahara;


--
-- Name: TABLE v_rekonsiliasi_saldo; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.v_rekonsiliasi_saldo TO bs_admin;
GRANT SELECT ON TABLE public.v_rekonsiliasi_saldo TO bs_bendahara;


--
-- Name: TABLE v_rincian_setoran; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.v_rincian_setoran TO bs_admin;
GRANT SELECT ON TABLE public.v_rincian_setoran TO bs_petugas;


--
-- Name: TABLE v_saldo_saya; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.v_saldo_saya TO bs_admin;
GRANT SELECT ON TABLE public.v_saldo_saya TO bs_nasabah;


--
-- Name: TABLE v_setoran_saya; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.v_setoran_saya TO bs_admin;
GRANT SELECT ON TABLE public.v_setoran_saya TO bs_nasabah;


--
-- PostgreSQL database dump complete
--

\unrestrict fQGMil94Igj732gnghOXQHaK3sEZ1hQ1EHBs03UN6hntIuTYUbDviwsmboIdIZN

