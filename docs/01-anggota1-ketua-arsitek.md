# Anggota 1 — Ketua · Arsitek · Integrator · Admin ZeroTier & Git

**Nama:** Paksi Dwirangga  **Buddy:** Anggota 5 (Keamanan)
**VM:** tidak menjadi host (kamu admin jaringan dan repo) · **Rubrik utama:** K1, K5, K6, K7

Baca dulu `00-grand-design.md`. Kamu pemilik dokumen itu. Karena tim bekerja terpisah, **tugas terbesarmu adalah membuat semua orang bisa bekerja sendiri tanpa menunggu**: jaringan ZeroTier, skrip bootstrap, repo, dan aturan main yang jelas.

## Tujuan Akhir (hari presentasi)

- Jaringan ZeroTier `kel03-lab` berisi 9 node yang semuanya diotorisasi dan ber-IP sesuai tabel.
- Repo Git rapi dengan skrip `bootstrap/` yang membuat VM baru siap pakai dalam beberapa menit.
- Diagram Mermaid final, inventaris lengkap, laporan teknis terintegrasi.
- Tim berlatih demo minimal 2× sesuai mode demo yang disepakati.

## Tugas per Pekan

### Pekan 13 — Fondasi (semua anggota menunggu ini!)

- [x] Daftar akun ZeroTier Central (kamu satu-satunya admin). Buat jaringan `kel03-lab` **Private** dengan pengaturan dari grand design §4.1.
- [x] Verifikasi instal ZeroTier di Ubuntu 26.04 pada VM sandbox milikmu. Catat hasil dan fallback.
- [x] Buat repo Git privat `projectAkhir_kel3` dengan struktur dan `.gitignore` dari grand design §9; undang semua anggota.
- [x] Tulis skrip `bootstrap/00-base.sh`, `10-zerotier.sh`, `20-users.sh` (kerangka di bawah) dan uji di sandbox.
- [x] Kumpulkan kunci publik SSH semua anggota ke `keys/<nama>.pub` (lewat PR atau chat).
- [x] Bagikan Network ID lewat chat (bukan di repo publik); otorisasi node masuk dan beri nama + IP statis.
- [ ] Buat `docs/jadwal-host.md` bersama A2, A3, A6; buat papan tugas (GitHub Projects/Trello).
- [x] Gambar diagram arsitektur v1 dalam **Mermaid** (mulai dari grand design §3).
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
    C --> D["Konfigurasi DNS client<br/>setelah BIND9 siap"]
    D --> E["Tes: ping dan dig<br/>srv1.kel03.lab"]
    E -- "gagal" --> F["Cek: peers DIRECT atau RELAY,<br/>rentang IP bentrok, resolvectl status"]
    F --> E
```

### Setup ZeroTier Central (ringkas)

1. Buat jaringan → nama `kel03-lab`, **Access Control: Private**.
2. Gunakan subnet ZeroTier `10.202.210.0/24`. IP utama server ditetapkan manual; perubahan pool auto-assign dilakukan setelah koordinasi.
3. DNS internal: `kel03.lab`, server `10.202.210.11`. Custom DNS Central tidak tersedia; konfigurasi resolver dilakukan pada client setelah BIND9 aktif.
4. Untuk tiap node yang muncul di *Members*: centang **Auth**, isi nama (`srv1-infra`, `laptop-a2`, …) dan IP manual sesuai grand design §4.2.
5. Pastikan jumlah node ≤ batas paket (rencana 9 dari 10).

### Skrip Bootstrap Aktual

Gunakan skrip yang tersedia di repository, bukan menyalin kerangka lama.

```bash
sudo bash bootstrap/00-base.sh
sudo bash bootstrap/10-zerotier.sh <NETWORK_ID>
sudo bash bootstrap/20-users.sh
```

- `00-base.sh`: paket dasar, timezone dan chrony.
- `10-zerotier.sh`: instalasi, join dan konfigurasi ZeroTier.
- `20-users.sh`: validasi public key, pembuatan akun administrator,
  password interaktif, grup sudo dan sshusers, serta authorized_keys.
- Public key berasal dari folder `keys/`.
- Password setiap akun harus unik dan aman.
- Rotasi password sementara dan review keamanan dilakukan bersama A5.
- DNS internal dikonfigurasi terpisah setelah BIND9 siap.

### Membuat VM dari ISO (dipandu oleh tiap host)

1. VirtualBox → New → ISO Ubuntu Server 26.04 → *Skip unattended installation*.
2. **Adapter 1 = NAT saja** (tidak ada Host-Only). Disk dinamis sesuai grand design §5.
3. Installer: minimal install, centang **OpenSSH server**, buat user awal.
4. Tambah jalur darurat: `VBoxManage modifyvm "<nama-vm>" --natpf1 "ssh-lifeline,tcp,127.0.0.1,2222,,22"`.
5. Di VM: `git clone` repo (atau salin folder `bootstrap/` lewat `scp -P 2222 -r bootstrap adm@127.0.0.1:~`), lalu jalankan `00-base.sh` → `10-zerotier.sh <NETWORK_ID>` → `20-users.sh`. Setelah A1 mengotorisasi node, anggota lain bisa SSH lewat IP ZeroTier, atau nama `.kel03.lab` setelah DNS siap.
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
- Subnet awal `192.168.56.0/24` bentrok dengan Host-Only VirtualBox; subnet aktual adalah `10.202.210.0/24`.
- Clone VM yang sudah punya ZeroTier → identitas ganda.
- Network ID, token API, atau `ca.key` ter-commit ke repo.
- Mengubah desain tanpa memperbarui diagram dan inventaris.
- Menunggu pekan 15 untuk integrasi.
