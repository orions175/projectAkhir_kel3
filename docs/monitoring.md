
# Monitoring dan Automasi Infrastruktur Kelompok 3

## 1. Penanggung Jawab

- Anggota: Anggota 6 (Alva)
- Server: srv3-ops
- IP ZeroTier: 10.202.210.13
- Buddy: Anggota 4 (Rio)

## 2. Tujuan

Membangun sistem monitoring terpusat untuk memantau
ketersediaan server, penggunaan CPU, RAM, disk, status
layanan systemd, serta keberhasilan backup.

Automasi konfigurasi dilakukan menggunakan Ansible
untuk menjaga konsistensi konfigurasi antarserver.

## 3. Infrastruktur Monitoring

| Server | IP ZeroTier | Peran |
|---|---|---|
| srv1-infra | 10.202.210.11 | DNS dan NFS |
| srv2-app | 10.202.210.12 | Web dan database |
| srv3-ops | 10.202.210.13 | Monitoring dan automasi |

## 4. Komponen Monitoring

| Komponen | Versi | Port |
|---|---|---|
| Prometheus | 2.53.5 | 9090 |
| Alertmanager | 0.28.1 | 9093 |
| Node Exporter | 1.10.2 | 9100 |
| Grafana | 13.3.2 | 3000 |
| Ansible Core | 2.20.1 | SSH 22 |
| ShellCheck | 0.11.0 | - |

Prometheus dan Alertmanager hanya mendengarkan pada
alamat localhost. Grafana mendengarkan pada IP
ZeroTier srv3-ops.

Node Exporter terpasang pada ketiga server.

## 5. Arsitektur Monitoring

Prometheus mengambil metrik dari Node Exporter pada
srv1-infra, srv2-app, dan srv3-ops melalui scraping.

Prometheus mengumpulkan metrik setiap 15 detik.
Grafana menggunakan Prometheus sebagai data source
untuk visualisasi.

Prometheus mengevaluasi alert rules dan meneruskan
alert yang firing kepada Alertmanager.

## 6. Dashboard Grafana

- URL: http://10.202.210.13:3000
- Dashboard: Kel03 - Node Exporter Full
- Dashboard ID: rYdddlPWk
- Jumlah panel: 124
- Jumlah variabel: 4
- Format export: Grafana Dashboard Schema V2

File dashboard:
monitoring/dashboards/node-exporter-full.json

Export dan validasi metadata berhasil.
Pengujian import ulang belum dilakukan.

## 7. Alert Rules

| Alert | Kondisi | Durasi | Severity |
|---|---|---|---|
| InstanceDown | Target tidak dapat diakses | 2 menit | Critical |
| DiskUsageHigh | Disk > 80% | 5 menit | Warning |
| CPUHigh | CPU > 90% | 10 menit | Warning |
| MemoryHigh | RAM > 90% | 5 menit | Warning |
| ServiceFailed | Systemd service failed | 1 menit | Critical |
| BackupStale | Backup terakhir > 26 jam | Tanpa delay | Critical |
| BackupMetricMissing | Target UP tetapi metrik backup hilang | 5 menit | Warning |

Lokasi konfigurasi aktif:
/etc/prometheus/rules/infra.yml
/etc/prometheus/rules/backup-missing.yml

Salinan repository:
monitoring/rules/infra.yml
monitoring/rules/backup-missing.yml

## 8. Runbook Penanganan Alert

### 8.1 InstanceDown

- Periksa apakah VM target menyala.
- Periksa konektivitas ZeroTier.
- Periksa layanan prometheus-node-exporter.
- Periksa firewall dan akses port 9100.

Perintah pemeriksaan:

    sudo zerotier-cli info
    sudo zerotier-cli listnetworks
    systemctl status prometheus-node-exporter
    ss -lntp

### 8.2 DiskUsageHigh

Periksa kapasitas disk dan identifikasi direktori
yang menggunakan ruang penyimpanan terbesar.

    df -h
    sudo du -xhd1 /var | sort -h

Koordinasikan pembersihan file backup dan log dengan
penanggung jawab server. Jangan menghapus backup
tanpa memeriksa kebijakan retensi.

### 8.3 CPUHigh

Identifikasi proses dengan penggunaan CPU tinggi.

    top
    ps -eo pid,comm,%cpu --sort=-%cpu | head

Koordinasikan penanganan dengan pemilik layanan.

### 8.4 MemoryHigh

Periksa penggunaan RAM, swap, dan proses.

    free -h
    ps -eo pid,comm,%mem --sort=-%mem | head

