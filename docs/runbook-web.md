# Runbook Web Server — PAKSI

**Proyek:** Administrasi Server, Kelompok 03  
**Penanggung jawab:** A3 — Web, Docker, VM srv2-app  
**Pembaruan:** 8 Desember 2026  
**Status:** Implementasi web dan recovery lokal teruji; integrasi DB/NFS akhir masih tertunda.  
**Baseline kode teruji:** branch `Anggota-3`, commit `50209b7`.

## 1. Arsitektur dan inventaris

PAKSI (Portal Akademik dan Sistem Informasi) berjalan pada Ubuntu Server 26.04 LTS, host `srv2-app`. Nginx menangani TLS dan meneruskan request ke Gunicorn/Flask dalam Docker dengan `network_mode: host`. PostgreSQL berada pada host yang sama. Akses berkas materi dilayani Nginx melalui NFS dari srv1-infra.

| Komponen | Alamat / konfigurasi |
|---|---|
| srv1-infra (A2) | 10.202.210.11 — DNS dan NFS |
| srv2-app (A3/A4) | 10.202.210.12 — Web dan PostgreSQL |
| srv3-ops (A6) | 10.202.210.13 — Monitoring |
| ZeroTier | kel03-lab, 10.202.210.0/24, network ID `8d1c312afa59d589` |
| Domain | `portal.kel03.lab`, `www.kel03.lab` |
| Nginx | TCP 80 (redirect 301), 443 (HTTPS) |
| Gunicorn | 127.0.0.1:8000 |
| PostgreSQL 18.6 | 127.0.0.1:5432; saat ini juga listen di 10.202.210.12:5432, perlu koordinasi A4/A5 |
| Docker Engine / Compose / Buildx | 29.1.3 / 2.40.3 / 0.30.1 (versi instalasi awal) |
| Gunicorn | 27.0.1, pengguna non-root `appuser` |
| Container / restart policy | `web-portal-1` / `unless-stopped` |
| NFS materi | 10.202.210.11:/srv/nfs/materi -> /mnt/nfs/materi (ro) |
| NFS tugas | 10.202.210.11:/srv/nfs/tugas -> /mnt/nfs/tugas (rw, tidak dipublikasikan) |

Alur: browser → DNS/ZeroTier → Nginx HTTPS → Gunicorn/Flask → PostgreSQL. Request `/materi/` dilayani langsung Nginx melalui NFS; `/materi` adalah halaman aplikasi PAKSI.

## 2. Akses administrasi

Dari PowerShell Windows, akses lokal NAT VirtualBox:

```powershell
ssh -i "$HOME\.ssh\id_ed25519_kel03" -p 2224 adm-mufid171@127.0.0.1
```

Akses antaranggota memakai akun dan public key masing-masing melalui ZeroTier. Jangan membagikan private key atau password. SSH NAT harus tetap tersedia sebagai jalur pemulihan sebelum mengubah firewall.

Di Ubuntu:

```bash
cd ~/projectAkhir_kel3
git status
git branch --show-current
```

Branch kerja A3 adalah `Anggota-3`; penggabungan ke main dikoordinasikan A1.

## 3. Lokasi konfigurasi dan sumber

| Lokasi | Keterangan |
|---|---|
| `web/app/` | Flask, Dockerfile, requirements, templates, static |
| `web/docker-compose.yml` | Definisi service portal |
| `web/.env.example` | Template konfigurasi tanpa password |
| `web/.env` | Kredensial lokal, mode 600, diabaikan Git |
| `web/nginx/portal-proxy.conf` | Konfigurasi Nginx aktif yang bersumber dari repo |
| `/etc/nginx/sites-available/portal` | Konfigurasi terpasang, symlink pada sites-enabled |
| `/etc/nginx/portal.bak-pre-proxy` | Cadangan konfigurasi HTTPS statis |
| `/etc/ssl/kel03/` | Sertifikat server, private key server, root CA publik |
| `web/nfs/fstab.conf` | Referensi konfigurasi mount NFS |
| `/etc/fstab` | Konfigurasi automount aktual |
| `web/systemd/kel03-split-dns.service` | Referensi split DNS |
| `/var/log/nginx/portal-{access,error}.log` | Log web |

Root CA private key disimpan terpisah di perangkat penerbit CA, bukan di repo maupun server. Jangan menyalin kredensial ke log atau screenshot.

## 4. Pemeriksaan operasional rutin

```bash
uptime
sudo systemctl is-active nginx docker postgresql zerotier-one kel03-split-dns.service
sudo pg_lsclusters
cd ~/projectAkhir_kel3/web
sudo docker compose ps
sudo docker compose logs --tail=30 portal
sudo ss -lntp '( sport = :80 or sport = :443 or sport = :8000 or sport = :5432 )'
df -h / /var /home
free -h
```

