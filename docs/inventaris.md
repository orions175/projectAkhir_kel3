# Inventaris Infrastruktur Kelompok 03

Pembaruan: 7 Desember 2026

## Jaringan

- Platform: VirtualBox dan Ubuntu Server 26.04 LTS
- ZeroTier: kel03-lab (Private)
- Subnet: 10.202.210.0/24
- Domain internal: kel03.lab
- DNS target: 10.202.210.11
- Reverse zone: 210.202.10.in-addr.arpa

## Inventaris Server

| Hostname | IP Utama | Host | Target RAM | Target vCPU | Target Disk | Layanan |
|---|---|---|---|---|---|---|
| srv1-infra | 10.202.210.11 | Erlan | 1 GB | 1 | 20 GB | DNS, NFS |
| srv2-app | 10.202.210.12 | Mufid | 2 GB | 2 | 25 GB | Nginx, Docker, PostgreSQL |
| srv3-ops | 10.202.210.13 | Alva | 2 GB | 2 | 30 GB | Monitoring, Backup, Ansible |

Spesifikasi di atas merupakan target grand design.
Layanan masih dalam tahap implementasi dan validasi.

## Inventaris Laptop Anggota

| Anggota | Nama | IP ZeroTier | Peran |
|---|---|---|---|
| A1 | Paksi | 10.202.210.120 | Ketua, Arsitek, Integrator |
| A2 | Erlan | Belum dicatat | DNS dan NFS |
| A3 | Mufid | 10.202.210.80 | Web dan Container |
| A4 | Rio | 10.202.210.209 | Database, Backup dan DR |
| A5 | Dimas | 10.202.210.189 | Keamanan dan Hardening |
| A6 | Alva | 10.202.210.26 | Monitoring dan Automasi |

## Akun Administrator

- adm-paksi
- adm-erlan
- adm-mufid
- adm-rio
- adm-dimas
- adm-alva

Public key tersedia pada direktori keys/.
Private key dan password tidak disimpan di repository.

## Validasi Akses Anggota 1

| Server | Ping | SSH Public Key | Sudo |
|---|---|---|---|
| srv1-infra | Berhasil | Berhasil | Berhasil |
| srv2-app | Berhasil | Berhasil | Berhasil |
| srv3-ops | Berhasil | Berhasil | Berhasil |

Pengujian akses anggota lain masih perlu dikonfirmasi.

## Catatan

- Subnet awal 192.168.56.0/24 diganti karena konflik
  dengan VirtualBox Host-Only.
- Sandbox A1 telah di-deauthorize dari ZeroTier.
- Sandbox Dimas masih menggunakan 10.202.210.162.
- IP tambahan srv1: 10.202.210.161.
- IP tambahan srv2: 10.202.210.112.
- IP tambahan srv3: 10.202.210.33.
- IP tambahan dipertahankan sementara sampai migrasi selesai.
- Pool auto-assign saat ini .1-.254.
- Target pool .200-.254 belum diterapkan.
- Custom DNS Central tidak tersedia pada paket yang digunakan.
- Konfigurasi DNS dilakukan pada client setelah BIND9 siap.
