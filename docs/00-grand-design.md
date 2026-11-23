# Grand Design — Proyek Akhir Administrasi Server (v2: ZeroTier, kerja terdistribusi)

**Skenario:** Infrastruktur TI Kampus / Sekolah Kecil — portal akademik mini + berbagi materi kuliah
**Kelompok:** kelXX (6 anggota) · **Platform:** VirtualBox · Ubuntu Server 26.04 LTS · **Jaringan lab:** ZeroTier · **Domain:** `kelXX.lab`

> Ganti semua `kelXX` dengan nomor kelompok asli, misalnya:
> `grep -rl kelXX . | xargs sed -i 's/kelXX/kel07/g'`

**Apa yang berubah dari v1:** anggota jarang bertemu dan bekerja sendiri-sendiri, jadi:

1. Jaringan lab = **ZeroTier** (bukan Host-only VirtualBox). Semua VM dan laptop anggota berada di satu jaringan virtual yang sama.
2. VM final **tersebar di laptop anggota** (satu VM per laptop host), bukan di satu laptop.
3. Cara kerja **asinkron**: sandbox lokal → Git + pull request → *promote* ke VM final lewat SSH. Pertemuan langsung tidak diperlukan.

---

## 1. Ringkasan Skenario

Sebuah kampus/sekolah kecil membutuhkan infrastruktur internal yang:

- punya **nama domain internal** sehingga layanan diakses lewat nama, bukan IP (DNS);
- menyediakan **portal akademik mini** lewat HTTPS (Web + Database);
- menyediakan **ruang berbagi materi & tugas** untuk dosen dan mahasiswa (NFS);
- **aman** (hardening), **terpantau** (monitoring + alert), dan **bisa dipulihkan** (backup + DR).

Pengguna: dosen/guru (mengunggah materi), mahasiswa/siswa (mengakses portal & materi), admin TI (kelompok kita).

## 2. Keputusan Desain

