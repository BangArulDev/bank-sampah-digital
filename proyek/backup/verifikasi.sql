-- Jumlah baris dan sidik MD5 isi tiap tabel; hasil asal dan hasil restore harus sama
SELECT c.relname AS tabel,
       (xpath('/row/n/text()', x))[1]::TEXT::INT AS baris,
       (xpath('/row/h/text()', x))[1]::TEXT AS md5_isi
FROM pg_class c
CROSS JOIN LATERAL query_to_xml(format(
  'SELECT COUNT(*) AS n, MD5(COALESCE(STRING_AGG(t::TEXT, ''|'' ORDER BY t::TEXT), '''')) AS h FROM %I t',
  c.relname), FALSE, TRUE, '') AS x
WHERE c.relkind = 'r' AND c.relnamespace = 'public'::regnamespace
ORDER BY c.relname;