Gunakan target filesystem lokal agar pemeriksaan disk tidak ikut mengakses NFS yang sedang tidak tersedia.

```bash
curl -sS --max-time 10 http://127.0.0.1:8000/health
curl -I --max-time 10 --resolve portal.kel03.lab:80:127.0.0.1 http://portal.kel03.lab/
curl -I --max-time 10 --cacert ~/ca/ca.crt --resolve portal.kel03.lab:443:127.0.0.1 https://portal.kel03.lab/
```

Root CA pada contoh berada di `~/ca/ca.crt` milik operator; gunakan salinan publik yang telah diverifikasi jika menjalankan dari akun lain. Jangan memakai `curl -k` sebagai bukti validasi TLS.

```bash
for path in / /mahasiswa /matakuliah /krs /materi /health /health/db /static/portal.css /static/portal.js /static/icons.svg; do
  printf '%-25s ' "$path"
  curl -sS -o /dev/null -w '%{http_code}\n' --max-time 10 \
    --cacert ~/ca/ca.crt --resolve portal.kel03.lab:443:127.0.0.1 \
    "https://portal.kel03.lab$path"
done
```

Target PAKSI v2: endpoint publik dan health check HTTP 200. Endpoint mahasiswa, KRS, profil, dan admin mengembalikan HTTP 302 untuk pengunjung tanpa sesi login. Tes dengan `--resolve` tidak membuktikan DNS atau ZeroTier antarserver.

## 5. Deploy ulang aplikasi

Koordinasikan maintenance dengan anggota lain. Pastikan branch dan perubahan sudah ditinjau, lalu gunakan commit yang disetujui. Jangan pull/merge main tanpa koordinasi.

```bash
cd ~/projectAkhir_kel3
git status
git log -1 --oneline
git check-ignore -v web/.env
cd web
sudo docker compose config --quiet
sudo docker compose build
sudo docker compose up -d
sudo docker compose ps
sudo docker compose logs --tail=50 portal
curl --max-time 10 http://127.0.0.1:8000/health
```

Jika build gagal, jangan lanjutkan deployment. Jika deployment gagal, periksa log, kembalikan kode aplikasi ke versi teruji melalui Git (simpan perubahan terlebih dahulu), lalu build dan deploy ulang. Jangan menghapus database, volume milik layanan lain, atau `.env`.

Perubahan Nginx: buat cadangan konfigurasi aktif terlebih dahulu, pasang konfigurasi repo yang telah ditinjau, jalankan `sudo nginx -t`, lalu `sudo systemctl reload nginx` hanya jika valid. Jika validasi gagal, pulihkan file cadangan sebelum reload.

## 6. Pemulihan layanan

### Manual recovery

Hanya lakukan simulasi dalam jendela pemeliharaan. Nginx tetap aktif selama backend dihentikan.

```bash
cd ~/projectAkhir_kel3/web
sudo docker compose stop portal
sudo docker compose ps -a
sudo systemctl is-active nginx
curl -I --max-time 10 --cacert ~/ca/ca.crt --resolve portal.kel03.lab:443:127.0.0.1 https://portal.kel03.lab/
sudo tail -n 10 /var/log/nginx/portal-error.log
sudo docker compose start portal
sudo docker compose ps
curl --max-time 10 http://127.0.0.1:8000/health
```

Hasil: 200 sebelum stop, 502 ketika backend berhenti, 200 setelah start. `unless-stopped` tidak memulai ulang container yang sengaja dihentikan; pulihkan secara manual.

### Automatic restart akibat crash

Pengujian 8 Desember 2026 telah dilakukan dengan SIGKILL terhadap PID utama Gunicorn yang diverifikasi melalui Docker inspect dan ps (bukan layanan lain). Jangan mengulang kecuali diperlukan dan disetujui. Bukti: restart count 0 → 1, PID 7781 → 7988, exit code 137, event die 04:05:49.376896921 WIB, event start 04:05:50.228898573 WIB. Selisih sekitar 0,852 detik merupakan waktu antar-event Docker, bukan SLA atau pengukuran waktu sampai HTTP siap.

Pemeriksaan tanpa menghentikan layanan:

```bash
sudo docker inspect web-portal-1 --format='Policy: {{.HostConfig.RestartPolicy.Name}} | Status: {{.State.Status}} | Restart Count: {{.RestartCount}} | PID: {{.State.Pid}}'
```

### Reboot VM

Koordinasikan dengan A2/A4/A5/A6 dan pastikan tidak ada operasi DB/backup/NFS aktif. Jangan menghentikan container secara manual sebelum tes autostart. Setelah reboot, login kembali melalui NAT atau ZeroTier, periksa `uptime`, status unit, cluster DB, `docker compose ps`, port, dan endpoint seperti bagian 4 tanpa start manual.

