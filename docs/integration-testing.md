# Final Integration Testing - Kelompok 3

## 1. Informasi Pengujian

- Penguji: Anggota 6 (Alva)
- Tanggal: 11 Desember 2026
- Server monitoring: srv3-ops
- IP monitoring: 10.202.210.13
- Network: kel03-lab

## 2. Verifikasi Service

| Service | Status | Startup |
|---|---|---|
| Prometheus | Active | Enabled |
| Alertmanager | Active | Enabled |
| Node Exporter | Active | Enabled |
| Grafana | Active | Enabled |
| ZeroTier | Active | Enabled |
| Chrony | Active | Enabled |

Failed systemd units: 0.

Prometheus, Alertmanager, dan database Grafana
berhasil melewati pemeriksaan health.

## 3. Prometheus Targets

| Target | Endpoint | Status |
|---|---|---|
| srv1-infra | 10.202.210.11:9100 | UP |
| srv2-app | 10.202.210.12:9100 | UP |
| srv3-ops | 10.202.210.13:9100 | UP |
| Prometheus | 127.0.0.1:9090 | UP |

Total target: 4/4 UP.

Seluruh tujuh alert rules memiliki health OK.
Tidak terdapat alert aktif saat pemeriksaan awal.

## 4. Metrics Stability Test

Pengujian dilakukan sebanyak sembilan putaran
dengan interval sekitar 15 detik.

Waktu: 22:34:20 - 22:36:21 WIB.

| Pemeriksaan | Hasil |
|---|---|
| Target UP | PASS |
| CPU | PASS |
| RAM | PASS |
| Root disk | PASS |
| Backup metric | PASS |
| Textfile collector | PASS |
| Systemd collector | PASS |

Total putaran: 9.
PASS: 9.
FAIL: 0.

Seluruh 63 pemeriksaan kategori metrik berhasil
pada ketiga server.

Sebelumnya terdapat kehilangan metrik sementara
pada srv3-ops.

Query historis menunjukkan satu sampel up=0
dalam satu jam terakhir.

Metrik kembali tersedia tanpa restart service
atau perubahan konfigurasi.

Akar penyebab kegagalan scraping belum diketahui.

## 5. Grafana Dashboard

Dashboard: Kel03 - Node Exporter Full.

| Indikator | srv1 | srv2 | srv3 |
|---|---|---|---|
| CPU | PASS | PASS | PASS |
| RAM | PASS | PASS | PASS |
| Root filesystem | PASS | PASS | PASS |
| Network traffic | PASS | PASS | PASS |
| Uptime | PASS | PASS | PASS |

Seluruh server dapat dipilih melalui variabel
nodename dan instance.

Nilai pada screenshot pengujian:

| Metrik | srv1 | srv2 | srv3 |
|---|---|---|---|
| CPU | 11.1% | 20.9% | 26.2% |
| RAM | 17.7% | 18.8% | 32.2% |
| Root FS | 49.7% | 33.5% | 36.5% |

## 6. Dashboard Restore Test

File sumber:
monitoring/dashboards/node-exporter-full.json

Salinan dashboard diimport menggunakan nama
Kel03 - Dashboard Restore Test.

Hasil:
- Import JSON berhasil.
- Datasource Prometheus berfungsi.
- Ketiga server dapat dipilih.
- Grafik monitoring tersedia.
- Dashboard utama tidak ditimpa.
- Dashboard pengujian berhasil dihapus.

Status: PASS.

Pengujian membuktikan pemulihan dashboard JSON,
bukan pemulihan seluruh database Grafana.

## 7. Firewall Integration Test

Status UFW ketiga server utama saat pengujian awal: inactive.

| Pengujian | Hasil |
|---|---|
| srv3 ke Node Exporter srv1 | PASS |
| srv3 ke Node Exporter srv2 | PASS |
| srv3 ke Node Exporter srv3 | PASS |
| Laptop ke Grafana 3000 | PASS |
| Laptop ke Prometheus 9090 ditolak | PASS |
| Laptop ke Alertmanager 9093 ditolak | PASS |
| Laptop ke Node Exporter srv1 ditolak | FAIL |
| Laptop ke Node Exporter srv2 ditolak | FAIL |

Total: 6 PASS dan 2 FAIL.

Prometheus dan Alertmanager menggunakan
bind address localhost.

Pembatasan akses Node Exporter belum diterapkan.

Status saat pengujian awal: firewall belum diterapkan. Finalisasi firewall merupakan tanggung jawab Anggota 5.

Tidak dilakukan perubahan firewall oleh Anggota 6.

## 8. Final Ansible Validation

Ansible Core: 2.20.1.

| Pemeriksaan | Hasil |
|---|---|
| Inventory | PASS |
| Syntax check | PASS |
| Target hosts | 3/3 |
| Konektivitas | 3/3 SUCCESS |

Hasil idempotensi sandbox:

| Eksekusi | Changed | Failed |
|---|---|---|
| Dry run | 2 | 0 |
| Run 1 | 5 | 0 |
| Run 2 | 0 | 0 |

Idempotensi terbukti pada sandbox.

Playbook baseline belum dieksekusi secara penuh
pada ketiga server utama untuk menghindari
perubahan konfigurasi anggota lain.

## 9. Evidence

- monitoring/evidence/metrics-stability-test.txt
- monitoring/evidence/firewall-initial-test.txt
- monitoring/evidence/ansible-final-validation.txt
- monitoring/evidence/ansible-sandbox-run1.txt
- monitoring/evidence/ansible-sandbox-run2.txt
- monitoring/evidence/backup-restore-final.txt
- monitoring/evidence/shellcheck-final.txt

Screenshot dashboard merupakan evidence visual
tambahan dari pengujian melalui laptop Alva.

## 10. Tindak Lanjut

- Penerapan firewall merupakan tanggung jawab A5.
- Verifikasi backup off-host telah dikonfirmasi oleh A4.
- Tindak lanjut temuan ShellCheck telah dikonfirmasi oleh A4.

Hasil review ShellCheck telah disampaikan kepada A4.

## 11. Kesimpulan

Integrasi Prometheus, Alertmanager, Node Exporter,
Grafana, dan konektivitas Ansible berhasil diuji.

Dashboard dapat menampilkan metrik ketiga server
dan berhasil dipulihkan melalui import JSON.

Monitoring berfungsi berdasarkan hasil pengujian terakhir.
Verifikasi backup off-host telah dikonfirmasi oleh A4.
Penerapan firewall merupakan tanggung jawab A5
dan berada di luar lingkup implementasi A6.
Hasil pengujian firewall awal tetap 6 PASS dan 2 FAIL.
Belum dilakukan pengujian ulang setelah penerapan firewall.

Pengujian kestabilan jangka pendek berhasil,
namun tidak menjamin ketersediaan jangka panjang.
