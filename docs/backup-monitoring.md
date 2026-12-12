# Backup dan Restore Monitoring - Kelompok 3

## 1. Informasi Pengujian

- Penanggung jawab monitoring: Anggota 6 (Alva)
- Koordinasi backup: Anggota 4 (Rio)
- Server: srv3-ops
- IP ZeroTier: 10.202.210.13
- Tanggal pengujian: 11 Desember 2026

## 2. Mekanisme Backup

Backup menggunakan script Anggota 4:

- Script: /usr/local/sbin/backup.sh
- Konfigurasi: /etc/proyek-backup.conf
- Service: backup.service
- Timer: backup.timer
- Jadwal: setiap hari pukul 02.00 WIB
- Randomized delay: maksimal 300 detik
- Retensi lokal: 14 hari
- Permission arsip: 600

Backup menggunakan tar, SHA256, dan rsync.

## 3. Cakupan Backup Monitoring

Konfigurasi PATHS diperluas dengan persetujuan
Anggota 4 untuk mencakup:

- /etc/prometheus
- /etc/grafana/grafana.ini
- /etc/grafana/ldap.toml
- /etc/grafana/provisioning
- /etc/default/prometheus
- /etc/default/prometheus-alertmanager
- /etc/default/prometheus-node-exporter
- /home/alva-ops/projectAkhir_kel3/monitoring/dashboards

Konfigurasi sebelumnya dicadangkan pada:

/etc/proyek-backup.conf.before-a6

## 4. Lokasi Penyimpanan

Backup utama:

/var/backups/proyek/

Salinan kedua:

/srv/backup/srv3/

Kedua lokasi berada pada filesystem yang sama:

/dev/mapper/ubuntu--vg-ubuntu--lv

Salinan kedua belum memberikan perlindungan
terhadap kehilangan atau kerusakan seluruh VM.

Salinan off-host melalui pull-ke3.sh merupakan
tanggung jawab Anggota 4 dan belum diverifikasi
oleh Anggota 6.

## 5. Hasil Backup

Arsip pengujian:

srv3-files-20261211-202746.tgz

- Ukuran sebelum perluasan: 3,5 KB
- Ukuran setelah perluasan: 74 KB
- Status backup.service: SUCCESS
- Checksum backup utama: OK
- Checksum salinan kedua: OK

## 6. Monitoring Backup

Metrik:

backup_last_success_timestamp_seconds

Metrik diperbarui hanya setelah seluruh proses
backup berhasil.

Alert BackupStale menggunakan ambang batas
umur backup lebih dari 26 jam.

Ketiga server telah menyediakan metrik backup.

Alert BackupMetricMissing telah ditambahkan untuk
mendeteksi target UP tanpa metrik backup selama 5 menit.

BackupMetricMissing berhasil melewati unit test,
synthetic live testing, dan diterima Alertmanager.

Backup ulang telah dilakukan dan rule ketujuh
tersimpan dalam arsip terbaru. Lihat bagian 11.

## 7. Pengujian Restore

Pengujian dilakukan pada 11 Desember 2026
pukul 20.32 WIB menggunakan salinan kedua.

Arsip diekstrak ke direktori sementara tanpa
menimpa konfigurasi aktif.

| Pemeriksaan | Hasil |
|---|---|
| Ekstraksi arsip | Berhasil |
| Perbandingan file utama | 9/9 identik |
| Validasi alert rules | 6/6 valid |
| Validasi Alertmanager | SUCCESS |
| Validasi dashboard JSON | Valid |
| Prometheus | Active |
| Alertmanager | Active |
| Node Exporter | Active |
| Grafana | Active |
| Failed systemd services | 0 |

## 8. Evidence

monitoring/evidence/backup-restore-test.txt

## 9. Keterbatasan

- Database aktif Grafana belum dicadangkan.
- Histori metrik Prometheus belum dicadangkan.
- Pada pengujian awal, salinan off-host belum diverifikasi. Verifikasi selanjutnya dikonfirmasi oleh A4.
- Pengujian restore terbatas pada file konfigurasi.
- Pengujian disaster recovery penuh belum dilakukan.

## 10. Kesimpulan

Backup konfigurasi monitoring berhasil diperluas
dan diverifikasi menggunakan checksum SHA256.

Pengujian restore membuktikan bahwa file utama
dapat dipulihkan dari salinan kedua tanpa
mengganggu layanan monitoring yang sedang aktif.

## 11. Backup dan Restore Konfigurasi Terbaru

Backup ulang dilakukan pada 11 Desember 2026
pukul 22.02.54 WIB setelah penambahan alert
BackupMetricMissing dan cleanup synthetic testing.

Arsip:

srv3-files-20261211-220254.tgz

Checksum:

srv3-20261211-220254.sha256

### Hasil Pengujian

| Pemeriksaan | Hasil |
|---|---|
| Backup service | SUCCESS |
| Ukuran arsip | 74 KB |
| Ukuran hasil ekstraksi | 1004 KB |
| SHA256 backup utama | OK |
| SHA256 salinan kedua | OK |
| Perbandingan kedua arsip | Identik |
| Perbandingan konfigurasi | 10/10 MATCH |
| Validasi alert rules | 7/7 valid |
| Validasi Alertmanager | SUCCESS |
| Validasi dashboard JSON | VALID |
| Service monitoring aktif | 4/4 |
| Failed systemd units | 0 |

Arsip terbaru mencakup infra.yml dan
backup-missing.yml.

Pengujian restore dilakukan menggunakan salinan
kedua tanpa menimpa konfigurasi aktif.

Evidence:

monitoring/evidence/backup-restore-final.txt

### Kesimpulan Akhir

Backup konfigurasi monitoring terbaru berhasil
dibuat dan diverifikasi.

Seluruh sepuluh file konfigurasi yang diuji
identik dengan konfigurasi aktif.

Backup utama dan salinan kedua masih berada
pada filesystem yang sama.

Verifikasi salinan backup off-host telah dilakukan
dan dikonfirmasi oleh Anggota 4.

## Status Final Backup Off-Host

Tanggal pembaruan: 12 Desember 2026.

- Backup konfigurasi monitoring telah berhasil dibuat.
- Pengujian checksum dan restore konfigurasi oleh A6 berhasil.
- Verifikasi backup off-host telah dikonfirmasi oleh A4.
- Bukti pengujian off-host dikelola oleh Anggota 4.

Anggota 6 tidak melakukan pengujian ulang off-host
secara independen.
