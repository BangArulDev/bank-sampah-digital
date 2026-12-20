import html, json
from xml.sax.saxutils import quoteattr as q
W=200
# nama: (x, y, lemah, atribut); awalan: # kunci, ~ kunci parsial, {} multivalued, / turunan
E={
'NASABAH':(40,40,0,['#id_nasabah','nama','alamat','{no_telepon}','tgl_daftar']),
'SETORAN':(365,40,0,['#id_setoran','tgl_setoran','/total_nilai']),
'DETAIL_SETORAN':(690,40,1,['berat_kg','harga_per_kg','/subtotal']),
'JENIS_SAMPAH':(690,275,0,['#id_jenis','nama_jenis','stok_kg']),
'KATEGORI_SAMPAH':(690,745,0,['#id_kategori','nama_kategori']),
'REKENING_TABUNGAN':(40,275,0,['#no_rekening','saldo','tgl_buka']),
'PETUGAS':(365,275,0,['#id_petugas','nama','username','peran']),
'RIWAYAT_HARGA':(690,980,1,['~tgl_berlaku','harga_per_kg']),
'PENARIKAN':(40,510,0,['#id_penarikan','tgl_penarikan','jumlah']),
'PENJUALAN':(365,510,0,['#id_penjualan','tgl_penjualan','/total_nilai']),
'DETAIL_PENJUALAN':(690,510,1,['berat_kg','harga_jual_per_kg','/subtotal']),
'PENGEPUL':(365,745,0,['#id_pengepul','nama','alamat','no_telepon']),
}
H=148
M1,OM,ZM='ERmandOne','ERoneToMany','ERzeroToMany'
# asal, tujuan, label, ujung asal, ujung tujuan, exit, entry, titik belok
R=[
('NASABAH','REKENING_TABUNGAN','memiliki',M1,M1,(.5,1),(.5,0),[]),
('NASABAH','SETORAN','melakukan',M1,ZM,(1,.5),(0,.5),[]),
('PETUGAS','SETORAN','mencatat',M1,ZM,(.5,0),(.5,1),[]),
('SETORAN','DETAIL_SETORAN','terdiri dari',M1,OM,(1,.5),(0,.5),[]),
('JENIS_SAMPAH','DETAIL_SETORAN','disetor',M1,ZM,(.5,0),(.5,1),[]),
('KATEGORI_SAMPAH','JENIS_SAMPAH','mencakup',M1,ZM,(1,.5),(1,.7),[(925,745+H*.5),(925,275+H*.7)]),
('JENIS_SAMPAH','RIWAYAT_HARGA','memiliki harga',M1,OM,(1,.3),(1,.5),[(985,275+H*.3),(985,980+H*.5)]),
('REKENING_TABUNGAN','PENARIKAN','ditarik melalui',M1,ZM,(.5,1),(.5,0),[]),
('PETUGAS','PENARIKAN','memproses',M1,ZM,(0,.5),(1,.5),[(302,275+H*.5),(302,510+H*.5)]),
('PETUGAS','PENJUALAN','memproses',M1,ZM,(.5,1),(.5,0),[]),
('PENGEPUL','PENJUALAN','membeli melalui',M1,ZM,(.5,0),(.5,1),[]),
('PENJUALAN','DETAIL_PENJUALAN','terdiri dari',M1,OM,(1,.5),(0,.5),[]),
('JENIS_SAMPAH','DETAIL_PENJUALAN','dijual',M1,ZM,(.5,1),(.5,0),[]),
]
def attr(a):
    if a[0]=='#': return f'<u><b>{a[1:]}</b></u>'
    if a[0]=='~': return f'<span style="border-bottom:1px dashed #000">{a[1:]}</span>'
    return f'<i>{a}</i>' if a[0]=='/' else a
c=[]
def v(i,label,style,x,y,w,h):
    c.append(f'<mxCell id={q(i)} value={q(label)} style={q(style)} vertex="1" parent="1"><mxGeometry x="{x}" y="{y}" width="{w}" height="{h}" as="geometry"/></mxCell>')
for n,(x,y,weak,a) in E.items():
    lab=f'<div style="text-align:center;width:182px"><b>{n}</b></div><hr size="1">'+'<br>'.join(map(attr,a))
    fill='#FFF2CC' if weak else '#E2F0D9'
    v(n,lab,f'shape=ext;double={weak};html=1;whiteSpace=wrap;align=left;verticalAlign=top;spacing=8;fontSize=15;fillColor={fill};strokeColor=#333333;fontColor=#000000;',x,y,W,H)
for k,(a,b,l,s,t,ex,en,p) in enumerate(R):
    st=f'edgeStyle=none;rounded=0;html=1;fontSize=13;labelBackgroundColor=#FFFFFF;strokeColor=#333333;fontColor=#000000;startArrow={s};endArrow={t};startFill=0;endFill=0;startSize=13;endSize=13;exitX={ex[0]};exitY={ex[1]};entryX={en[0]};entryY={en[1]};exitPerimeter=0;entryPerimeter=0;'
    pts='<Array as="points">'+''.join(f'<mxPoint x="{x}" y="{y}"/>' for x,y in p)+'</Array>' if p else ''
    c.append(f'<mxCell id="r{k+1}" value={q(l)} style={q(st)} edge="1" parent="1" source="{a}" target="{b}"><mxGeometry relative="1" as="geometry">{pts}</mxGeometry></mxCell>')
leg=('<b>Keterangan (notasi Crow\'s Foot)</b><br><u><b>atribut</b></u> : kunci utama<br>'
 '<span style="border-bottom:1px dashed #000">atribut</span> : kunci parsial entitas lemah<br>'
 '{atribut} : multivalued<br><i>/atribut</i> : turunan (dihitung)<br>Kotak kuning bergaris ganda : entitas lemah<br>'
 'DETAIL_SETORAN : penjabaran M:N SETORAN–JENIS_SAMPAH<br>DETAIL_PENJUALAN : penjabaran M:N PENJUALAN–JENIS_SAMPAH')
v('legenda',leg,'html=1;whiteSpace=wrap;align=left;verticalAlign=top;spacing=10;fontSize=14;fillColor=#FFFFFF;strokeColor=#999999;fontColor=#000000;',40,960,525,165)
xml='<mxfile host="app.diagrams.net"><diagram id="erd" name="ERD Awal"><mxGraphModel dx="1600" dy="1100" grid="1" gridSize="10" page="1" pageWidth="1654" pageHeight="1169" background="#FFFFFF"><root><mxCell id="0"/><mxCell id="1" parent="0"/>'+''.join(c)+'</root></mxGraphModel></diagram></mxfile>'
open('erd/ERD_BankSampah.drawio','w',encoding='utf-8').write(xml)
cfg=html.escape(json.dumps({'xml':xml,'toolbar':None,'nav':False,'resize':False,'border':20}))
open('erd/_render.html','w',encoding='utf-8').write(f'<!doctype html><meta charset=utf-8><body style="margin:0;background:#fff"><div class="mxgraph" style="width:1100px" data-mxgraph="{cfg}"></div><script src="https://viewer.diagrams.net/js/viewer-static.min.js"></script>')
