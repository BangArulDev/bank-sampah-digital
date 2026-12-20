// bank_sampah.mongodb.js : koleksi MongoDB Bank Sampah Digital
// Jalankan: mongosh "mongodb://localhost:27017/bank_sampah_uji" bank_sampah.mongodb.js
// PERHATIAN: dua koleksi di bawah dihapus lalu dibuat ulang; pakai basis data khusus uji.
db.log_timbangan.drop();
db.kegiatan_edukasi.drop();

const judul = (t) => print("\n=== " + t + " ===");
const t = (s) => new Date(s + "Z");

// CREATE. Bentuk dokumen sengaja berbeda-beda sesuai kebutuhan lapangan.
judul("CREATE");
const hasilLog = db.log_timbangan.insertMany([
  { id_setoran: 66, id_petugas: 13, waktu: t("2026-11-18T08:10:00"), alat: "TMB-01", id_jenis: 12, berat_kg: 5.4, foto: ["s66-a.jpg", "s66-b.jpg"] },
  { id_setoran: 66, id_petugas: 13, waktu: t("2026-11-18T08:12:00"), alat: "TMB-01", id_jenis: 11, berat_kg: 1.3, catatan: "Kabel sudah dikupas" },
  { id_setoran: 69, id_petugas: 9, waktu: t("2026-11-25T09:01:00"), alat: "TMB-02", id_jenis: 10, berat_kg: 15.0, percobaan: [14.9, 15.1, 15.0] },
  { id_setoran: 69, id_petugas: 9, waktu: t("2026-11-25T09:05:00"), alat: "TMB-02", id_jenis: 3, berat_kg: 5.3, galat: { kode: "E02", pesan: "Angka tidak stabil" } },
  { id_setoran: 70, id_petugas: 6, waktu: t("2026-11-28T10:20:00"), alat: "TMB-01", id_jenis: 3, berat_kg: 12.5 },
  { id_setoran: 71, id_petugas: 13, waktu: t("2026-12-01T08:45:00"), alat: "TMB-02", id_jenis: 5, berat_kg: 8.8, foto: ["s71-a.jpg"], galat: { kode: "E02", pesan: "Angka tidak stabil" } }
]);
const hasilKegiatan = db.kegiatan_edukasi.insertMany([
  { judul: "Pilah Sampah dari Rumah", tanggal: t("2026-08-09T09:00:00"), lokasi: "Balai Desa", peserta: 35, topik: ["pemilahan", "plastik"], materi: [{ nama: "Slide pemilahan", format: "pdf" }] },
  { judul: "Kelas Kompos", tanggal: t("2026-09-13T09:00:00"), lokasi: "Kebun Warga", peserta: 22, topik: ["organik"], alat_dibawa: ["ember", "sekop"] },
  { judul: "Bank Sampah Masuk Sekolah", tanggal: t("2026-10-21T08:00:00"), lokasi: "SD Contoh", peserta: 60, topik: ["pemilahan", "tabungan"], umpan_balik: [{ nilai: 5, komentar: "Seru" }, { nilai: 4 }] }
]);
printjson({ log: Object.keys(hasilLog.insertedIds).length, kegiatan: Object.keys(hasilKegiatan.insertedIds).length });
db.log_timbangan.createIndex({ id_setoran: 1, waktu: 1 });

// READ
judul("READ: penimbangan yang memiliki galat alat");
printjson(db.log_timbangan.find({ galat: { $exists: true } }, { _id: 0, id_setoran: 1, alat: 1, "galat.kode": 1 }).sort({ waktu: 1 }).toArray());

// UPDATE
judul("UPDATE: menambahkan umpan balik kegiatan");
const u = db.kegiatan_edukasi.updateOne({ judul: "Kelas Kompos" }, { $push: { umpan_balik: { nilai: 5, komentar: "Mudah dipraktikkan" } } });
printjson({ cocok: u.matchedCount, diubah: u.modifiedCount });

// DELETE
judul("DELETE: menghapus satu log uji");
const h = db.log_timbangan.deleteOne({ id_setoran: 70, alat: "TMB-01" });
printjson({ dihapus: h.deletedCount });

// AGGREGATION
judul("AGGREGATION: ringkasan tiap timbangan");
printjson(db.log_timbangan.aggregate([
  { $group: { _id: "$alat", penimbangan: { $sum: 1 }, total_kg: { $sum: "$berat_kg" },
              galat: { $sum: { $cond: [{ $ifNull: ["$galat", false] }, 1, 0] } } } },
  { $project: { _id: 0, alat: "$_id", penimbangan: 1, total_kg: { $round: ["$total_kg", 1] }, galat: 1 } },
  { $sort: { alat: 1 } }
]).toArray());
