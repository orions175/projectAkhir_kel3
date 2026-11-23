# Anggota 1 — Ketua · Arsitek · Integrator · Admin ZeroTier & Git

**Nama:** ____________  **Buddy:** Anggota 5 (Keamanan)
**VM:** tidak menjadi host (kamu admin jaringan dan repo) · **Rubrik utama:** K1, K5, K6, K7

Baca dulu `00-grand-design.md`. Kamu pemilik dokumen itu. Karena tim bekerja terpisah, **tugas terbesarmu adalah membuat semua orang bisa bekerja sendiri tanpa menunggu**: jaringan ZeroTier, skrip bootstrap, repo, dan aturan main yang jelas.

## Tujuan Akhir (hari presentasi)

- Jaringan ZeroTier `kel03-lab` berisi 9 node yang semuanya diotorisasi dan ber-IP sesuai tabel.
- Repo Git rapi dengan skrip `bootstrap/` yang membuat VM baru siap pakai dalam beberapa menit.
- Diagram Mermaid final, inventaris lengkap, laporan teknis terintegrasi.
- Tim berlatih demo minimal 2× sesuai mode demo yang disepakati.

## Tugas per Pekan

### Pekan 13 — Fondasi (semua anggota menunggu ini!)

- [ ] Daftar akun ZeroTier Central (kamu satu-satunya admin). Buat jaringan `kel03-lab` **Private** dengan pengaturan dari grand design §4.1.
- [ ] Verifikasi instal ZeroTier di Ubuntu 26.04 pada VM sandbox milikmu. Catat hasil dan fallback.
- [ ] Buat repo Git privat `proyek-kel03` dengan struktur dan `.gitignore` dari grand design §9; undang semua anggota.
- [ ] Tulis skrip `bootstrap/00-base.sh`, `10-zerotier.sh`, `20-users.sh` (kerangka di bawah) dan uji di sandbox.
- [ ] Kumpulkan kunci publik SSH semua anggota ke `keys/<nama>.pub` (lewat PR atau chat).
- [ ] Bagikan Network ID lewat chat (bukan di repo publik); otorisasi node masuk dan beri nama + IP statis.
- [ ] Buat `docs/jadwal-host.md` bersama A2, A3, A6; buat papan tugas (GitHub Projects/Trello).
- [ ] Gambar diagram arsitektur v1 dalam **Mermaid** (mulai dari grand design §3).
- [ ] Tetapkan aturan komunikasi: standup tertulis harian, batas review PR 24 jam.

### Pekan 14 — Integrasi

- [ ] Pantau gerbang **G1/G2**: cek `zerotier-cli peers` (target `DIRECT`), DNS resolve dari semua node, 4 layanan terintegrasi.
- [ ] Tinjau diagram v1 → v2 (tambahkan port, alur data, alur backup).
- [ ] Review PR yang melibatkan banyak komponen; selesaikan konflik antar-PJ lewat tulisan (komentar PR/issue).
- [ ] Minta host membuat snapshot VM setelah tiap layanan selesai (`pasca-dns`, `pasca-web`, …).
- [ ] Mulai kerangka laporan; kumpulkan runbook dari tiap PJ.
- [ ] Hapus node ZeroTier yang tidak terpakai (batas 10 perangkat).

### Pekan 15 — Finalisasi dan Presentasi

- [ ] **Feature freeze** pada H-3. Setelah itu hanya perbaikan bug.
- [ ] Integrasikan laporan final (kerangka di bawah). Pastikan **tidak ada kredensial atau Network ID/token** di repo.
- [ ] Putuskan **mode demo** (A/B/C di grand design §14) bersama dosen; uji koneksi semua peserta.
- [ ] Susun slide (≈7 slide; sebagian besar waktu = demo langsung).
- [ ] Dry-run #1 dan #2 dengan stopwatch dan koneksi nyata antar-laptop.
- [ ] Rekaman layar cadangan (hanya cadangan; demo tetap harus live).

## Panduan Teknis

### Alur Onboarding Node ZeroTier

```mermaid
flowchart LR
    A["Anggota menjalankan<br/>10-zerotier.sh NETWORK_ID"] --> B["Node muncul di<br/>ZeroTier Central"]
    B --> C["A1: centang Auth,<br/>beri nama + IP statis"]
    C --> D["allowDNS=1<br/>DNS lab otomatis"]
    D --> E["Tes: ping dan dig<br/>srv1.kel03.lab"]
    E -- "gagal" --> F["Cek: peers DIRECT atau RELAY,<br/>rentang IP bentrok, resolvectl status"]
    F --> E
```

### Setup ZeroTier Central (ringkas)

1. Buat jaringan → nama `kel03-lab`, **Access Control: Private**.
2. Managed Routes: hanya `192.168.56.0/24` (LAN). Nonaktifkan rentang auto-assign bawaan atau batasi ke `.200–.254`.
3. DNS: *Search Domain* `kel03.lab`, *Server* `192.168.56.11` (aktif setelah A2 menyalakan BIND9).
4. Untuk tiap node yang muncul di *Members*: centang **Auth**, isi nama (`srv1-infra`, `laptop-a2`, …) dan IP manual sesuai grand design §4.2.
5. Pastikan jumlah node ≤ batas paket (rencana 9 dari 10).

### Kerangka Skrip Bootstrap

`bootstrap/00-base.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
sudo apt update && sudo apt full-upgrade -y
sudo apt install -y chrony curl vim git rsync htop dnsutils
sudo timedatectl set-timezone Asia/Jakarta
sudo systemctl enable --now chrony
```

