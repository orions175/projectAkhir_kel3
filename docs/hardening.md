# Dokumentasi Keamanan dan Hardening Server

**Proyek:** Project Akhir Kelompok 3
**Penanggung Jawab:** Anggota 5 — Keamanan dan Hardening
**Sistem Operasi Pengujian:** Ubuntu Server 26.04.1 LTS
**Tanggal Pengujian:** 5–11 Desember 2026
**Lingkungan Pengujian:** VirtualBox Sandbox

---

## 1. Pendahuluan

Hardening merupakan proses penguatan konfigurasi sistem untuk mengurangi risiko akses tidak sah, penyalahgunaan layanan, dan paparan terhadap serangan jaringan.

Pada proyek akhir Kelompok 3, pekerjaan hardening bertujuan menerapkan mekanisme keamanan pada server Ubuntu yang digunakan sebagai infrastruktur sistem sekolah.

Pengujian awal dilakukan menggunakan satu VM Ubuntu Server sebagai sandbox sebelum konfigurasi diterapkan pada server kelompok, yaitu srv1, srv2, dan srv3.

Komponen keamanan yang diterapkan meliputi SSH hardening, UFW Firewall, Fail2ban, Sysctl, dan Unattended-upgrades.

## 2. Lingkungan Pengujian

| Komponen | Keterangan |
|---|---|
| Sistem operasi | Ubuntu Server 26.04.1 LTS |
| Kernel awal | 7.0.0-44-generic |
| Kernel setelah pembaruan | 7.0.0-48-generic |
| Virtualisasi | Oracle VirtualBox |
| Network adapter | NAT |
| IP Ubuntu | 10.0.2.15 |
| Port SSH Ubuntu | TCP 22 |
| Port forwarding Windows | 127.0.0.1:2222 → TCP 22 |
| Autentikasi SSH | Ed25519 Public Key |

Pengelolaan server dilakukan dari Windows PowerShell melalui koneksi SSH.

Snapshot VirtualBox dibuat sebelum proses hardening untuk menyediakan titik pemulihan apabila konfigurasi keamanan menyebabkan gangguan.

## 3. Pengambilan Baseline

Sebelum hardening diterapkan, dilakukan pemeriksaan kondisi awal menggunakan Nmap, Lynis, dan pemeriksaan konfigurasi sistem.

Perintah yang digunakan:

```bash
sudo ss -tulpn
sudo sshd -T
sudo ufw status verbose
sudo nmap -sS -p- 127.0.0.1
sudo lynis audit system
```

Hasil kondisi awal:

| Pemeriksaan | Kondisi sebelum |
|---|---|
| SSH password authentication | Aktif |
| SSH public key authentication | Aktif |
| Root login SSH | prohibit-password |
| UFW | Inactive |
| Lynis Hardening Index | 58 |
| Lynis tests performed | 257 |

Hasil baseline disimpan dalam direktori:

`hardening/evidence/before/`

## 4. Implementasi Hardening

### 4.1 SSH Hardening

SSH diamankan dengan menonaktifkan autentikasi password dan mewajibkan penggunaan public key.

File konfigurasi:

`/etc/ssh/sshd_config.d/00-hardening.conf`

Konfigurasi yang diterapkan:

```sshconfig
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
PermitRootLogin no
AllowGroups sshusers
MaxAuthTries 3
LoginGraceTime 30
X11Forwarding no
ClientAliveInterval 300
ClientAliveCountMax 2
```

Grup `sshusers` dibuat untuk membatasi akun yang diperbolehkan mengakses SSH.

Pengujian dilakukan dengan mencoba login menggunakan SSH Key dan mencoba login dengan autentikasi password.

Hasil pengujian:

- Login menggunakan SSH Key berhasil.
- Login menggunakan password ditolak dengan pesan `Permission denied (publickey)`.
- Root login melalui SSH dinonaktifkan.
- Konfigurasi efektif diperiksa menggunakan `sshd -T`.

### 4.2 UFW Firewall

UFW digunakan untuk mengontrol koneksi jaringan masuk dan keluar.

