# Anggota 5 — Keamanan & Hardening

**Nama:** ____________  **Buddy:** Anggota 1 (Ketua)
**VM:** tamu di srv1, srv2, srv3 (semua dikerjakan jarak jauh lewat ZeroTier) · **Rubrik utama:** K3 (15%)

Standar minimum yang diperiksa dosen: **firewall default deny; login SSH hanya dengan kunci; fail2ban aktif dan terbukti memblokir percobaan gagal.** Semuanya harus *teruji* dan *bisa didemonstrasikan live*.

**Tantangan khusus tim ini:** semua akses admin lewat ZeroTier, dan kamu **tidak punya konsol VirtualBox** untuk VM di laptop orang lain. Kesalahan firewall/SSH berarti terkunci. Karena itu prosedur perubahan aman (di bawah) adalah bagian inti pekerjaanmu, dan akan ditanyakan saat Q&A.

## Tujuan Akhir (hari presentasi)

- UFW default deny di 3 VM, hanya port sesuai matriks grand design §7.
- SSH: password mati, root login mati, hanya anggota grup `sshusers` dengan kunci.
- fail2ban aktif; demo percobaan gagal → IP terblokir.
- Jaringan ZeroTier **private**; hanya node terotorisasi; tidak ada layanan terbuka lewat sisi NAT.
- Bukti **sebelum vs sesudah** (nmap + Lynis).

## Prosedur Perubahan Aman (wajib untuk UFW dan SSH)

```mermaid
flowchart TB
    A["Tulis skrip di Git<br/>uji di SANDBOX sendiri dulu"] --> B["Umumkan di chat ke host VM<br/>minta snapshot"]
    B --> C["Buka SSH sesi 1 dan sesi 2<br/>ke VM target"]
    C --> D["Pasang timer rollback otomatis<br/>10 menit"]
    D --> E["Terapkan perubahan"]
    E --> F{"Sesi 3 baru bisa login<br/>layanan lain normal?"}
    F -- "ya" --> G["Batalkan timer rollback<br/>catat di changelog"]
    F -- "tidak" --> H["Tunggu timer rollback<br/>atau host memakai jalur darurat 127.0.0.1:2222"]
    H --> A
```

Perintah timer rollback:

```bash
# SSH hardening: hapus drop-in & reload bila 10 menit tak dibatalkan
sudo systemd-run --on-active=10m --unit=rollback-ssh \
  /bin/sh -c 'rm -f /etc/ssh/sshd_config.d/00-hardening.conf && systemctl reload ssh'

# UFW: nonaktifkan bila tak dibatalkan
sudo systemd-run --on-active=10m --unit=rollback-ufw /usr/sbin/ufw disable

# Setelah semuanya terbukti aman:
sudo systemctl stop rollback-ssh.timer rollback-ufw.timer
```

**Jalur darurat:** setiap VM punya NAT port-forward `127.0.0.1:2222` → port 22 di laptop host. Hostnya bisa masuk dengan `ssh -p 2222 adm-nama@127.0.0.1`. Karena itu aturan UFW **wajib** mengizinkan SSH dari `10.0.2.2` (gerbang NAT VirtualBox). Port ini hanya terjangkau dari laptop host itu sendiri.

## Tugas per Pekan

### Pekan 13

- [ ] Siapkan VM sandbox sendiri sebagai tempat uji (niru srv1/srv2/srv3).
- [ ] Ambil **baseline "sebelum"**: `nmap` dan `lynis` pada VM mentah (simpan di `hardening/evidence/before/`).
- [ ] Susun skrip `hardening/harden.sh` (bertahap, idempoten) dan uji di sandbox.
- [ ] Minta semua PJ mengirim daftar port; finalisasi matriks firewall.
- [ ] Verifikasi bersama A1: ZeroTier **Private**, hanya node terotorisasi, tidak ada node asing.

### Pekan 14

- [ ] Terapkan SSH hardening ke tiap VM dengan **prosedur perubahan aman**.
- [ ] Terapkan UFW per VM sesuai matriks (setelah layanan A2/A3/A4/A6 jalan), termasuk aturan jalur darurat `10.0.2.2`.
- [ ] Pasang dan uji fail2ban (jail `sshd`).
- [ ] Terapkan sysctl, unattended-upgrades, audit layanan yang mendengarkan.
- [ ] Tinjau ulang konfigurasi layanan: DB lokal saja, NFS terbatas, BIND tanpa recursion publik, Docker tanpa published port, izin file kunci.