Hindari menghentikan layanan penting tanpa koordinasi.

### 8.5 ServiceFailed

Identifikasi service yang gagal dan periksa log.

    systemctl --failed
    systemctl status NAMA_SERVICE
    journalctl -u NAMA_SERVICE -n 50 --no-pager

Perbaiki penyebab kegagalan sebelum restart service.

### 8.6 BackupStale

Periksa timer, status service, dan log backup.

    systemctl list-timers --all
    systemctl status backup.timer backup.service
    journalctl -u backup.service -n 50 --no-pager

Koordinasikan dengan Anggota 4 untuk memastikan
backup berhasil dan metrik diperbarui.

### 8.7 BackupMetricMissing

Periksa keberadaan file metrik backup dan status
textfile collector pada server yang terdampak.

    ls -l /var/lib/prometheus/node-exporter/backup.prom
    systemctl status backup.timer backup.service
    journalctl -u backup.service -n 50 --no-pager
    curl -fsS http://localhost:9100/metrics | grep -E 'backup_last_success|node_textfile_scrape_error'

Koordinasikan dengan Anggota 4 apabila metrik
backup tidak tersedia.

## 9. Integrasi Backup

Node Exporter menggunakan textfile collector:

/var/lib/prometheus/node-exporter/

Metrik keberhasilan backup:

backup_last_success_timestamp_seconds

File metrik:

/var/lib/prometheus/node-exporter/backup.prom

Alert BackupStale aktif apabila usia backup terakhir
melebihi 26 jam.

BackupMetricMissing mendeteksi target yang UP
tetapi tidak menyediakan metrik backup selama 5 menit.

Kedua alert telah diuji dan diterima Alertmanager.

## 10. Automasi Ansible

Control node: srv3-ops

File konfigurasi:

- ansible/ansible.cfg
- ansible/inventory.ini
- ansible/inventory-sandbox.ini
- ansible/playbooks/baseline.yml

Baseline playbook mencakup:

- Konfigurasi timezone Asia/Jakarta.
- Instalasi paket dasar.
- Konfigurasi Node Exporter.
- Pembuatan direktori textfile collector.
- Aktivasi layanan chrony dan Node Exporter.
- Konfigurasi dua parameter sysctl hardening.

Pengujian konektivitas:

    cd ansible
    ansible all -m ping

Validasi sintaks:

    ansible-playbook playbooks/baseline.yml --syntax-check

Ansible ping dan akses sudo berhasil pada ketiga server.

Pengujian baseline dilakukan pada sandbox Anggota 5.

| Pengujian | Changed | Failed |
|---|---|---|
| Dry run | 2 | 0 |
| Eksekusi pertama | 5 | 0 |
| Eksekusi kedua | 0 | 0 |

Idempotensi berhasil dibuktikan pada sandbox.
Eksekusi baseline pada server utama belum dilakukan.

Dokumentasi: docs/ansible-testing.md

## 11. Hasil Pengujian Alert

| Alert | Metode | Hasil |
|---|---|---|
| InstanceDown | Live aktual | PASS |
| BackupStale | Live aktual | PASS |
| ServiceFailed | Live aktual terkontrol | PASS |
| DiskUsageHigh | Unit test dan synthetic live | PASS |
| CPUHigh | Unit test dan synthetic live | PASS |
| MemoryHigh | Unit test dan synthetic live | PASS |
| BackupMetricMissing | Unit test dan synthetic live | PASS |

Validasi unit test:

    promtool test rules monitoring/tests/infra-test.yml
    promtool test rules monitoring/tests/backup-missing-test.yml

Seluruh tujuh alert berhasil firing pada Prometheus
dan diterima Alertmanager.

Synthetic testing tidak menggunakan beban fisik
CPU, RAM, maupun disk yang tinggi.

Konfigurasi asli telah dikembalikan dan seluruh
alert synthetic telah resolved.

Dokumentasi: docs/alert-testing.md

## 12. Review ShellCheck

Review dilakukan terhadap script bootstrap,
backup, dan hardening menggunakan ShellCheck 0.11.0.

Review terbaru menggunakan origin/main
commit bb0d7f8 pada 11 Desember 2026.

| Indikator | Hasil |
|---|---|
| Total script | 15 |
| Script tanpa temuan | 12 |
| Script dengan temuan | 3 |
| Temuan severity info | 4 |
| Temuan severity warning | 0 |
| Temuan severity error | 0 |
| Tool errors | 0 |

