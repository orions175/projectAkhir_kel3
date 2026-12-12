# Pengujian Alert Monitoring - Kelompok 3

## 1. Informasi Pengujian

- Penanggung jawab: Anggota 6 (Alva)
- Server monitoring: srv3-ops
- IP ZeroTier: 10.202.210.13
- Tanggal: 11 Desember 2026

## 2. Hasil Pengujian

| Alert | Metode | Hasil |
|---|---|---|
| InstanceDown | Gangguan koneksi target aktual | PASS |
| BackupStale | Backup aktual melebihi 26 jam | PASS |
| ServiceFailed | Transient systemd service gagal | PASS |
| CPUHigh | Synthetic metrics CPU 95% | PASS |
| MemoryHigh | Synthetic metrics RAM 95% | PASS |
| DiskUsageHigh | Synthetic metrics disk 85% | PASS |
| BackupMetricMissing | Synthetic exporter tanpa metrik backup | PASS |

Seluruh alert berhasil mencapai status firing
pada Prometheus dan diterima oleh Alertmanager.

## 3. Synthetic Live Testing

Pengujian menggunakan Python HTTP Server pada
127.0.0.1:19100 sebagai exporter sementara.

Target diberi hostname a6-synthetic-test.

Threshold dan durasi alert asli tidak diubah.

| Alert | Pending WIB | Firing WIB | Durasi |
|---|---|---|---|
| BackupMetricMissing | 21:02:17 | 21:07:17 | 5 menit |
| DiskUsageHigh | 21:02:18 | 21:07:18 | 5 menit |
| MemoryHigh | 21:02:18 | 21:07:18 | 5 menit |
| CPUHigh | 21:02:33 | 21:12:33 | 10 menit |

## 4. Cleanup

- Konfigurasi asli Prometheus berhasil dikembalikan.
- Tujuh alert rules tetap valid.
- Target synthetic berhasil dihapus.
- Synthetic exporter berhasil dihentikan.
- Port 19100 tidak lagi digunakan.
- Seluruh alert synthetic telah resolved.
- Empat service monitoring srv3 aktif.
- Tidak terdapat failed systemd unit pada srv3.

## 5. Temuan Operasional

Pada pemeriksaan cleanup, srv2-app mengalami
scrape timeout.

Alert InstanceDown berhasil firing dan diterima
Alertmanager pada pukul 21:33:18 WIB.

Gangguan tersebut bukan alert synthetic.
Penyebab gangguan masih perlu dikonfirmasi.

## 6. Evidence

- monitoring/evidence/alert-servicefailed.txt
- monitoring/evidence/alert-unit-tests.txt
- monitoring/evidence/backup-missing-unit-test.txt
- monitoring/evidence/alert-live-synthetic-pending.txt
- monitoring/evidence/alert-live-synthetic.txt
- monitoring/evidence/alert-live-cleanup.txt

## 7. Keterbatasan

Synthetic testing membuktikan fungsi evaluasi
alert dan pengiriman alert ke Alertmanager.

Pengujian tidak membuktikan ketahanan server
terhadap penggunaan resource fisik yang tinggi.

Histori metrik synthetic masih tersimpan sesuai
retensi Prometheus.

Notifikasi eksternal seperti email atau Telegram
tidak termasuk dalam pengujian ini.

## 8. Kesimpulan

Ketujuh alert berhasil diuji melalui alur
monitoring live sesuai kondisi yang dirancang.

Konfigurasi monitoring telah dikembalikan
setelah pengujian synthetic selesai.

## 9. Pemeriksaan Pemulihan srv2-app

Pemeriksaan lanjutan menunjukkan:

- Ping berhasil 4/4 dengan packet loss 0%.
- Latency rata-rata 51,704 ms.
- Port Node Exporter 9100 dapat diakses.
- HTTP response 200 OK.
- Waktu respons exporter 0,622 detik.
- ZeroTier berstatus OK PRIVATE.

Konektivitas kembali normal saat diperiksa.
Penyebab utama gangguan sebelumnya belum
dapat dipastikan.