### Pekan 15

- [ ] Ambil **bukti "sesudah"** (nmap + Lynis), buat tabel perbandingan.
- [ ] Serahkan baseline ke A6 untuk dijadikan role Ansible (agar idempoten).
- [ ] Uji ulang seluruh layanan setelah hardening (DNS, HTTPS, NFS, scrape Prometheus, backup masih jalan, **ZeroTier tetap tersambung**).
- [ ] Tulis `docs/hardening.md`; latihan demo (8:00–10:30).

## Panduan Teknis

### 1. SSH — hanya kunci

```bash
# di laptop masing-masing anggota
ssh-keygen -t ed25519 -C "nama@kel03"
# kunci publik masuk repo (keys/nama.pub) → 20-users.sh memasangnya di VM
```

`/etc/ssh/sshd_config.d/00-hardening.conf` — awalan **00-** agar menang atas file lain (nilai pertama yang terbaca dipakai):

```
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

```bash
sudo sshd -t && sudo systemctl reload ssh
sudo sshd -T | grep -Ei 'passwordauthentication|permitrootlogin|allowgroups'
ssh -o PubkeyAuthentication=no adm-nama@srv2.kel03.lab    # harus ditolak
```

> Jangan memakai `ListenAddress` ke IP ZeroTier: interface `zt…` baru muncul setelah boot sehingga SSH bisa gagal start.

### 2. Firewall UFW

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp comment 'SSH via ZeroTier'
sudo ufw allow from 10.0.2.2 to any port 22 proto tcp comment 'Jalur darurat NAT host'
# lalu tambah per VM (lihat matriks):
#  srv1: 53 tcp/udp dari subnet; 2049/tcp dari 192.168.56.12; 9100 dari 192.168.56.13
#  srv2: 80,443 dari subnet; 9100 dari 192.168.56.13
#  srv3: 3000 dari subnet; (9090/9093 hanya localhost)
sudo ufw enable
sudo ufw status verbose
```

Contoh: `sudo ufw allow from 192.168.56.12 to any port 2049 proto tcp comment 'NFS srv2'`. Simpan aturan final sebagai skrip di `hardening/ufw-<host>.sh`.

Keluar (*outgoing*) tetap diizinkan sehingga ZeroTier tetap tersambung. Jika koneksi ZeroTier jatuh ke `RELAY` setelah UFW aktif, coba `sudo ufw allow 9993/udp` dan cek `sudo zerotier-cli peers`.

### 3. fail2ban

```bash
sudo apt install -y fail2ban
```

`/etc/fail2ban/jail.local`:

```ini
[DEFAULT]
backend  = systemd
bantime  = 10m
findtime = 10m
maxretry = 3
ignoreip = 127.0.0.1/8 10.0.2.2
# banaction = ufw        # opsional agar blokir muncul di UFW

[sshd]
enabled = true
mode    = aggressive
```

`10.0.2.2` di `ignoreip` agar jalur darurat host tidak ikut terblokir. **Jangan** memasukkan seluruh `192.168.56.0/24`, karena demo ban tidak akan pernah terjadi.

```bash
sudo systemctl enable --now fail2ban
sudo fail2ban-client status sshd
```

**Demo pembuktian** (dari laptop anggota lain milik kelompok, via ZeroTier):

```bash
for i in 1 2 3 4; do ssh -o PubkeyAuthentication=no salah@srv2.kel03.lab; done
sudo fail2ban-client status sshd      # Banned IP list berisi IP ZeroTier penyerang
sudo fail2ban-client set sshd unbanip <IP>
```

> Karena `PasswordAuthentication no`, pola log kegagalan berbeda dari login password biasa; itu sebabnya `mode = aggressive`. **Buktikan** ban benar-benar terjadi, jangan hanya menunjukkan fail2ban aktif. `backend = systemd` penting karena `auth.log` mungkin tidak ada.

### 4. Hardening Sistem

`/etc/sysctl.d/99-hardening.conf`:

```
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.tcp_syncookies = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
kernel.randomize_va_space = 2
# JANGAN set net.ipv4.ip_forward=0 di srv2 (Docker membutuhkannya)
```

> Hati-hati dengan `rp_filter`: di VM dengan dua interface (NAT dan ZeroTier) pengaturan terlalu ketat bisa menjatuhkan paket yang sah. Uji koneksi ZeroTier setelah menerapkannya.

