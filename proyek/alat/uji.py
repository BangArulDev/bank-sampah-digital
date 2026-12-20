"""Pengujian otomatis. Membutuhkan paket psycopg dan server PostgreSQL uji (variabel PGHOST, PGPORT, PGUSER)."""
import json,threading,time,psycopg
H=[]
def con(user='postgres',db='bank_sampah_uji',auto=True): return psycopg.connect(dbname=db,user=user,autocommit=auto)
a=con()
def satu(sql,c=a):
    r=c.execute(sql); return r.fetchone()[0] if r.description else None
def gagal(sql,c=a):
    try: c.execute(sql)
    except psycopg.Error as e: return f'{e.sqlstate}: {e.diag.message_primary}'
    return 'TIDAK DITOLAK'
def uji(k,objek,harap,aktual,ok): H.append(dict(kode=k,objek=objek,harap=harap,aktual=str(aktual),lulus=bool(ok))); print('LULUS' if ok else 'GAGAL',k,objek,'|',aktual)
def tolak(k,objek,sql,kode,c=a): m=gagal(sql,c); uji(k,objek,'Ditolak',m,m.startswith(kode))
saldo=lambda r:satu(f"SELECT saldo FROM rekening_tabungan WHERE no_rekening='{r}'")
stok=lambda j:satu(f"SELECT stok_kg FROM jenis_sampah WHERE id_jenis={j}")
tolak('U01','FK nasabah pada setoran','INSERT INTO setoran(id_nasabah,id_petugas) VALUES (999,4)','23503')
tolak('U02','UNIQUE satu rekening per nasabah',"INSERT INTO rekening_tabungan(no_rekening,id_nasabah) VALUES ('BS-9999',1)",'23505')
tolak('U03','CHECK berat 0 kg','INSERT INTO detail_setoran(id_setoran,id_jenis,berat_kg) VALUES (1,11,0)','23514')
s0,k0=saldo('BS-0004'),stok(1)
i=satu("INSERT INTO setoran(id_nasabah,id_petugas,tgl_setoran) VALUES (4,4,'2026-08-15') RETURNING id_setoran")
h=satu(f'INSERT INTO detail_setoran VALUES ({i},1,2,1) RETURNING harga_per_kg')
uji('U04','Harga sesuai tanggal setoran','3500.00 walaupun diisi 1',h,h==3500)
d=(saldo('BS-0004')-s0,stok(1)-k0); uji('U05','Trigger saldo dan stok (INSERT)','Saldo +7000, stok +2',d,d==(7000,2))
a.execute(f'UPDATE detail_setoran SET berat_kg=3 WHERE id_setoran={i}'); d=(saldo('BS-0004')-s0,stok(1)-k0)
uji('U06','Trigger saat koreksi berat (UPDATE)','Saldo +10500, stok +3',d,d==(10500,3))
a.execute(f'DELETE FROM detail_setoran WHERE id_setoran={i}'); d=(saldo('BS-0004')-s0,stok(1)-k0)
uji('U07','Trigger saat penghapusan (DELETE)','Kembali ke nilai awal',d,d==(0,0))
p=satu('INSERT INTO penjualan(id_pengepul,id_petugas) VALUES (1,2) RETURNING id_penjualan')
tolak('U08','Penjualan melebihi stok',f'INSERT INTO detail_penjualan VALUES ({p},1,99999,5000)','P0001')
a.execute("UPDATE riwayat_harga SET harga_per_kg=harga_per_kg+100 WHERE id_jenis=12 AND tgl_berlaku='2026-06-01'")
r=a.execute('SELECT aksi,harga_lama,harga_baru FROM log_harga ORDER BY id_log DESC LIMIT 1').fetchone()
uji('U09','Trigger audit harga','UPDATE, 500 menjadi 600',r,r==('UPDATE',500,600))
r=a.execute("CALL sp_daftar_nasabah('Nasabah Uji','Desa Berseri',ARRAY['080000009999','080000009999'])").fetchone()[0]
uji('U10','sp_daftar_nasabah','Rekening baru, saldo 0',(r,saldo(r)),saldo(r)==0)
W=lambda r,j,p=2:f"CALL sp_penarikan_saldo('{r}',{p},{j})"
s=saldo('BS-0001')
tolak('U11','Penarikan menyisakan Rp4.999',W('BS-0001',s-4999),'P0001')
a.execute(W('BS-0001',s-5000)); uji('U12','Penarikan menyisakan tepat Rp5.000','Diterima, saldo 5000',saldo('BS-0001'),saldo('BS-0001')==5000)
tolak('U13','Jumlah penarikan negatif',W('BS-0002',-1000),'P0001')
tolak('U14','Penarikan oleh petugas timbang',W('BS-0002',1000,4),'P0001')
pt,bd,ns,ad=con('indah04'),con('maya02'),con('nasabah_1'),con('ahmad01')
tolak('U15','Petugas memanggil procedure penarikan',W('BS-0002',1000),'42501',pt)
tolak('U16','Petugas mengubah harga pada detail setoran','UPDATE detail_setoran SET harga_per_kg=1 WHERE id_setoran=1','42501',pt)
x0=saldo('BS-0005'); i=satu('INSERT INTO setoran(id_nasabah,id_petugas) VALUES (5,4) RETURNING id_setoran',pt); pt.execute(f'INSERT INTO detail_setoran(id_setoran,id_jenis,berat_kg) VALUES ({i},5,1)')
uji('U17','Petugas mencatat setoran','Diterima, saldo +2600',saldo('BS-0005')-x0,saldo('BS-0005')-x0==2600)
tolak('U18','Bendahara menulis langsung ke penarikan',"INSERT INTO penarikan(no_rekening,id_petugas,jumlah) VALUES ('BS-0002',2,1000)",'42501',bd)
x0=saldo('BS-0002'); bd.execute(W('BS-0002',10000)); uji('U19','Bendahara memproses penarikan','Diterima, saldo -10000',saldo('BS-0002')-x0,saldo('BS-0002')-x0==-10000)
tolak('U20','Nasabah membaca tabel rekening','SELECT * FROM rekening_tabungan','42501',ns)
r=ns.execute('SELECT no_rekening FROM v_saldo_saya').fetchall(); uji('U21','Nasabah membaca view miliknya','Hanya BS-0001',r,r==[('BS-0001',)])
tolak('U22','Admin menghapus log audit','DELETE FROM log_harga','42501',ad)
# --- konkurensi dengan dua koneksi sungguhan
def tunggu(pid):
    for _ in range(500):
        if satu(f'SELECT cardinality(pg_blocking_pids({pid}))'): return True
        time.sleep(.01)
    return False
