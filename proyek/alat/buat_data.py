"""Membuat sql/data.sql berisi data fiktif yang konsisten (hasilnya selalu sama karena seed tetap)."""
import random
from datetime import date, timedelta
from decimal import Decimal as D
R=random.Random(2026)
nas=['Siti Aminah','Budi Santoso','Rina Wulandari','Agus Prasetyo','Dewi Lestari','Joko Susilo','Sri Rahayu','Hendra Wijaya','Nur Hidayah','Eko Purnomo','Yuni Astuti','Bambang Sutrisno','Fitri Handayani','Slamet Riyadi','Wahyu Nugroho','Endang Suryani','Dian Permata','Rudi Hartono','Lina Marlina','Tono Suharto']
pet=['Ahmad Fauzi','Maya Sari','Rizky Ramadhan','Indah Puspita','Teguh Wibowo','Putri Ayu','Arif Budiman','Ratna Dewi','Doni Saputra','Sari Melati','Galih Pratama','Wulan Sari','Imam Syafii','Nina Kartika','Bayu Setiawan']
peran=['admin','bendahara','bendahara']+['petugas_timbang']*12
kat=['Plastik','Kertas','Logam','Kaca','Elektronik','Minyak Jelantah']
jen=[('Botol PET',1,3500),('Gelas Plastik',1,3000),('Plastik Campur',1,1000),('Tutup Botol',1,2500),('Kardus',2,2000),('Kertas HVS',2,2200),('Koran',2,1800),('Kertas Campur',2,900),('Kaleng Aluminium',3,12000),('Besi',3,4500),('Tembaga',3,70000),('Botol Kaca',4,500),('Beling Campur',4,300),('Kabel Bekas',5,8000),('Minyak Jelantah',6,5000)]
pgp=['UD Maju Plastik','CV Kertas Lestari','UD Logam Jaya','Lapak Barokah','UD Sumber Rejeki','CV Daur Mandiri','Lapak Pak Min','UD Kaca Bening','CV Hijau Abadi','Lapak Sejahtera','UD Rongsok Makmur','CV Resik Bumi','Lapak Bu Tini','UD Mitra Daur','CV Elektronik Ulang']
q=lambda s:"'"+str(s).replace("'","''")+"'"
out=['-- 2. data.sql : data uji FIKTIF, dibuat oleh alat/buat_data.py','BEGIN;','']
def ins(t,cols,rows):
    out.append(f'INSERT INTO {t} ({", ".join(cols)}) VALUES\n  '+',\n  '.join('('+', '.join(str(v) if isinstance(v,(int,D)) else q(v) for v in r)+')' for r in rows)+';\n')
ins('nasabah',['id_nasabah','nama','alamat','tgl_daftar'],[(i,n,f'RT {(i-1)%5+1:02} RW {(i-1)//10+1:02} Desa Berseri',date(2026,6,1)+timedelta(i)) for i,n in enumerate(nas,1)])
ins('telepon_nasabah',['id_nasabah','no_telepon'],[(i,f'08000000{i:04}') for i in range(1,21)]+[(i,f'08000001{i:04}') for i in(1,4,9,13)])
ins('petugas',['id_petugas','nama','username','peran'],[(i,n,n.split()[0].lower()+f'{i:02}',peran[i-1]) for i,n in enumerate(pet,1)])
ins('kategori_sampah',['id_kategori','nama_kategori'],list(enumerate(kat,1)))
harga={}
for i,(n,k,h) in enumerate(jen,1):
    harga[i]=[(date(2026,6,1),D(h))]
    if i not in(8,13): harga[i].append((date(2026,9,1),D(round(h*R.choice([.9,1.1,1.15,1.2])/50)*50)))
    if i in(1,5,9,10): harga[i].append((date(2026,11,1),D(round(h*R.choice([1.05,1.25,1.3])/50)*50)))
def hb(j,t): return [h for d,h in harga[j] if d<=t][-1]
ev=[]
for k in range(60):
    # nasabah 18, 19, 20 belum pernah menyetor; nasabah 1-5 lebih aktif
    n=R.choice([1,2,3,4,5]) if R.random()<.45 else R.randint(1,17)
    ev.append((date(2026,7,1)+timedelta(R.randint(0,165)),0,n))