```bash
sudo sysctl --system
sudo apt install -y unattended-upgrades && sudo dpkg-reconfigure -plow unattended-upgrades
sudo ss -tulpn                      # audit port mendengarkan; matikan yang tak perlu
sudo aa-status                      # AppArmor aktif
```

### 5. Keamanan Jaringan ZeroTier

- Jaringan **Private**; hanya A1 yang mengotorisasi node. Tinjau daftar *Members* bersama A1: tidak boleh ada node asing.
- Sisi NAT tidak punya port-forward ke jaringan, kecuali jalur darurat `127.0.0.1:2222` yang hanya terjangkau dari laptop host itu sendiri. Verifikasi dengan `VBoxManage showvminfo "<vm>" | grep -i rule` bersama host.
- Token API ZeroTier dan Network ID tidak boleh ada di repo.
- ZeroTier mengenkripsi lalu lintas antar-node, tetapi **tidak menggantikan** firewall per VM, HTTPS, dan SSH kunci (defense in depth).

### 6. Pengujian dan Bukti

Lakukan **hanya terhadap server milik kelompok sendiri**.

```bash
# dari laptop anggota (via ZeroTier)
nmap -sS -p- 192.168.56.11 192.168.56.12 192.168.56.13
sudo apt install -y lynis && sudo lynis audit system | tee lynis-<host>.txt
grep "Hardening index" /var/log/lynis.log
```

Tabel bukti (isi di `docs/hardening.md`):

| Host | Port terbuka sebelum | Port terbuka sesudah | Lynis sebelum | Lynis sesudah |
|---|---|---|---|---|
| srv1 | | | | |
| srv2 | | | | |
| srv3 | | | | |

### 7. Pemulihan Jika Terkunci

1. Tunggu timer rollback (10 menit) bila terpasang.
2. Minta host VM masuk lewat jalur darurat: `ssh -p 2222 adm-nama@127.0.0.1`, lalu perbaiki `sshd_config.d/` atau `sudo ufw disable`.
3. Terakhir: host memulihkan snapshot VirtualBox.

## Yang Kamu Terima / Serahkan

| Dari/Ke | Isi |
|---|---|
| ◄ semua PJ | Daftar port & layanan baru (laporkan sebelum dipasang) |
| ◄ A1 | Akun, kunci publik, daftar node ZeroTier |
| ◄ Host VM | Snapshot, jalur darurat bila terkunci |
| ➜ A6 | Baseline (SSH, sysctl, paket) untuk role Ansible |
| ➜ A1 | `hardening.md`, tabel bukti, daftar temuan |

## Bukti untuk Demo & Dokumentasi

- `sudo ufw status verbose` di tiap VM; `sshd -T` memperlihatkan password mati.
- Login dengan password ditolak; login dengan kunci berhasil.
- Demo ban fail2ban live; tabel nmap/Lynis sebelum–sesudah.
- Daftar *Members* ZeroTier yang hanya berisi node kelompok.

## Pertanyaan yang Mungkin Muncul

- Mengapa default deny? Apa itu *least privilege* dan *defense in depth*?
- Mengapa kunci SSH lebih aman daripada password? Mengapa root login dimatikan?
- Apa yang dilakukan fail2ban dan apa keterbatasannya (serangan terdistribusi, IP spoofing)?
- ZeroTier sudah terenkripsi; mengapa masih perlu UFW dan SSH kunci?
- Bagaimana kalian mengubah firewall di server jarak jauh tanpa terkunci? (timer rollback, sandbox, jalur darurat)
- Mengapa Docker bisa melewati UFW? Bagaimana kalian mencegahnya?
- Apa risiko keamanan yang masih tersisa di rancangan ini? (jujur menyebutkan = nilai plus)

## Jebakan Umum

- Mengaktifkan UFW sebelum mengizinkan SSH dari `192.168.56.0/24` dan `10.0.2.2` → terkunci.
- Tidak memasang timer rollback sebelum mengubah SSH/UFW.
- File lain di `sshd_config.d/` menimpa pengaturan (nilai pertama menang) → verifikasi dengan `sshd -T`.
- `ignoreip` terlalu luas sehingga demo ban tidak pernah terjadi.
- Hardening merusak layanan lain (backup SSH, scrape :9100, NFS) atau ZeroTier — uji ulang semua.
- Menguji keamanan ke server milik pihak lain (**dilarang**).