K={}
A,B=con(auto=False),con(auto=False); R='BS-0003'
K['t3_awal']=x=satu(f"SELECT saldo FROM rekening_tabungan WHERE no_rekening='{R}'",A); y=satu(f"SELECT saldo FROM rekening_tabungan WHERE no_rekening='{R}'",B)
A.execute(f"UPDATE rekening_tabungan SET saldo={x-50000} WHERE no_rekening='{R}'");A.commit()
B.execute(f"UPDATE rekening_tabungan SET saldo={y-30000} WHERE no_rekening='{R}'");B.commit()
K['t3_akhir']=saldo(R); uji('U23','Lost update tanpa penguncian','Anomali muncul: hanya -30000',K['t3_akhir']-x,K['t3_akhir']-x==-30000)
a.execute(f"UPDATE rekening_tabungan SET saldo={x} WHERE no_rekening='{R}'")
A.execute(W(R,50000)); e=[]
th=threading.Thread(target=lambda:(B.execute(W(R,30000)),B.commit())); th.start(); m=tunggu(B.info.backend_pid); A.commit(); th.join()
K['t4_awal'],K['t4_akhir'],K['t4_menunggu']=x,saldo(R),m; uji('U24','Penarikan bersamaan dengan FOR UPDATE','Sesi B menunggu, total -80000',(m,K['t4_akhir']-x),m and K['t4_akhir']-x==-80000)
S=lambda c,j:c.execute(f'UPDATE jenis_sampah SET stok_kg=stok_kg WHERE id_jenis={j}')
S(A,1);S(B,5); hasil={}
def jalan(n,c,j):
    try: S(c,j);c.commit();hasil[n]='COMMIT'
    except psycopg.Error as z: hasil[n]=f'{z.sqlstate}: {z.diag.message_primary}';c.rollback()
t1=threading.Thread(target=jalan,args=('A',A,5));t1.start();tunggu(A.info.backend_pid);jalan('B',B,1);t1.join()
K['t5']=hasil; uji('U25','Deadlock dua sesi','Satu sesi dibatalkan 40P01, satu COMMIT',hasil,sorted(v[:5] for v in hasil.values())==['40P01','COMMI'])
r=satu('SELECT COUNT(*) FROM v_rekonsiliasi_saldo WHERE selisih<>0'); uji('U26','Rekonsiliasi saldo setelah seluruh uji','0 rekening berselisih',r,r==0)
json.dump(dict(uji=H,konkurensi=K),open('proyek/alat/hasil_uji.json','w',encoding='utf-8'),default=str,indent=1,ensure_ascii=False)
print(sum(h['lulus'] for h in H),'dari',len(H),'lulus')