Hasil 8 Desember 2026: lima unit aktif, cluster 18/main online, container otomatis Up 5 menit, seluruh endpoint aplikasi dan aset 200, DB health 503 sesuai mode demo.

## 7. Sertifikat HTTPS: penerbitan, distribusi dan perpanjangan

Sertifikat server mencakup SAN `portal.kel03.lab` dan `www.kel03.lab`. TLS 1.2 dan 1.3 aktif; TLS 1.1 ditolak pada pengujian awal. Sertifikat server saat penerbitan berlaku sampai 8 Desember 2027; root CA sampai 11 Maret 2029. Verifikasi kembali tanggal aktual:

```bash
sudo openssl x509 -in /etc/ssl/kel03/portal.crt -noout -subject -issuer -dates -ext subjectAltName
sudo openssl x509 -in /etc/ssl/kel03/ca.crt -noout -fingerprint -sha256
sudo openssl x509 -in /etc/ssl/kel03/portal.crt -checkend 2592000 -noout
```

Perpanjangan server (prosedur saat diperlukan, belum diuji sebagai siklus renewal): buat private key baru dan CSR di direktori aman server, kirim hanya CSR ke operator CA, lalu tanda tangani di perangkat CA menggunakan root key yang terenkripsi. Contoh pembuatan CSR pada Ubuntu:

```bash
umask 077
mkdir -p ~/portal-renewal
cd ~/portal-renewal
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out portal.key
openssl req -new -key portal.key -out portal.csr -subj '/CN=portal.kel03.lab'
```

Operator CA menyiapkan ekstensi sertifikat server berikut pada `san.ext`:

```ini
[server_cert]
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:portal.kel03.lab,DNS:www.kel03.lab
```

Pada perangkat CA (contoh OpenSSL, dari direktori CA), tanda tangani CSR yang sudah diverifikasi:

```bash
openssl x509 -req -in portal.csr -CA ca.crt -CAkey ca.key -CAserial ca.srl -CAcreateserial -out portal.crt -days 365 -sha256 -extfile san.ext -extensions server_cert
```

Pastikan masa berlaku tidak melewati masa berlaku CA. Kirim sertifikat publik yang baru kembali ke server. Verifikasi chain, kedua hostname, dan kecocokan public key dengan private key sebelum pemasangan:

```bash
openssl verify -CAfile ~/ca/ca.crt -verify_hostname portal.kel03.lab portal.crt
openssl verify -CAfile ~/ca/ca.crt -verify_hostname www.kel03.lab portal.crt
openssl pkey -in portal.key -pubout | openssl dgst -sha256
openssl x509 -in portal.crt -pubkey -noout | openssl dgst -sha256
```

Kedua hash public key harus sama. Cadangkan pasangan key/cert lama ke lokasi root-only. Pasang key mode 600 dan cert mode 644, keduanya root:root, dalam `/etc/ssl/kel03`. Jalankan `sudo nginx -t`, reload hanya bila berhasil, lalu uji HTTPS. Jika gagal, pulihkan pasangan lama. Jangan mengganti root CA tanpa koordinasi distribusi trust.

Distribusi hanya `ca.crt` atau `ca.cer` publik. Fingerprint SHA-256 root CA penerbitan awal: `B1:61:31:D2:4F:1C:F4:2A:92:81:67:0D:ED:80:CA:ED:66:20:B6:45:BE:3D:E7:5F:64:1D:25:AF:09:67:8B:C7`. Verifikasi melalui kanal terpercaya. Windows: impor CA ke CurrentUser Root menggunakan `Import-Certificate` setelah pemeriksaan. Linux: operator dapat memasang CA yang telah diverifikasi di trust store lokal sesuai distro. Jangan pernah membagikan `ca.key` atau `portal.key`. CA lab belum menyediakan CRL/OCSP; curl Schannel Windows dapat membutuhkan `--ssl-revoke-best-effort` untuk tes lab jika kegagalan memang hanya pemeriksaan revokasi yang tidak tersedia. Ini bukan pengganti validasi hostname/chain. Hapus trust CA setelah proyek selesai sesuai koordinasi.

## 8. Database dan NFS (integrasi berhasil)

### Integrasi PostgreSQL

PAKSI telah terhubung ke PostgreSQL dengan database `portal`
dan role aplikasi `portal_app`. Koneksi aplikasi menggunakan
127.0.0.1:5432 melalui Docker host networking.

Data awal terdiri dari 8 mahasiswa, 6 mata kuliah, dan 14 KRS.
Data seed proyek merupakan data fiktif.

Role portal_app memiliki hak SELECT, INSERT, dan UPDATE.
Aplikasi tidak menggunakan role superuser PostgreSQL.

Pemeriksaan koneksi:

