"""Median 7 kali EXPLAIN ANALYZE sebelum dan sesudah indeks (setelah uji_kinerja.sql dijalankan)."""
import json,statistics as st,psycopg
c=psycopg.connect(dbname='bank_sampah_kinerja',autocommit=True)
Q={'P1':'SELECT id_setoran, tgl_setoran FROM setoran WHERE id_nasabah = 1234 ORDER BY tgl_setoran DESC',
'P2':"SELECT SUM(d.berat_kg) FROM setoran s JOIN detail_setoran d ON d.id_setoran = s.id_setoran WHERE s.tgl_setoran BETWEEN DATE '2026-03-01' AND DATE '2026-03-07'",
'P3':"SELECT s.id_setoran, s.id_nasabah, d.id_jenis, d.berat_kg FROM setoran s JOIN detail_setoran d ON d.id_setoran = s.id_setoran WHERE s.tgl_setoran = DATE '2026-03-05'"}
def ukur():
    o={}
    for k,q in Q.items():
        c.execute(q);t=[];b=0
        for _ in range(7):
            p=c.execute('EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) '+q).fetchone()[0][0];t.append(p['Execution Time']);b=p['Plan']['Shared Hit Blocks']+p['Plan']['Shared Read Blocks']
        o[k]=dict(median_ms=round(st.median(t),3),min=min(t),maks=max(t),blok=b)
    return o
D=['CREATE INDEX idx_setoran_nasabah_tgl ON setoran (id_nasabah, tgl_setoran DESC)','CREATE INDEX idx_setoran_tgl ON setoran (tgl_setoran)']
c.execute('DROP INDEX idx_setoran_nasabah_tgl, idx_setoran_tgl'); r={}
def semua(n):
    r[n]=ukur()
    c.execute('SET max_parallel_workers_per_gather=0');r[n+'_tanpa_paralel']=ukur();c.execute('RESET max_parallel_workers_per_gather')
semua('sebelum')
for d in D: c.execute(d)
c.execute('ANALYZE setoran'); semua('sesudah')
c.execute('SET random_page_cost=1.1');r['sesudah_rpc_1_1']=ukur()
json.dump(r,open('proyek/alat/hasil_kinerja.json','w'),indent=1);print(json.dumps(r))