| Aspek | Pilihan | Alasan singkat |
|---|---|---|
| Platform | VirtualBox, **3 VM** di 3 laptop berbeda | Beban RAM per laptop ringan; tetap memenuhi 4 layanan |
| Jaringan lab | **ZeroTier** (private network) | Tanpa perlu bertemu/satu LAN; nama & alamat tetap seperti LK (`kelXX.lab`, `192.168.56.x`) |
| OS | Ubuntu Server 26.04 LTS | Pilihan kelompok (**slide menyebut 24.04 / Debian 12, konfirmasi dosen**) |
| Layanan 1 | DNS — BIND9 | Wajib; zona `kelXX.lab` + reverse zone |
| Layanan 2 | Web — Nginx + HTTPS | Wajib; CA internal (Let's Encrypt tidak bisa untuk `.lab`) |
| Layanan 3 | Database — PostgreSQL | Wajib; user privilege minimal, hanya localhost |
| Layanan 4 | File sharing — **NFSv4** | Pilihan kelompok; akses dibatasi per host |
| Container | Docker untuk aplikasi portal | Memenuhi syarat "boleh container", terdokumentasi |
| Monitoring | Prometheus + Alertmanager + Grafana | Sesuai standar minimum |
| Backup | Skrip + systemd timer harian, rsync ke srv3, salinan ke-3 ke laptop lain | Aturan 3-2-1 (tiap salinan di laptop berbeda) |
| Automasi | Ansible (playbook idempoten) + skrip shell `set -euo pipefail` | Juga jadi alat *promote* ke VM final |

## 3. Diagram

### 3.1 Arsitektur

```mermaid
flowchart TB
    subgraph ZT["ZeroTier private network kelXX-lab · 192.168.56.0/24"]
        direction TB
        subgraph HOST1["Laptop A2 · host srv1"]
            S1["srv1-infra · .11<br/>BIND9 · NFSv4 server<br/>node_exporter"]
        end
        subgraph HOST2["Laptop A3 · host srv2"]
            S2["srv2-app · .12<br/>Nginx HTTPS · Docker portal<br/>PostgreSQL · NFS client<br/>node_exporter"]
        end
        subgraph HOST3["Laptop A6 · host srv3"]
            S3["srv3-ops · .13<br/>Prometheus · Alertmanager · Grafana<br/>Repo backup · Ansible<br/>node_exporter"]
        end
        subgraph HOST4["Laptop A4"]
            BK3["Salinan ke-3 backup"]
        end
        ADM["Laptop semua anggota · .101 sampai .106<br/>SSH · Browser · Git"]
    end

    S2 -- "DNS 53" --> S1
    S2 -- "NFSv4 2049" --> S1
    S3 -- "scrape 9100" --> S1
    S3 -- "scrape 9100" --> S2
    S1 -- "backup rsync/SSH" --> S3
    S2 -- "backup rsync/SSH" --> S3
    BK3 -- "tarik backup rsync/SSH" --> S3
    ADM -- "SSH 22 · HTTPS 443 · Grafana 3000" --> S2
```

Tiap VM punya satu NIC **NAT** (hanya untuk internet/`apt`). Semua lalu lintas lab lewat interface ZeroTier (`zt…`) di dalam VM.

### 3.2 Urutan Ketergantungan Layanan

```mermaid
flowchart LR
    ZT["ZeroTier + VM dasar"] --> DNS["DNS BIND9"]
    DNS --> NFS["NFSv4"]
    DNS --> DB["PostgreSQL"]
    DB --> WEB["Web + Docker"]
    NFS --> WEB
    WEB --> MON["Monitoring"]
    DB --> BK["Backup + DR"]
    MON --> HARD["Hardening final"]
    BK --> HARD
```

### 3.3 Alur Permintaan Pengguna

```mermaid
sequenceDiagram
    participant U as Laptop anggota (ZeroTier)
    participant D as srv1 BIND9
    participant N as srv2 Nginx 443
    participant A as Docker portal 127.0.0.1:8000
    participant P as PostgreSQL localhost
    participant F as srv1 NFS
    U->>D: Resolve portal.kelXX.lab
    D-->>U: 192.168.56.12
    U->>N: HTTPS portal.kelXX.lab
    N->>A: proxy_pass
    A->>P: SELECT (user portal_app)
    P-->>A: data mahasiswa
    A-->>N: HTML
    N-->>U: halaman portal
    U->>N: GET /materi/
    N->>F: baca /mnt/materi (NFSv4)
    N-->>U: daftar materi
```

## 4. Jaringan ZeroTier

### 4.1 Pengaturan Jaringan (dikelola A1 di ZeroTier Central)

| Pengaturan | Nilai |
|---|---|
| Nama jaringan | `kelXX-lab` |
| Access Control | **Private** (setiap node harus diotorisasi A1) |
| Managed route | `192.168.56.0/24` (LAN). Sama dengan skema LK |
| IP | Atur **manual per node** (tabel di bawah); nonaktifkan auto-assign atau batasi pool ke `.200–.254` |
| DNS (Central) | Search domain `kelXX.lab`, server `192.168.56.11` |
| Di tiap node | `sudo zerotier-cli set <NETWORK_ID> allowDNS=1` (Windows/macOS: centang *Allow DNS*) |

Network ID dibagikan lewat chat kelompok, bukan di repo publik. Nama menu di ZeroTier Central bisa berubah; yang penting nilai di atas.

### 4.2 Alokasi Alamat

| Node | IP ZeroTier | Keterangan |
|---|---|---|
| `srv1-infra` | 192.168.56.11 | VM, host: laptop A2 |
| `srv2-app` | 192.168.56.12 | VM, host: laptop A3 |
| `srv3-ops` | 192.168.56.13 | VM, host: laptop A6 |
| Laptop A1 … A6 | 192.168.56.101 … .106 | Laptop anggota (admin jarak jauh) |

### 4.3 Batas Paket Gratis

Paket gratis ZeroTier saat ini memberi **10 perangkat**. Rencana kita memakai **9 node** (6 laptop + 3 VM), sisa 1. Karena itu:

- **VM sandbox tidak didaftarkan** ke ZeroTier.
- Hapus node lama/tidak terpakai dari Central.
- Cek ulang batas di halaman harga ZeroTier saat mendaftar, karena aturan paket bisa berubah.

### 4.4 Hal yang Perlu Diwaspadai

| Masalah | Penjelasan / solusi |
|---|---|
| **Bentrok rentang IP** | VirtualBox Host-Only bawaan memakai `192.168.56.1/24`. Nonaktifkan adapter *VirtualBox Host-Only Ethernet* di laptop anggota (kita tidak memakainya). Bila LAN rumah anggota kebetulan `192.168.56.x`, ganti seluruh rentang lab (lihat §16) |
| **Identitas ZeroTier ganda** | Jangan meng-*clone* VM yang sudah punya ZeroTier (identitas sama → bentrok). Instal ZeroTier **setelah** VM dibuat, atau hapus `/var/lib/zerotier-one/identity.*` sebelum clone |
| **Layanan mengikat ke IP ZeroTier** | Interface `zt…` baru muncul setelah boot. Pakai `listen-on { any; }` di BIND dan batasi lewat ACL + firewall, jangan `listen-on` IP spesifik |
| **Koneksi lewat relay (lambat)** | Cek `sudo zerotier-cli peers`: kolom path harus `DIRECT`. Jika `RELAY`, NFS dan backup terasa lambat |
| **Laptop host tidur/mati** | VM ikut mati dan alert `InstanceDown` menyala. Atur host agar tidak sleep selama jam kerja dan saat demo |
| **Ubuntu 26.04** | Dukungan paket ZeroTier untuk rilis ini **belum diverifikasi**. Jika skrip instal gagal, pakai repo paket terdekat yang didukung atau instal biner resmi, lalu catat di changelog |

## 5. VM

| VM | Hostname | IP ZeroTier | Host (pemilik laptop) | RAM | vCPU | Disk |
|---|---|---|---|---|---|---|
| srv1 | `srv1-infra` | 192.168.56.11 | A2 | 1 GB | 1 | 20 GB (dinamis) |
| srv2 | `srv2-app` | 192.168.56.12 | A3 | 2 GB | 2 | 25 GB |
| srv3 | `srv3-ops` | 192.168.56.13 | A6 | 2 GB | 2 | 30 GB (backup + metrik) |

**VirtualBox:** hanya **Adapter 1 = NAT**. Tambahkan *port forwarding* lokal sebagai **jalur darurat** milik host:

```bash
VBoxManage modifyvm "srv1-infra" --natpf1 "ssh-lifeline,tcp,127.0.0.1,2222,,22"
# lalu dari laptop host sendiri: ssh -p 2222 adm-nama@127.0.0.1
```

Port 2222 hanya terikat ke `127.0.0.1` laptop host, jadi tidak terbuka ke jaringan mana pun. Jalur ini menyelamatkan saat ZeroTier atau firewall salah konfigurasi (anggota lain tidak punya konsol VirtualBox ke VM di laptop host).

Jaringan di dalam VM: NIC NAT memakai DHCP (internet). Alamat lab datang dari ZeroTier (`192.168.56.x` sesuai tabel §4.2), bukan dari netplan.

## 6. Rencana Rekaman DNS (zona `kelXX.lab`)

| Nama | Tipe | Nilai |
|---|---|---|
| `ns1`, `srv1`, `file` | A | 192.168.56.11 |
| `srv2`, `www`, `portal`, `db` | A | 192.168.56.12 |
| `srv3`, `mon`, `backup` | A | 192.168.56.13 |
| `grafana` | CNAME | `mon` |
| reverse `56.168.192.in-addr.arpa` | PTR | .11, .12, .13 sesuai nama utama |

## 7. Matriks Firewall (UFW: default deny incoming)

Semua akses lab datang lewat ZeroTier, sehingga sumber `192.168.56.0/24` berarti "hanya node yang diotorisasi A1".

| Ke | Port | Dari | Keterangan |
|---|---|---|---|
| semua VM | 22/tcp | 192.168.56.0/24 | SSH (hanya kunci) |
| semua VM | 22/tcp | 10.0.2.2 | **Jalur darurat** NAT dari laptop host sendiri |
| srv1 | 53/tcp+udp | 192.168.56.0/24 | DNS |
| srv1 | 2049/tcp | 192.168.56.12 | NFSv4 (hanya srv2) |
| srv2 | 80, 443/tcp | 192.168.56.0/24 | Web |
| srv2 | 5432, 8000 | — (hanya localhost) | DB & app tidak dibuka |
| srv3 | 3000/tcp | 192.168.56.0/24 | Grafana |
| srv3 | 9090, 9093 | localhost saja (boleh dibuka sementara untuk demo) | Prometheus, Alertmanager |
| srv1, srv2 | 9100/tcp | 192.168.56.13 | node_exporter |
| semua VM | 9993/udp | — | ZeroTier (opsional; hanya jika koneksi tidak `DIRECT`) |

Pemilik aturan akhir: **Anggota 5**. Anggota lain wajib melaporkan setiap port baru.

## 8. Akun, Kunci, dan Rahasia

- Satu akun sudo **per anggota** di tiap VM (`adm-<nama>`), dibuat otomatis dari `keys/<nama>.pub` oleh skrip `bootstrap/20-users.sh`.
- Kunci SSH: `ssh-keygen -t ed25519`. **Kunci publik** masuk repo (`keys/`). **Kunci privat, password, `.env`, `ca.key`, token API ZeroTier TIDAK boleh masuk repo.**
- Password layanan disimpan di password manager kelompok (cek batas anggota pada paket gratisnya) atau berkas KeePassXC di penyimpanan cloud privat. Dokumentasi hanya menulis "lihat password manager".
- Config SSH di laptop tiap anggota (`~/.ssh/config`):

```
Host srv1
  HostName srv1.kelXX.lab
Host srv2
  HostName srv2.kelXX.lab
Host srv3
  HostName srv3.kelXX.lab
Host srv1 srv2 srv3
  User adm-nama
  IdentityFile ~/.ssh/id_ed25519
```

## 9. Struktur Repositori Git (privat)

```
proyek-kelXX/
├── README.md              # ringkasan + cara baca repo
├── .gitignore             # *.key, .env, *.pem, vault-pass, *.dump, *.tgz
├── bootstrap/             # skrip menyiapkan VM baru (A1)
│   ├── 00-base.sh
│   ├── 10-zerotier.sh
│   └── 20-users.sh
├── docs/
│   ├── 00-grand-design.md
│   ├── inventaris.md      # host, IP, layanan, versi (A1)
│   ├── jadwal-host.md     # jam laptop host online
│   ├── runbook-*.md       # satu per layanan (tiap PJ)
│   ├── dr-plan.md         # (A4)
│   ├── hardening.md       # (A5)
│   ├── monitoring.md      # (A6)
│   └── changelog.md       # semua anggota
├── keys/                  # hanya kunci publik
├── dns/  nfs/  web/  db/  hardening/  monitoring/  backup/
└── ansible/
```

## 10. Pembagian Tugas

| # | Peran | VM yang dipegang | Tanggung jawab inti | Rubrik utama | Buddy |
|---|---|---|---|---|---|
| 1 | Ketua · Arsitek · Integrator · **Admin ZeroTier & Git** | — (admin semua) | ZeroTier Central, skrip bootstrap, repo, diagram, inventaris, integrasi, laporan, koordinasi | K1, K5, K6, K7 | A5 |
| 2 | DNS & NFS | **host srv1** | BIND9, NFSv4 + client mount di srv2 | K2 | A3 |
| 3 | Web & Container | **host srv2** | Nginx, HTTPS, Docker portal | K2, K3 | A2 |
| 4 | Database, Backup & DR | tamu di srv2, srv1, srv3 | PostgreSQL least-privilege, backup, restore test, DR plan, salinan ke-3 | K2, K4 | A6 |
| 5 | Keamanan & Hardening | tamu di semua VM | UFW, SSH kunci, fail2ban, audit, prosedur perubahan aman | K3 | A1 |
| 6 | Monitoring & Automasi | **host srv3** | Prometheus, Alertmanager, Grafana, Ansible | K4 | A4 |

**Host** = menyediakan laptop + VirtualBox untuk VM itu, membuat VM dari ISO, menjalankan `bootstrap/`, dan menjaga VM tetap online sesuai `docs/jadwal-host.md`. **Tamu** = mengerjakan komponennya lewat SSH ke VM tersebut.

**Aturan buddy:** tiap anggota harus bisa menjelaskan konsep dasar komponen buddy-nya karena **setiap anggota bisa ditanya saat Q&A**.

**Kontrak antaranggota (agar tidak saling menunggu):**

| Dari | Ke | Isi |
|---|---|---|
| A1 | semua | Network ID ZeroTier + otorisasi node + skrip `bootstrap/` + kunci publik terkumpul (akhir pekan 13) |
| A2 | A3, A4, A6 | DNS jalan + zona final; share NFS siap di-mount |
| A4 | A3 | DB `portal`, user `portal_app`, skema + data contoh (kredensial lewat password manager) |
| A4 | A6 | Skrip backup menulis metrik `backup_last_success_timestamp_seconds` (textfile collector) |
| A5 | semua | Daftar port → aturan UFW final |
| A6 | A5 | Playbook Ansible menjalankan baseline (node_exporter, sysctl, paket) |

### Jadwal Ketersediaan Host (isi di `docs/jadwal-host.md`)

| VM | Host | Hari/jam laptop online (WIB) | Kontak darurat |
|---|---|---|---|
| srv1 | A2 | | |
| srv2 | A3 | | |
| srv3 | A6 | | |

## 11. Cara Kerja Terdistribusi (Asinkron)

```mermaid
flowchart LR
    A["Sandbox lokal<br/>VM NAT, tanpa ZeroTier"] --> B["Skrip dan konfigurasi di Git<br/>branch + pull request"]
    B --> C{"Review buddy<br/>maks 24 jam"}
    C -- "perlu perbaikan" --> A
    C -- "setuju" --> D["Umumkan di chat<br/>+ catat changelog"]
    D --> E["Promote ke VM final<br/>SSH lewat ZeroTier"]
    E --> F{"Tes lulus?"}
    F -- "ya" --> G["Bukti + runbook diperbarui"]
    F -- "tidak" --> H["Rollback<br/>timer atau snapshot host"]
    H --> A
```

**Prinsip**

1. **Sandbox dulu.** Tiap anggota punya VM sandbox lokal (Ubuntu 26.04, NAT saja) untuk mencoba komponennya. Sandbox tidak didaftarkan ke ZeroTier.
2. **Git = sumber kebenaran.** Semua konfigurasi dan skrip tersimpan sebagai file. Perubahan langsung di VM final yang tidak ada di Git dianggap belum selesai.
3. **Promote berulang.** Skrip harus bisa dijalankan ulang (idempoten) agar VM final bisa dibangun ulang dari repo.
4. **Perubahan di VM milik orang lain:** umumkan di chat, siapkan *rollback* (lihat dokumen A5), catat di `changelog.md`.
5. **Komunikasi:** standup tertulis harian (3 baris: sudah, rencana, hambatan). Panggilan video 30 menit per pekan bersifat opsional untuk sinkronisasi gerbang.
6. **Serah-terima (handoff note)** di setiap PR: apa yang dibuat, cara uji, apa yang dibutuhkan orang berikutnya.

## 12. Jadwal dan Gerbang (Gate)

```mermaid
flowchart LR
    P13["Pekan 13<br/>ZeroTier, VM dasar, DNS<br/>repo + bootstrap"] --> G1{{"G1: semua node saling ping<br/>nama kelXX.lab ter-resolve"}}
    G1 --> P14["Pekan 14<br/>Web HTTPS ke DB, NFS<br/>hardening, backup pertama"]
    P14 --> G2{{"G2: 4 layanan terintegrasi<br/>backup pertama sukses"}}
    G2 --> P15["Pekan 15<br/>Monitoring, alert, DR drill<br/>Ansible, dokumentasi, latihan"]
    P15 --> G3{{"G3 H-3: feature freeze<br/>backup 3 hari berturut-turut<br/>restore teruji · 2x dry-run"}}
    G3 --> DEMO(["Presentasi"])
```

> Pekan 16 = EAS. Backup dan monitoring butuh waktu untuk diuji, jadi mulai di pekan 14.

## 13. Pemetaan ke Rubrik

| Kode | Bobot | Bukti yang kita siapkan | PJ |
|---|---|---|---|
| K1 Rancangan arsitektur | 20% | Diagram mermaid, tabel keputusan + alasan (dokumen ini), inventaris | A1 |
| K2 Implementasi layanan | 20% | 4 layanan live: `dig`, HTTPS + data DB, mount NFS | A2, A3, A4 |
| K3 Keamanan | 15% | UFW deny, SSH kunci, fail2ban ban live, nmap/Lynis sebelum-sesudah, ZeroTier private | A5 (+A3) |
| K4 Monitoring/backup/automasi | 15% | Alert menyala live, timer backup + restore, `ansible-playbook` 2× (`changed=0`) | A4, A6 |
| K5 Dokumentasi | 10% | Laporan, runbook, DR plan, changelog, repo rapi | semua; A1 integrasi |
| K6 Presentasi | 10% | Skrip demo, latihan, Q&A | semua |
| K7 Kerja sama | 10% | Riwayat commit/PR, standup tertulis, papan tugas | A1 |

## 14. Presentasi dan Demo

**Pilih mode demo sedini mungkin** (konfirmasi format presentasi ke dosen: daring atau tatap muka):

| Mode | Cara | Catatan |
|---|---|---|
| **A. Daring** | Setiap pembicara tampil dari laptop sendiri (SSH/browser via ZeroTier); host VM menjaga laptop online | Paling sesuai kondisi kelompok; uji koneksi `DIRECT` |
| **B. Tatap muka, 3 laptop host** | Tiga host membawa laptop; semua join ZeroTier via hotspot/Wi-Fi kampus | Jika UDP diblokir, ZeroTier memakai relay dan melambat |
| **C. Konsolidasi** | Ekspor VM ke `.ova`, jalankan di satu laptop | **Satu identitas ZeroTier = satu VM aktif**; matikan VM asli sebelum menyalakan salinan |

Urutan demo 15 menit (dalam mode apa pun):

| Menit | Pembicara | Isi |
|---|---|---|
| 0:00–1:30 | A1 | Skenario, arsitektur, alasan rancangan (termasuk ZeroTier) |
| 1:30–3:30 | A2 | `dig` forward/reverse; mount NFS; tulis ke share rw, gagal di share ro |
| 3:30–5:30 | A3 | `https://portal.kelXX.lab` (gembok valid), redirect 80→443, data dari DB |
| 5:30–8:00 | A4 | User DB privilege minimal; hapus data → **restore live** dari backup; RTO/RPO |
| 8:00–10:30 | A5 | Serangan SSH gagal → `fail2ban-client status sshd` menunjukkan IP terblokir; `ufw status`; nmap |
| 10:30–13:30 | A6 | Dashboard Grafana; matikan exporter/isi CPU → **alert muncul**; `ansible-playbook` (`changed=0`) |
| 13:30–15:00 | A1 | Rencana DR, pembagian kerja, penutup |

## 15. Risiko dan Mitigasi

| Risiko | Mitigasi |
|---|---|
| Terkunci dari SSH setelah UFW/SSH hardening (tanpa konsol VirtualBox) | Uji di sandbox dulu; **timer rollback otomatis**; jalur darurat NAT `127.0.0.1:2222` milik host; snapshot oleh host |
| Laptop host offline saat anggota lain bekerja | Jadwal ketersediaan host; sandbox untuk pekerjaan di luar jam host |
| Laptop host rusak/hilang | Backup di laptop lain; bangun ulang VM dari `bootstrap/` + Ansible + restore (dicatat di DR plan) |
| ZeroTier lewat relay (lambat) atau UDP diblokir jaringan | Cek `zerotier-cli peers`; buka 9993/udp; uji koneksi sebelum demo |
| Batas 10 perangkat ZeroTier terlampaui | Rencana 9 node; sandbox tidak didaftarkan; hapus node basi |
| Bentrok rentang IP `192.168.56.0/24` | Nonaktifkan Host-Only VirtualBox; alternatif rentang di §16 |
| Paket/repo (termasuk ZeroTier) belum mendukung Ubuntu 26.04 | Cek sejak pekan 13; fallback biner resmi/Docker atau Ubuntu 24.04 (sesuai slide) |
| Konfigurasi menyimpang antara sandbox dan VM final | Semua lewat Git + skrip idempoten; larang perubahan manual tanpa catatan |
| Kredensial atau token bocor ke repo | `.gitignore` ketat; cek `git log -p \| grep -i -E 'password\|token'` sebelum final |
| Anggota berhalangan | Sistem buddy + runbook yang dapat direproduksi |

## 16. Hal yang Masih Perlu Dikonfirmasi / Diisi

- [ ] Konfirmasi dosen: Ubuntu **26.04** diperbolehkan (slide: 24.04 / Debian 12).
- [ ] Konfirmasi dosen: format presentasi (daring/tatap muka) dan apakah VM boleh tersebar di beberapa laptop.
- [ ] Nomor kelompok (`kelXX`) dan nama 6 anggota pada tabel peran.
- [ ] Verifikasi instal ZeroTier di Ubuntu 26.04 (A1, pekan 13).
- [ ] Jadwal ketersediaan host (`docs/jadwal-host.md`).
- [ ] Nilai RTO/RPO final (usulan: RPO 24 jam, RTO 60 menit; RTO mencakup re-join ZeroTier).
- [ ] Cadangan rentang jaringan bila bentrok: `10.147.56.0/24` (ganti dengan `sed -i 's/192\.168\.56\./10.147.56./g'` di seluruh repo, dan beri tahu dosen karena slide menyebut `192.168.56.x`).

## 17. Konvensi

- **Changelog** (`docs/changelog.md`): `YYYY-MM-DD | anggota | server | perubahan | alasan`.
- Semua skrip shell: `#!/usr/bin/env bash` + `set -euo pipefail`, lulus `shellcheck`.
- Setiap perubahan konfigurasi: edit di Git → review → promote → catat di changelog.
- Zona waktu `Asia/Jakarta` di semua server (chrony untuk sinkronisasi).
- Semua diagram memakai **Mermaid** (render otomatis di GitHub/GitLab dan banyak editor Markdown).