```bash
cd ~/projectAkhir_kel3/web
curl --max-time 10 http://127.0.0.1:8000/health/db
```

Target HTTP 200 dengan respons {"status":"ok"}.

Kredensial disimpan pada web/.env dengan permission 600
dan diabaikan Git. Jangan mencetak atau memasukkan
kredensial ke repository.

PAKSI v2 telah memiliki autentikasi dan pembatasan akses
berdasarkan role. Data mahasiswa dan KRS tidak lagi
tersedia untuk pengunjung yang belum login.

Pembatasan listener PostgreSQL ke localhost masih perlu
dikoordinasikan dengan A4 dan A5.

### Integrasi NFS

NFS server berada pada srv1-infra (10.202.210.11).

- Materi: /mnt/nfs/materi, read-only.
- Tugas: /mnt/nfs/tugas, read-write sesuai izin NFS.
- NFS menggunakan automount systemd.
- Nginx menyediakan materi melalui /materi/.
- Direktori /tugas/ diblokir melalui HTTP 404.

Hasil pengujian 8 Desember 2026:

| Pengujian | Hasil |
|---|---|
| NFS materi | Mounted, NFSv4.2, read-only |
| Automount materi | Active |
| Automount tugas | Active |
| HTTPS /materi/ | HTTP 200 |
| HTTPS /materi/nfs-demo.txt | Isi file berhasil dibaca |
| HTTPS /tugas/ | HTTP 404 |

Filesystem tugas belum ter-mount pada pengujian HTTPS
tersebut, tetapi automount sudah aktif.

Jika srv1-infra offline, hindari akses ke hard mount NFS
karena proses dapat menunggu respons server.

## 9. Troubleshooting

| Gejala | Tindakan |
|---|---|
| 502 | Cek container, port 8000, log Gunicorn dan log error Nginx; pulihkan dengan compose start/up sesuai kondisi. |
| 503 `/health/db` | Normal dalam demo; jika kredensial sudah diisi, cek autentikasi dan env yang diterapkan tanpa mencetak password. |
| NFS `No such device` | Catatan log saat server NFS belum terverifikasi; cek A2/ZeroTier/automount sebelum akses ulang. |
| Gunicorn `WORKER TIMEOUT` | Pernah terjadi 8 Desember; worker diganti otomatis. Penyebab belum terbukti; korelasikan request, waktu log, dan NFS saat A2 siap. Jangan sekadar menaikkan timeout. |
| HTTPS gagal | Cek tanggal, SAN, trust CA, DNS, jam sistem, dan konfigurasi Nginx. |
| Domain gagal tetapi `--resolve` berhasil | Cek `resolvectl status`, split DNS, konektivitas srv1-infra, dan record DNS. |
| HTTP 500 PermissionError base.html | Periksa permission template di container. Dockerfile terbaru memastikan file 644 dan direktori 755. Build dan uji image sebelum deployment. |
| Chrome NXDOMAIN tetapi curl berhasil | Periksa Secure DNS, bersihkan host cache dan socket pool Chrome, kemudian restart browser. |
| Login berhasil tetapi admin HTTP 403 | Normal untuk role mahasiswa. Periksa role apabila terjadi pada administrator. |
| Username ditolak | Gunakan huruf kecil, angka, titik, underscore, atau tanda hubung, 3-64 karakter. |
| POST HTTP 400 | Periksa validitas token CSRF dan sesi pengguna. |
| PAKSI v2 gagal start | Periksa secret key, koneksi DB, schema paksi_auth, dan log Gunicorn. |
| SSH reset dan VM tidak merespons | Periksa console VirtualBox, RAM, storage, dan log kernel. Utamakan ACPI shutdown daripada power off paksa. |

Catatan insiden 9 Desember 2026:
HTTP 500 terjadi karena appuser tidak dapat membaca base.html.
Permission sumber diperbaiki dan Dockerfile diperbarui agar
permission file selalu sesuai saat build.

Pengujian setelah perbaikan menunjukkan UID 999 (non-root),
18 file template/static dapat dibaca, dan seluruh tujuh
endpoint pengujian menghasilkan HTTP 200.

VM juga sempat tidak merespons. Setelah restart, layanan
dan tabel autentikasi tetap tersedia. Penyebab pasti hang
belum dapat dipastikan.


## 10. Rebuild srv2-app dari awal

Checklist pemulihan penuh (belum dilakukan sebagai rebuild end-to-end; koordinasikan dengan A1/A4):

