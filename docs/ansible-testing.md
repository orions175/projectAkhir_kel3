# Pengujian Ansible Baseline - Kelompok 3

## 1. Informasi Pengujian

- Penanggung jawab: Anggota 6 (Alva)
- Tanggal: 11 Desember 2026
- Control node: srv3-ops (10.202.210.13)
- Target: Sandbox Anggota 5 (Dimas)
- Hostname: diimaasz
- IP ZeroTier: 10.202.210.162
- Inventory: ansible/inventory-sandbox.ini
- Playbook: ansible/playbooks/baseline.yml

## 2. Persiapan Pengujian

- Snapshot VirtualBox telah dibuat.
- Koneksi SSH dan Ansible ping berhasil.
- Akses privilege escalation sudo berhasil.
- Konfigurasi hardening telah dicadangkan.
- Firewall UFW dalam kondisi aktif.

## 3. Hasil Pengujian

| Pengujian | OK | Changed | Unreachable | Failed | Skipped |
|---|---:|---:|---:|---:|---:|
| Dry Run | 7 | 2 | 0 | 0 | 3 |
| First Run | 10 | 5 | 0 | 0 | 1 |
| Second Run | 9 | 0 | 0 | 0 | 1 |

Dry run awal mengalami kegagalan karena file
konfigurasi Node Exporter belum tersedia.

Playbook diperbaiki dengan pemeriksaan file
konfigurasi dan kondisi ansible_check_mode.

Instalasi paket menggunakan install_recommends:
false untuk menghindari paket tambahan yang
tidak diperlukan, termasuk OpenIPMI.

## 4. Verifikasi Konfigurasi

- Timezone: Asia/Jakarta.
- Chrony: active.
- Sinkronisasi waktu: berhasil.
- Node Exporter: active dan enabled.
- Systemd collector: success = 1.
- Textfile scrape error: 0.
- Failed systemd services: 0.
- Firewall UFW: aktif dan aturan tetap sama.

## 5. Verifikasi Hardening

Checksum SHA256 sebelum dan sesudah penerapan:

80afaf8ab15046cf5978065e68fd310908fae6b9055eecc4d9f8827b95fe6bba

Hasil diff konfigurasi hardening tidak menunjukkan
perubahan.

Parameter sysctl yang diverifikasi:

- net.ipv4.conf.all.rp_filter = 1
- net.ipv4.conf.all.accept_redirects = 0
- net.ipv4.conf.all.send_redirects = 0
- net.ipv4.tcp_syncookies = 1
- net.ipv4.icmp_echo_ignore_broadcasts = 1
- kernel.randomize_va_space = 2

## 6. Bukti Pengujian

- monitoring/evidence/ansible-sandbox-run1.txt
- monitoring/evidence/ansible-sandbox-run2.txt

## 7. Kesimpulan

Playbook baseline berhasil diterapkan pada sandbox
tanpa kegagalan task.

Eksekusi kedua menghasilkan changed=0, failed=0,
dan unreachable=0 sehingga idempotensi playbook
berhasil dibuktikan pada lingkungan sandbox.

Konfigurasi hardening dan firewall yang diperiksa
tetap terjaga setelah penerapan baseline.

Pengujian ini belum membuktikan idempotensi pada
ketiga server utama.

## Final Validation - 11 Desember 2026

Validasi akhir dilakukan pukul 23:06 WIB.

- Ansible Core 2.20.1.
- Inventory tiga server utama valid.
- Syntax playbook valid.
- Seluruh target host terdaftar.
- Ansible ping: 3/3 SUCCESS.
- Tidak terdapat unreachable host.
- Eksekusi kedua pada sandbox: changed=0, failed=0.

Evidence:
monitoring/evidence/ansible-final-validation.txt

Validasi server utama terbatas pada konfigurasi,
syntax, inventory, dan konektivitas.

Idempotensi playbook dibuktikan pada sandbox,
bukan melalui eksekusi penuh pada server utama.