Seluruh script bootstrap dan hardening
lolos tanpa temuan.

Temuan tersisa berada pada tiga script backup
milik Anggota 4.

Review selesai dilakukan. Penyelesaian temuan
telah ditindaklanjuti oleh Anggota 4.

Dokumentasi: docs/shellcheck-review.md

## 13. Bukti Pengujian

- monitoring/evidence/shellcheck-initial.txt
- monitoring/evidence/shellcheck-final.txt
- monitoring/evidence/alert-servicefailed.txt
- monitoring/evidence/alert-unit-tests.txt
- monitoring/evidence/backup-missing-unit-test.txt
- monitoring/evidence/alert-live-synthetic-pending.txt
- monitoring/evidence/alert-live-synthetic.txt
- monitoring/evidence/alert-live-cleanup.txt
- monitoring/evidence/ansible-sandbox-run1.txt
- monitoring/evidence/ansible-sandbox-run2.txt
- monitoring/evidence/backup-restore-test.txt
- monitoring/evidence/backup-restore-final.txt
- monitoring/evidence/ansible-final-validation.txt
- monitoring/evidence/firewall-initial-test.txt
- monitoring/evidence/metrics-stability-test.txt

## 14. Backup Konfigurasi Monitoring

Backup dikoordinasikan bersama Anggota 4.

Cakupan backup:

- /etc/prometheus
- /etc/grafana/grafana.ini
- /etc/grafana/ldap.toml
- /etc/grafana/provisioning
- /etc/default/prometheus
- /etc/default/prometheus-alertmanager
- /etc/default/prometheus-node-exporter
- Export dashboard Grafana JSON

Backup utama dan salinan kedua telah diverifikasi
menggunakan checksum SHA256.

Pengujian restore awal menghasilkan 9/9 file identik.
Pengujian restore terbaru menghasilkan 10/10 file
identik dan 7/7 alert rules valid tanpa menimpa
konfigurasi aktif.

Kedua salinan berada pada filesystem yang sama.
Verifikasi salinan off-host telah dikonfirmasi oleh Anggota 4.

Backup ulang setelah penambahan rule ketujuh
berhasil dilakukan pada 11 Desember 2026 pukul
22.02.54 WIB.

Checksum kedua arsip berhasil diverifikasi.

Dokumentasi: docs/backup-monitoring.md

## 15. Final Integration Testing

Hasil pengujian tanggal 11 Desember 2026:

| Pemeriksaan | Hasil |
|---|---|
| Service aktif dan enabled | 6/6 |
| Failed systemd units | 0 |
| Prometheus targets | 4/4 UP |
| Alert rules healthy | 7/7 |
| Metrics stability test | 9/9 PASS |
| Dashboard ketiga server | PASS |
| Dashboard restore test | PASS |
| Cleanup dashboard pengujian | PASS |
| Ansible connectivity | 3/3 SUCCESS |
| Ansible sandbox idempotency | PASS |
| Firewall port testing | 6 PASS, 2 FAIL |

Dashboard berhasil diimport ulang menggunakan
salinan JSON tanpa menimpa dashboard utama.

Pada saat pengujian awal, UFW ketiga server masih inactive.
Finalisasi pembatasan akses Node Exporter merupakan tanggung jawab A5.

Idempotensi Ansible dibuktikan pada sandbox,
bukan melalui eksekusi penuh pada server utama.

Dokumentasi: docs/integration-testing.md

## 16. Status Final Anggota 6

- Implementasi monitoring dan alerting: selesai.
- Pengujian tujuh alert: selesai, termasuk pengujian sintetis.
- Export dan restore dashboard: selesai.
- Ansible idempotency pada sandbox: PASS.
- Backup dan restore konfigurasi monitoring: PASS.
- Backup off-host: dikonfirmasi oleh A4.
- Tindak lanjut ShellCheck: dikonfirmasi oleh A4.
- Penerapan firewall: tanggung jawab A5.
- Pull Request #7: telah dibuat, menunggu finalisasi dan review.
- Persiapan demo dan Q&A: tahap berikutnya.

Hasil review ShellCheck telah disampaikan kepada A4.

Monitoring berfungsi berdasarkan pengujian terakhir.
Implementasi utama Anggota 6 telah diselesaikan.
Penerapan firewall tidak dilakukan oleh Anggota 6.
Pengujian ulang setelah perubahan firewall belum dilakukan.
Konfirmasi tindak lanjut A4 belum diverifikasi ulang oleh A6.