1. Siapkan VM Ubuntu Server sesuai rancangan kelompok, storage dan jaringan NAT + ZeroTier; jalankan bootstrap dan provisioning pengguna/SSH dari repo setelah meninjau skrip.
2. Otorisasi node dengan A1, tetapkan IP .12, verifikasi akses SSH cadangan NAT dan antarserver. Jangan menyalin private key pengguna lain.
3. Pulihkan repo pada commit/branch yang disetujui. Instal paket Nginx, Docker (`docker.io`, `docker-compose-v2`, `docker-buildx`), NFS client, serta dependensi yang diperlukan. Aktifkan layanan Nginx/Docker.
4. Pasang split DNS sesuai nama interface ZeroTier aktual (jangan asumsi identik), fstab NFS dari repo, dan koordinasikan GID/ACL dengan A2. Validasi automount.
5. Pulihkan PostgreSQL dan backup melalui runbook A4. Pulihkan role, data, dan kredensial melalui kanal aman; uji koneksi.
6. Pulihkan sertifikat/key server yang sah dari backup terenkripsi atau terbitkan ulang melalui CA. Pasang konfigurasi Nginx repo, validasi, enable site, reload.
7. Siapkan `.env` lokal dari template (tanpa menimpa kredensial yang sudah ada), build dan deploy Compose. Lakukan tes TLS, endpoint, database, NFS, dan recovery.
8. Koordinasikan firewall dan hardening A5, monitoring A6, dokumentasikan perubahan, dan verifikasi SSH admin tidak terkunci.

Serahkan kepada A4 cakupan backup `/etc/nginx`, `/etc/ssl/kel03` (tanpa root CA private key), serta `web/`; `.env` dan private key server harus terlindungi/enkripsi, bukan dimasukkan Git. Snapshot VM bukan pengganti backup dan tidak memulihkan state GitHub, ZeroTier Central, atau srv1/srv3.

### Tambahan rebuild untuk PAKSI v2

- Pulihkan role PostgreSQL sebelum melakukan restore database.
- Pastikan schema paksi_auth dan tabel app_users tersedia.
- Jika menggunakan database sebelum migrasi, jalankan
  db/migrations/001-paksi-auth.sql setelah review A4.
- Jika backup sudah memuat schema paksi_auth, pulihkan
  schema tersebut melalui prosedur restore A4.
- Pulihkan PAKSI_SECRET_KEY dari penyimpanan rahasia,
  atau buat key baru untuk mengakhiri sesi lama.
- Buat akun admin melalui manage.py hanya apabila belum
  tersedia akun admin yang dapat digunakan.
- Uji login, pembatasan role, CSRF, dan isolasi data mahasiswa.

Restore database PAKSI v2 pada instance PostgreSQL yang sama telah berhasil. Pemulihan penuh pada VM baru belum diuji.


## 11. Bukti dan pekerjaan tersisa

### Hasil pengujian PAKSI v1

| Pengujian | Hasil | Rujukan bukti |
|---|---|---|
| HTTPS dan reverse proxy | PASS | 70-71 |
| Schema dan role PostgreSQL | PASS | 73-74 |
| PAKSI mode demo | PASS | 78-86 |
| Git push commit 50209b7 | PASS | 87 |
| Repo cleanup | PASS | 88 |
| Manual recovery | PASS | 89-92 |
| Automatic restart | PASS | 93-94 |
| Autostart reboot | PASS | 96-97 |

### Hasil pengujian integrasi dan PAKSI v2

| Pengujian | Hasil | Rujukan bukti |
|---|---|---|
| Koneksi PostgreSQL | PASS | 100-105 |
| Komunikasi antarserver | PASS | 107 |
| Split DNS Ubuntu | PASS | 108 |
| HTTP redirect dan HTTPS | PASS | 109 |
| NFS automount | PASS | 110 |
| Integrasi NFS melalui HTTPS | PASS | 111-112 |
| ZeroTier dan DNS Windows | PASS | 113-115 |
| HTTPS Windows tanpa tunnel | PASS | 116-119 |
| Migrasi autentikasi | PASS | 120 |
| Pre-deployment endpoint dan CSRF | PASS | 121 |
| Permission Dockerfile | PASS | 122 |
| Pengujian endpoint HTTPS | PASS | 123 |
| Mahasiswa ditolak dari admin | PASS | 124 |
| Manual recovery PAKSI v2 | PASS | 125 |
| Automatic recovery PAKSI v2 | PASS | 126 |
| Backup database PAKSI v2 | PASS pemeriksaan arsip | 127 |
| Audit listener dan privilege PostgreSQL | Selesai, hardening pending | 131-132 |
| Restore database PAKSI v2 | PASS | 133 |
| Validasi struktur dan constraint restore | PASS | 134 |
| Perbandingan jumlah data | PASS | 135 |
| Cleanup database pengujian | PASS | 136 |
| Isolasi data mahasiswa | Menunggu konfirmasi pengujian | 128 |

Nomor bukti adalah rujukan penamaan screenshot.
Keberadaan seluruh file screenshot belum diverifikasi.