Kebijakan yang diterapkan:

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
```

Aturan SSH:

```bash
sudo ufw allow from 10.202.210.0/24 to any port 22 proto tcp
sudo ufw allow from 10.0.2.2 to any port 22 proto tcp
```

Aturan pertama mengizinkan SSH dari subnet ZeroTier proyek (10.202.210.0/24), sedangkan aturan kedua mempertahankan jalur darurat NAT VirtualBox (10.0.2.2). Pada 11 Desember 2026, aturan lama 192.168.56.0/24 berhasil dihapus setelah koneksi SSH melalui ZeroTier diverifikasi. Konfigurasi akhir UFW mempertahankan kedua aturan SSH tersebut, sebagaimana tercatat dalam hardening/evidence/after/ufw-after-cleanup.txt.

Hasil pengujian:

- UFW berstatus active.
- Kebijakan incoming menggunakan deny.
- Kebijakan outgoing menggunakan allow.
- Koneksi SSH baru dari Windows PowerShell berhasil setelah firewall diaktifkan.

### 4.3 Fail2ban

Fail2ban dipasang untuk mendeteksi dan membatasi percobaan autentikasi SSH yang berulang.

Konfigurasi:

```ini
[DEFAULT]
backend = systemd
bantime = 10m
findtime = 10m
maxretry = 3
ignoreip = 127.0.0.1/8 10.0.2.2
banaction = ufw