`bootstrap/10-zerotier.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
NWID="${1:?Usage: $0 <NETWORK_ID>}"
if ! command -v zerotier-cli >/dev/null; then
  curl -fsSL https://install.zerotier.com | sudo bash
fi
sudo systemctl enable --now zerotier-one
sudo zerotier-cli join "$NWID"
sudo zerotier-cli set "$NWID" allowDNS=1
echo "Node ID: $(sudo zerotier-cli info | awk '{print $3}')"
echo "Minta A1 mengotorisasi node ini dan memberi IP di ZeroTier Central."
```

`bootstrap/20-users.sh` (jalankan dari root repo; `TEMP_PASS` dikirim lewat chat privat dan wajib diganti saat login pertama):

```bash
#!/usr/bin/env bash
set -euo pipefail
: "${TEMP_PASS:?set TEMP_PASS dulu}"
cd "$(dirname "$0")/.."
sudo groupadd -f sshusers
for pub in keys/*.pub; do
  name="$(basename "$pub" .pub)"; user="adm-$name"
  id "$user" &>/dev/null || sudo useradd -m -s /bin/bash -G sudo,sshusers "$user"
  echo "$user:$TEMP_PASS" | sudo chpasswd && sudo chage -d 0 "$user"
  sudo install -d -m 700 -o "$user" -g "$user" "/home/$user/.ssh"
  sudo install -m 600 -o "$user" -g "$user" "$pub" "/home/$user/.ssh/authorized_keys"
done
```

> Jika skrip instal ZeroTier gagal di Ubuntu 26.04, catat pesan errornya, coba repo paket terdekat yang didukung atau biner resmi, lalu perbarui skrip dan changelog.

### Membuat VM dari ISO (dipandu oleh tiap host)

1. VirtualBox → New → ISO Ubuntu Server 26.04 → *Skip unattended installation*.
2. **Adapter 1 = NAT saja** (tidak ada Host-Only). Disk dinamis sesuai grand design §5.
3. Installer: minimal install, centang **OpenSSH server**, buat user awal.
4. Tambah jalur darurat: `VBoxManage modifyvm "<nama-vm>" --natpf1 "ssh-lifeline,tcp,127.0.0.1,2222,,22"`.
5. Di VM: `git clone` repo (atau salin folder `bootstrap/` lewat `scp -P 2222 -r bootstrap adm@127.0.0.1:~`), lalu jalankan `00-base.sh` → `10-zerotier.sh <NETWORK_ID>` → `20-users.sh`. Setelah A1 mengotorisasi node, anggota lain bisa SSH lewat nama `.kel03.lab`.
6. Set hostname: `sudo hostnamectl set-hostname srv1-infra` (sesuaikan).

> Jika perlu clone VM (mis. membuat sandbox dari VM yang sudah berjalan): reset `machine-id`, host key SSH, dan **hapus `/var/lib/zerotier-one/identity.*`** sebelum clone.

### Kerangka Laporan Teknis

1. Latar belakang dan skenario
2. Rancangan arsitektur (diagram Mermaid, tabel keputusan + justifikasi, alasan memilih ZeroTier) → **K1**
3. Implementasi per layanan (ringkasan dari runbook tiap PJ) → **K2**
4. Keamanan dan hardening (bukti sebelum–sesudah) → **K3**
5. Monitoring, backup, DR, automasi → **K4**
6. Pengujian dan hasil (tabel uji: apa, cara, hasil, bukti)
7. Pembagian kerja dan kontribusi anggota (riwayat commit/PR, standup) → **K7**
8. Lampiran: inventaris, changelog, runbook, daftar port

Prinsip K5: *dapat direproduksi* — orang lain bisa membangun ulang hanya dari dokumen + repo.

### Standup Tertulis (tempel di chat setiap hari kerja)

```
[A?] Kemarin: ...
     Hari ini: ...
     Hambatan / butuh dari siapa: ...
```

## Yang Kamu Terima / Serahkan

| Dari/Ke | Isi |
|---|---|
| ➜ semua | Network ID, otorisasi node, skrip `bootstrap/`, repo (**akhir pekan 13**) |
| ◄ semua | Kunci publik, runbook, entri changelog, handoff note |
| ◄ A5 | Daftar port final & bukti hardening |
| ➜ dosen | Laporan final, repo, jadwal presentasi |

## Bukti untuk Demo & Dokumentasi

- Tangkapan *Members* ZeroTier Central (node, IP, status), `zerotier-cli peers` menunjukkan `DIRECT`.
- Diagram Mermaid v1 dan v2 (riwayat perubahan desain = nilai tambah K1).
- Riwayat commit, PR, dan standup sebagai bukti kerja sama (K7).
- Tabel pembagian kerja yang jujur (siapa mengerjakan apa).

## Pertanyaan yang Mungkin Muncul

- Apa itu ZeroTier dan bagaimana cara kerjanya (jaringan virtual, peer-to-peer, relay)? Mengapa bukan VPN biasa/port forwarding?
- Apa risiko keamanan ZeroTier dan bagaimana kalian mengendalikannya (private network, otorisasi node, firewall di tiap VM)?
- Mengapa 3 VM di 3 laptop berbeda? Apa titik kegagalan tunggal dan mitigasinya?
- Bagaimana kalian membagi kerja dan memastikan semua anggota paham seluruh sistem?
- Jika satu laptop host rusak, bagaimana urutan pemulihannya?

## Jebakan Umum

- Node baru tidak otorisasi → *ping* gagal padahal join berhasil.
- Rentang `192.168.56.0/24` bentrok dengan Host-Only VirtualBox atau LAN rumah.
- Clone VM yang sudah punya ZeroTier → identitas ganda.
- Network ID, token API, atau `ca.key` ter-commit ke repo.
- Mengubah desain tanpa memperbarui diagram dan inventaris.
- Menunggu pekan 15 untuk integrasi.
