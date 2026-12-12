# Review ShellCheck - Kelompok 3

## 1. Informasi Review

- Reviewer: Anggota 6 (Alva)
- Tool: ShellCheck 0.11.0
- Review awal: 10 Desember 2026
- Review ulang: 11 Desember 2026
- Commit awal: cb83836
- Commit terbaru: bb0d7f8

## 2. Cakupan Review

- bootstrap/ (Anggota 1)
- backup/ (Anggota 4)
- hardening/ (Anggota 5)

## 3. Hasil Pemeriksaan

| Indikator | Awal | Terbaru |
|---|---|---|
| Total script | 15 | 15 |
| Script tanpa temuan | 12 | 12 |
| Script dengan temuan | 3 | 3 |
| Temuan severity info | 4 | 4 |
| Temuan severity warning | 0 | 0 |
| Temuan severity error | 0 | 0 |

Tidak terdapat tool error pada review terbaru.

## 4. Temuan dan Rekomendasi

### SC2012 - pull-ke3.sh

Lokasi: baris 12.

Penggunaan ls untuk memilih checksum terbaru
kurang robust terhadap nama file tertentu.

Rekomendasi: gunakan mekanisme pemilihan file
yang lebih aman dan konsisten.

### SC2024 - restore-live.sh

Lokasi: baris 14.

Redirection dilakukan oleh shell pengguna,
bukan oleh user postgres.

Berdasarkan komentar script, penggunaan stdin
merupakan keputusan yang disengaja.

Rekomendasi: konfirmasi izin baca grants.sql
dan dokumentasikan alasan penggunaan stdin.

### SC2012 - restore-test.sh

Lokasi: baris 5 dan 6.

Pemilihan dump dan checksum dilakukan secara
terpisah berdasarkan waktu modifikasi.

Terdapat potensi ketidaksesuaian pasangan file,
terutama jika dump lama diberikan sebagai argumen.

Rekomendasi: pilih checksum berdasarkan timestamp
file dump yang digunakan.

## 5. Review Perubahan Anggota 5

Script hardening/ufw-sandbox.sh telah diperbarui
pada origin/main.

Hasil ShellCheck terbaru: PASS.

Seluruh lima script hardening lolos tanpa temuan.

## 6. Tindak Lanjut

Temuan pada script backup memerlukan koordinasi
dengan Anggota 4.

Anggota 6 tidak mengubah script anggota lain
tanpa koordinasi.

Status penyelesaian temuan: telah ditindaklanjuti oleh Anggota 4.

## 7. Evidence

- monitoring/evidence/shellcheck-initial.txt
- monitoring/evidence/shellcheck-final.txt

## 8. Kesimpulan

Sebanyak 12 dari 15 script lolos ShellCheck
tanpa temuan.

Pada pengujian sebelumnya ditemukan empat temuan
severity info pada tiga script backup.

ShellCheck merupakan analisis statis dan tidak
menjamin seluruh logika script bebas kesalahan.

Review telah dilakukan oleh Anggota 6.
Anggota 4 telah mengonfirmasi tindak lanjut temuan.
Hasil pengujian ulang belum diverifikasi secara independen oleh A6.