[sshd]
enabled = true
mode = aggressive
```

Pemeriksaan dilakukan menggunakan:

```bash
systemctl is-active fail2ban
sudo fail2ban-client status
sudo fail2ban-client status sshd
```

Hasil pengujian menunjukkan layanan Fail2ban aktif dan jail `sshd` berhasil dimuat.

Pada saat pemeriksaan, belum terdapat alamat IP yang diblokir. Demonstrasi pemblokiran langsung melalui IP anggota lain pada jaringan ZeroTier masih menjadi pengujian lanjutan.

### 4.4 Sysctl Hardening

Sysctl digunakan untuk memperkuat parameter kernel dan jaringan Linux.

File konfigurasi:

`/etc/sysctl.d/99-hardening.conf`

Parameter yang diterapkan:

```ini
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.tcp_syncookies = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
kernel.randomize_va_space = 2
```

Konfigurasi diterapkan menggunakan:

```bash
sudo sysctl --system
```

Semua parameter di atas berhasil diverifikasi menggunakan perintah `sysctl`.

Parameter `net.ipv4.ip_forward` tidak diubah oleh skrip hardening. Nilai yang teramati pada sandbox adalah 0. Pengaturan ini perlu dievaluasi kembali pada srv2 karena Docker membutuhkan kemampuan forwarding jaringan.

### 4.5 Unattended-upgrades

Unattended-upgrades digunakan untuk mendukung pembaruan paket keamanan secara otomatis.

Konfigurasi tambahan:

`/etc/apt/apt.conf.d/99-projectAkhir-unattended-upgrades`

Pengaturan utama:

```text
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
Unattended-Upgrade::Automatic-Reboot "false";
```

Simulasi dilakukan menggunakan:

```bash
sudo unattended-upgrade --dry-run --debug
```

Hasil simulasi:

```text
InstCount=0
DelCount=0
BrokenCount=0
pkg_install_success: True
upgrade result: True All upgrades installed
```

Hasil tersebut menunjukkan simulasi berhasil dan tidak menemukan paket yang perlu diperbarui pada saat pengujian.

## 5. Hasil Audit Sebelum dan Sesudah Hardening

### 5.1 Perbandingan Lynis

| Indikator | Sebelum | Sesudah |
|---|---:|---:|
| Hardening Index | 58 | 68 |
| Tests performed | 257 | 258 |
| Firewall terdeteksi | Ya | Ya |
| Intrusion software terdeteksi | Tidak | Ya |
| Malware scanner terdeteksi | Tidak | Tidak |

Hardening Index meningkat dari 58 menjadi 68, atau naik 10 poin berdasarkan audit Lynis. Audit lanjutan pada 11 Desember 2026 setelah pembaruan kernel mencatat nilai 68 dengan 258 tests performed. Hasil audit ini tidak menyatakan sistem bebas dari kerentanan.

Peningkatan tersebut merupakan hasil indikator audit Lynis dan bukan persentase keamanan sistem.

### 5.2 Hasil Nmap

Pengujian setelah hardening dilakukan terhadap localhost:

```bash
sudo nmap -sS -p- 127.0.0.1
```

Hasil pemindaian:

| Port | Status | Layanan |
|---|---|---|
| 22/tcp | Open | SSH |
| 9993/tcp | Open | ZeroTier |

Pemindaian localhost mendeteksi port 22/tcp (SSH) dan 9993/tcp (ZeroTier) dalam status terbuka. Hasil ini menggambarkan layanan yang terdeteksi pada localhost, bukan bukti bahwa seluruh port tersebut dapat diakses dari jaringan eksternal.

Pemindaian localhost tidak menggantikan pengujian firewall dari perangkat lain melalui jaringan ZeroTier. Pada 11 Desember 2026, pengujian dari Windows menggunakan Test-NetConnection ke 10.202.210.162 port 22 akhirnya menghasilkan TcpTestSucceeded: True pada pengujian lanjutan setelah VM dinyalakan.

## 6. Prosedur Perubahan Aman

Perubahan konfigurasi SSH dan firewall dilakukan dengan memperhatikan kemungkinan terputusnya akses jarak jauh.

Prosedur yang digunakan:

1. Membuat snapshot VM sebelum perubahan.
2. Menyiapkan dua sesi SSH aktif.
3. Memasang timer rollback otomatis selama 10 menit.
4. Menerapkan perubahan konfigurasi.
5. Menguji koneksi melalui sesi SSH baru.
6. Membatalkan timer rollback setelah koneksi berhasil.
7. Menyimpan hasil pengujian sebagai evidence.

Prosedur tersebut diterapkan pada pengujian SSH, UFW, dan Sysctl sandbox.

## 7. Struktur Evidence

Bukti pengujian disimpan dalam direktori:

```text
hardening/
├── evidence/
│   ├── before/
│   │   ├── baseline.txt
│   │   ├── nmap-before.txt
│   │   └── lynis-before.txt
│   │
│   └── after/
│       ├── ssh-hardening-after.txt
│       ├── ufw-after.txt
│       ├── fail2ban-after.txt
│       ├── sysctl-after.txt
│       ├── unattended-upgrades-after.txt
│       ├── nmap-after.txt
│       ├── lynis-after.txt
│       ├── lynis-after-reboot.log
│       ├── lynis-report-after-reboot.dat
│       ├── system-status-after-reboot.txt
│       └── ufw-after-cleanup.txt
```

## 8. Keterbatasan Pengujian dan Tindak Lanjut

Pengujian yang telah dilaksanakan masih menggunakan satu VM sandbox melalui jaringan NAT VirtualBox.

Beberapa pengujian masih perlu dilakukan sebelum konfigurasi diterapkan sepenuhnya pada ketiga server kelompok:

1. Verifikasi jaringan ZeroTier berstatus Private dan seluruh anggota telah diotorisasi.
2. Uji konektivitas antara srv1, srv2, dan srv3 setelah UFW diterapkan.
3. Demonstrasi Fail2ban yang benar-benar memblokir IP anggota penguji melalui ZeroTier.
4. Pemindaian Nmap dari perangkat anggota terhadap ketiga VM.
5. Pemeriksaan layanan DNS, HTTPS, NFS, database, Docker, Grafana, monitoring, dan backup setelah hardening.
6. Evaluasi parameter Sysctl pada server yang memiliki lebih dari satu interface jaringan.
7. Pemeriksaan akhir terhadap port yang diterbitkan Docker agar tidak melewati kebijakan firewall.

Dengan demikian, hasil sandbox merupakan bukti keberhasilan pengujian awal, bukan pernyataan bahwa seluruh server produksi kelompok telah selesai diamankan.

## 9. Kesimpulan

Penerapan hardening pada VM sandbox berhasil dilakukan melalui konfigurasi SSH, UFW, Fail2ban, Sysctl, dan Unattended-upgrades.

Pengujian membuktikan bahwa autentikasi SSH menggunakan public key berhasil, autentikasi password ditolak, firewall aktif dengan kebijakan deny incoming, Fail2ban menjalankan jail SSH, dan parameter Sysctl berhasil diterapkan.

Audit Lynis menunjukkan peningkatan Hardening Index dari 58 menjadi 68.

Hasil ini menjadi dasar konfigurasi keamanan untuk penerapan lebih lanjut pada srv1, srv2, dan srv3 sesuai matriks firewall serta kebutuhan layanan dalam rancangan proyek Kelompok 3.