### Checklist pekerjaan

- [x] Instalasi VM dan konfigurasi jaringan.
- [x] Integrasi ZeroTier, DNS, dan HTTPS Internal CA.
- [x] Integrasi Docker, Flask, dan Gunicorn.
- [x] Integrasi PostgreSQL.
- [x] Integrasi NFS melalui HTTPS.
- [x] Distribusi CA publik kepada anggota.
- [x] Pengujian browser Windows tanpa SSH Tunnel.
- [x] Migrasi autentikasi PAKSI v2.
- [x] Implementasi dashboard admin dan mahasiswa.
- [x] Implementasi dropdown profil.
- [x] Perbaikan permission Dockerfile.
- [x] Pengujian endpoint dan pembatasan role.
- [x] Manual dan automatic recovery PAKSI v2.
- [x] Backup database setelah migrasi.
- [ ] Validasi akses browser seluruh anggota.
- [ ] Hardening UFW, SSH, dan Fail2ban bersama A5.
- [ ] Pembatasan listener dan akses PostgreSQL bersama A4.
- [ ] Integrasi migrasi ke prosedur setup dan restore A4.
- [x] Pengujian restore backup PAKSI v2 pada instance yang sama.
- [ ] Pengujian pemulihan penuh pada VM baru.
- [ ] Integrasi monitoring bersama A6.
- [ ] Investigasi worker timeout jika berulang.
- [ ] Review akhir dan integrasi branch bersama A1.
- [ ] Snapshot final setelah koordinasi.

## 12. Pengembangan PAKSI v2

### 12.1 Fitur aplikasi

PAKSI (Portal Akademik dan Sistem Informasi) menggunakan
Flask, Gunicorn, Docker Compose, PostgreSQL, dan Nginx HTTPS.

| Pengguna | Hak akses |
|---|---|
| Tamu | Beranda, katalog mata kuliah, dan materi yang diizinkan |
| Mahasiswa | Profil pribadi, data akademik sendiri, dan KRS pribadi |
| Administrator | Pengelolaan mahasiswa, mata kuliah, KRS, dan akun pengguna |

Administrator dapat menambah dan mengedit data akademik,
membuat akun mahasiswa, mereset password, serta mengaktifkan
atau menonaktifkan akun mahasiswa.

Penghapusan permanen data tidak disediakan karena role
portal_app tidak memiliki privilege DELETE.

Antarmuka menggunakan dropdown profil berdasarkan role,
dengan navigasi akun dan tombol keluar.

### 12.2 Migrasi database

File migrasi:

`db/migrations/001-paksi-auth.sql`

Migrasi menambahkan schema paksi_auth dan tabel app_users
tanpa menghapus atau mengubah struktur tabel akademik lama.

| Kolom | Fungsi |
|---|---|
| id | Primary key akun |
| username | Identitas login unik |
| password_hash | Hash password |
| role | Admin atau mahasiswa |
| nim | Relasi ke public.mahasiswa |
| is_active | Status akun |
| session_version | Pengendalian sesi |
| failed_attempts | Jumlah kegagalan login |
| locked_until | Batas waktu penguncian |
| created_at | Waktu pembuatan akun |

Owner tabel adalah portal_owner.
Portal_app memiliki privilege SELECT, INSERT, dan UPDATE.

Prosedur migrasi untuk database yang belum dimigrasikan,
setelah backup dan koordinasi A4:

```bash
cd ~/projectAkhir_kel3
sudo -u postgres psql -X -d portal \
  -v ON_ERROR_STOP=1 \
  < db/migrations/001-paksi-auth.sql
```

Migrasi aktual berhasil COMMIT pada 9 Desember 2026.
Jumlah data akademik sebelum dan sesudah migrasi tetap
8 mahasiswa, 6 mata kuliah, dan 14 KRS.

### 12.3 Konfigurasi autentikasi

Secret key aplikasi disimpan sebagai PAKSI_SECRET_KEY
pada web/.env. Gunakan nilai acak minimal 32 byte.
Jangan memasukkan secret key asli ke repository.

Pembuatan admin awal:

```bash
cd ~/projectAkhir_kel3/web
sudo docker compose run --rm --no-deps portal python manage.py
```

Masukkan username dan password secara interaktif.
Password minimum 12 karakter.
Gunakan kredensial unik yang berbeda dari SSH dan PostgreSQL.

Aplikasi menggunakan password hashing, session,
proteksi CSRF, dan validasi role pada backend.

Jangan menggunakan akun PostgreSQL portal_admin
sebagai akun login aplikasi.

### 12.4 Deployment dan permission

```bash
cd ~/projectAkhir_kel3/web
sudo docker compose build portal
```

Lakukan pengujian image baru sebelum mengganti container.
Jika pengujian berhasil:

```bash
sudo docker compose up -d --no-build --force-recreate portal
sudo docker compose ps
curl --max-time 10 http://127.0.0.1:8000/health/db
```

Dockerfile memastikan:

- Source Python dan requirements.txt memiliki mode 644.
- File template dan static memiliki mode 644.
- Direktori template dan static memiliki mode 755.
- Gunicorn berjalan sebagai appuser, bukan root.
- Gunicorn hanya listening pada 127.0.0.1:8000.

File .env di host tetap mode 600.

### 12.5 Pengujian endpoint dan otorisasi

| Endpoint | HTTP untuk pengunjung |
|---|---|
| / | 200 |
| /login | 200 |
| /mahasiswa | 302 |
| /matakuliah | 200 |
| /krs | 302 |
| /admin/ | 302 |
| /profil | 302 |
| /health | 200 |
| /health/db | 200 |
| /tugas/ | 404 |

Seluruh endpoint tersebut berhasil diuji melalui HTTPS.

Pengujian tambahan:

- POST login tanpa token CSRF: HTTP 400.
- Mahasiswa membuka /admin/: HTTP 403.
- Isolasi profil dan KRS antar-mahasiswa: perlu konfirmasi
  pengujian menggunakan dua akun mahasiswa.
- File template/static: seluruh 18 file dapat dibaca
  oleh appuser setelah perbaikan Dockerfile.

Pengujian tersebut bukan audit keamanan menyeluruh.
Hardening jaringan masih harus diselesaikan bersama A5.

### 12.6 Recovery testing PAKSI v2

Manual recovery:

1. Container portal dihentikan.
2. Nginx mengembalikan HTTP 502.
3. Nginx dan PostgreSQL tetap aktif.
4. Container dijalankan kembali.
5. Beranda, login, health, dan health DB kembali HTTP 200.
6. Tiga akun pengguna tetap tersimpan di PostgreSQL.

Automatic recovery:

| Parameter | Sebelum | Sesudah |
|---|---|---|
| PID Gunicorn pada host | 5462 | 5624 |
| Restart count | 0 | 1 |
| Restart policy | unless-stopped | unless-stopped |

Setelah simulasi crash, Docker memulihkan container secara
otomatis. Seluruh empat endpoint pemulihan menghasilkan 200.

Restart policy tidak berarti container yang dihentikan
secara manual akan selalu dijalankan kembali oleh Docker.

Durasi pemulihan end-to-end tidak diukur secara khusus.

### 12.7 Backup dan rollback

Backup sebelum migrasi:

- /var/backups/paksi/portal-pre-v2-20261208-235327.dump
- Ukuran 16 KB.

Backup setelah migrasi:

- /var/backups/paksi/portal-post-v2-20261209-011115.dump
- Ukuran 25 KB.

Kedua backup menggunakan format PostgreSQL CUSTOM,
permission 600, dan telah diperiksa daftar isi serta SHA-256.

Backup terbaru mencakup tabel akademik, tabel autentikasi,
sequence, constraint, foreign key, dan ACL.

Restore database terpisah telah berhasil diuji. Pemulihan penuh pada VM baru masih perlu dikoordinasikan dengan A4.
Backup lokal dan snapshot tidak menggantikan backup
independen yang terlindungi.

Image cadangan PAKSI v1 tersedia dengan tag paksi:pre-v2.
Rollback aplikasi tidak otomatis memerlukan penghapusan
schema paksi_auth. Pilih image dan konfigurasi yang sesuai
setelah meninjau kompatibilitas serta perubahan data.

Jangan menyimpan dump, password, password hash,
private key, atau file .env ke GitHub.

### 12.8 Split DNS Windows

Windows menggunakan NRPT untuk mengarahkan domain
.kel03.lab ke DNS srv1-infra (10.202.210.11).

Perintah PowerShell Administrator untuk pemasangan awal,
jika aturan belum tersedia:

```powershell
Add-DnsClientNrptRule -Namespace ".kel03.lab" `
  -NameServers "10.202.210.11" `
  -DisplayName "Kel03 Internal DNS"

ipconfig /flushdns
```

Validasi:

```powershell
Resolve-DnsName portal.kel03.lab
Resolve-DnsName www.kel03.lab
Resolve-DnsName github.com
curl.exe -I --ssl-revoke-best-effort https://portal.kel03.lab
```

Domain internal berhasil menghasilkan 10.202.210.12,
DNS internet tetap berfungsi, dan HTTPS menghasilkan 200.

Akses browser langsung melalui ZeroTier telah berhasil
tanpa SSH Tunnel dan tanpa port 8443.

Chrome sempat menghasilkan NXDOMAIN meskipun DNS Windows
dan curl berhasil. Setelah troubleshooting DNS browser,
website kembali dapat diakses.