ev=[e for e in ev]+[(date(2026,7,2)+timedelta(n),0,n) for n in range(1,18)]
ev+=[(date(2026,8,1)+timedelta(R.randint(0,135)),1,0) for _ in range(24)]
ev+=[(date(2026,8,10)+timedelta(R.randint(0,125)),2,0) for _ in range(34)]
ev.sort()
saldo={i:D(0) for i in range(1,21)};stok={i:D(0) for i in range(1,16)}
S=[];DS=[];T=[];J=[];DJ=[]
wt=[10,7,8,4,10,6,5,6,5,6,.6,5,3,2.5,4]
for t,a,n in ev:
    if a==0:
        S.append((len(S)+1,n,R.randint(4,15),t)); js=set()
        while len(js)<R.randint(1,4): js.add(R.choices(range(1,16),wt)[0])
        for j in sorted(js):
            b=D(R.randint(3,20) if j==11 else R.randint(10,160))/10
            h=hb(j,t);DS.append((len(S),j,b,h));saldo[n]+=b*h;stok[j]+=b
    elif a==1:
        c=[i for i in saldo if saldo[i]>=25000]
        if c:
            i=R.choice(c);x=min(D(R.randint(2,12)*5000),(saldo[i]-5000)//5000*5000)
            if x>0: T.append((len(T)+1,f'BS-{i:04}',R.choice([2,3]),t,x));saldo[i]-=x
    else:
        c=[j for j in stok if stok[j]>=8 and j not in(13,15,8)] # tiga jenis belum pernah dijual
        if c:
            J.append((len(J)+1,R.choice([1,1,1,2,2,3,3,3,4,5,6,9,11]),R.choice([2,3]),t))
            for j in sorted(R.sample(c,min(len(c),R.randint(1,4)))):
                b=(stok[j]*D(R.choice(['0.6','0.8','0.95']))).quantize(D('0.1'));h=(hb(j,t)*D('1.3')/50).quantize(D(1))*50
                DJ.append((len(J),j,b,h));stok[j]-=b
ins('jenis_sampah',['id_jenis','id_kategori','nama_jenis'],[(i,k,n) for i,(n,k,h) in enumerate(jen,1)])
ins('riwayat_harga',['id_jenis','tgl_berlaku','harga_per_kg'],[(j,d,h) for j in harga for d,h in harga[j]])
ins('rekening_tabungan',['no_rekening','id_nasabah','tgl_buka'],[(f'BS-{i:04}',i,date(2026,6,1)+timedelta(i)) for i in range(1,21)])
ins('setoran',['id_setoran','id_nasabah','id_petugas','tgl_setoran'],S)
ins('detail_setoran',['id_setoran','id_jenis','berat_kg','harga_per_kg'],DS)
ins('penarikan',['id_penarikan','no_rekening','id_petugas','tgl_penarikan','jumlah'],T)
ins('pengepul',['id_pengepul','nama','alamat','no_telepon'],[(i,n,f'Jalan Contoh No. {i}, Kabupaten Grobogan',f'08990000{i:04}') for i,n in enumerate(pgp,1)])
ins('penjualan',['id_penjualan','id_pengepul','id_petugas','tgl_penjualan'],J)
ins('detail_penjualan',['id_penjualan','id_jenis','berat_kg','harga_jual_per_kg'],DJ)
out.append('''-- Data historis dimuat sebelum trigger dibuat, jadi saldo dan stok awal dihitung di sini.
UPDATE rekening_tabungan r SET saldo =
  COALESCE((SELECT SUM(ROUND(d.berat_kg * d.harga_per_kg, 2)) FROM setoran s
            JOIN detail_setoran d USING (id_setoran) WHERE s.id_nasabah = r.id_nasabah), 0)
  - COALESCE((SELECT SUM(p.jumlah) FROM penarikan p WHERE p.no_rekening = r.no_rekening), 0);

UPDATE jenis_sampah j SET stok_kg =
  COALESCE((SELECT SUM(berat_kg) FROM detail_setoran d WHERE d.id_jenis = j.id_jenis), 0)
  - COALESCE((SELECT SUM(berat_kg) FROM detail_penjualan d WHERE d.id_jenis = j.id_jenis), 0);

-- Lanjutkan nomor otomatis setelah ID yang dimuat manual
''')
for t,c in [('nasabah','id_nasabah'),('petugas','id_petugas'),('kategori_sampah','id_kategori'),('jenis_sampah','id_jenis'),('setoran','id_setoran'),('penarikan','id_penarikan'),('pengepul','id_pengepul'),('penjualan','id_penjualan')]:
    out.append(f"SELECT setval(pg_get_serial_sequence('{t}', '{c}'), (SELECT MAX({c}) FROM {t}));")
out+=['','COMMIT;','ANALYZE;']
open('proyek/sql/data.sql','w',encoding='utf-8',newline='\n').write('\n'.join(out)+'\n')
print(len(S),'setoran',len(DS),'detail',len(T),'penarikan',len(J),'penjualan',len(DJ),'detail jual')