Jika DNS Erlan offline, pengujian lokal dapat menggunakan
curl --resolve atau pemetaan hosts sementara. Hapus
pemetaan sementara setelah DNS internal kembali aktif.
Jangan mengabaikan validasi sertifikat HTTPS.

### 12.9 Catatan keamanan jaringan

Audit terakhir menemukan UFW belum aktif, autentikasi
SSH melalui password masih diizinkan, Fail2ban belum
tersedia, serta PostgreSQL masih menerima koneksi pada
IP ZeroTier.

Terdapat aturan pg_hba.conf portal_admin untuk 0.0.0.0/0.
Cakupan tersebut perlu dibatasi bersama A4 dan A5.

IP ZeroTier lama .112 dan Bridged Adapter juga perlu
dievaluasi bersama A1.

Jangan mengaktifkan firewall atau mengubah konfigurasi
SSH secara sepihak tanpa memastikan akses cadangan NAT
dan akses administrasi anggota tetap tersedia.

### 12.10 Pengujian restore PostgreSQL

Pengujian dilakukan pada 9 Desember 2026 menggunakan backup:

`/var/backups/paksi/portal-post-v2-20261209-011115.dump`

Backup berukuran 25 KB, format PostgreSQL CUSTOM,
dengan permission 600 dan owner root:root.

SHA-256:
`80cd0f44b7818f5bfb7af9417a1090dba221617a218b9d170bbdb45b960d11eb`

#### Prosedur pengujian

1. Membuat database terpisah portal_restore_test.
2. Mencabut privilege CONNECT dari PUBLIC.
3. Menjalankan pg_restore dengan single transaction
   dan exit on error.
4. Memeriksa jumlah data hasil restore.
5. Memeriksa kepemilikan tabel dan constraint.
6. Memastikan portal_app tidak memiliki CONNECT
   pada database pengujian.
7. Memastikan health database aplikasi tetap normal.
8. Menghapus database pengujian setelah validasi.

Database aktif portal tidak ditimpa atau dihapus.

#### Hasil perbandingan jumlah data

| Tabel | Database aktif | Database restore | Selisih |
|---|---:|---:|---:|
| mahasiswa | 8 | 8 | 0 |
| matakuliah | 7 | 7 | 0 |
| krs | 14 | 14 | 0 |
| app_users | 3 | 3 | 0 |
| Total | 32 | 32 | 0 |

Seluruh empat tabel dimiliki portal_owner.

Sebanyak 16 constraint pada tabel app_users
berstatus tervalidasi, termasuk primary key,
foreign key, unique, check, dan not-null.

Pemeriksaan CONNECT portal_app terhadap database
pengujian menghasilkan false.

Setelah database pengujian dihapus, database portal
tetap tersedia dan endpoint /health/db mengembalikan
status ok. Kedua file backup tetap tersimpan.

Kesimpulan: restore pada instance PostgreSQL yang
sama berhasil. Kesamaan setiap nilai baris belum
dibandingkan. Pemulihan penuh pada VM baru belum diuji.

Backup otomatis dan salinan backup independen di
luar VM masih perlu dikonfirmasi bersama A4.

### 12.11 Audit keamanan PostgreSQL

Hasil audit terakhir:

| Parameter | Kondisi aktual |
|---|---|
| PostgreSQL | Versi 18 |
| Port | 5432 |
| Listen addresses | localhost,10.202.210.12 |
| Autentikasi TCP | SCRAM-SHA-256 |
| portal_app | Non-superuser |
| portal_owner | NOLOGIN |
| portal_admin | Superuser |
| Akses remote portal_app | 10.202.210.209/32 |
| Akses remote portal_admin | 0.0.0.0/0 |
| UFW | Inactive |
| Health database aplikasi | OK |

Lokasi konfigurasi:

- /etc/postgresql/18/main/postgresql.conf
- /etc/postgresql/18/main/pg_hba.conf

Rekomendasi:

- Batasi listener PostgreSQL ke localhost apabila
  koneksi database langsung tidak diperlukan.
- Hapus aturan remote yang tidak diperlukan.
- Evaluasi privilege superuser portal_admin.
- Gunakan SSH atau SSH tunnel untuk administrasi
  database apabila disepakati A4.
- Koordinasikan firewall dengan A5 dan monitoring
  dengan A6.

Audit tidak mengubah konfigurasi PostgreSQL,
privilege role, maupun firewall.

## Referensi internal

- `docs/03-anggota3-web-docker.md` — rancangan A3 yang diberikan kelompok (versi awal yang tersedia).
- `docs/00-grand-design.md` — rancangan kelompok; subnet dan IP disesuaikan dengan kesepakatan aktual ZeroTier.
- Hasil terminal srv2-app yang dilaporkan 7–9 Desember 2026.
