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

Target saat mode demo: semua 200 kecuali `/health/db` 503. Setelah DB benar-benar terhubung, target `/health/db` 200. Tes dengan `--resolve` tidak membuktikan DNS atau ZeroTier antarserver.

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

## 8. Database dan NFS (integrasi akhir belum lulus)

Database `portal`, role `portal_app`, tabel mahasiswa (8), matakuliah (6), krs (14) telah diperiksa dengan data awal. PAKSI saat ini memakai mode demo. Jangan gunakan role superuser untuk aplikasi.

Setelah kredensial A4 tersedia, uji `psql -h 127.0.0.1 -p 5432 -U portal_app -d portal -W`. Isi password pada `web/.env` secara lokal, pertahankan mode 600 dan Git ignore. Buat ulang container agar env terbaru digunakan:

```bash
cd ~/projectAkhir_kel3/web
sudo docker compose up -d --force-recreate portal
curl --max-time 10 http://127.0.0.1:8000/health/db
```

Target 200 setelah login dan query berhasil. Daftar data DB hanya boleh diaktifkan dengan `PORTAL_SHOW_RECORDS=1` setelah memastikan data adalah dummy atau akses dibatasi secara tepat. Aplikasi belum memiliki autentikasi. Koordinasikan pembatasan listener PostgreSQL dengan A4/A5; jangan mengubahnya sepihak.

Untuk NFS, pastikan srv1-infra online, konektivitas ZeroTier dan DNS berhasil. Cek `systemctl status mnt-nfs-materi.automount mnt-nfs-tugas.automount --no-pager` dan `findmnt -t nfs,nfs4`. Jangan mengakses mount hard NFS jika server tidak tersedia. Setelah A2 siap, uji akses materi via HTTPS, akses file contoh dan navigasi PAKSI, serta pastikan `/tugas/` tetap 404. Periksa hak akses www-data dan konfigurasi ekspor dengan A2 jika gagal.

## 9. Troubleshooting

| Gejala | Tindakan |
|---|---|
| 502 | Cek container, port 8000, log Gunicorn dan log error Nginx; pulihkan dengan compose start/up sesuai kondisi. |
| 503 `/health/db` | Normal dalam demo; jika kredensial sudah diisi, cek autentikasi dan env yang diterapkan tanpa mencetak password. |
| NFS `No such device` | Catatan log saat server NFS belum terverifikasi; cek A2/ZeroTier/automount sebelum akses ulang. |
| Gunicorn `WORKER TIMEOUT` | Pernah terjadi 8 Desember; worker diganti otomatis. Penyebab belum terbukti; korelasikan request, waktu log, dan NFS saat A2 siap. Jangan sekadar menaikkan timeout. |
| HTTPS gagal | Cek tanggal, SAN, trust CA, DNS, jam sistem, dan konfigurasi Nginx. |
| Domain gagal tetapi `--resolve` berhasil | Cek `resolvectl status`, split DNS, konektivitas srv1-infra, dan record DNS. |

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

## 11. Bukti dan pekerjaan tersisa

| Pengujian aktual | Hasil | Bukti screenshot yang disarankan |
|---|---|---|
| HTTPS + reverse proxy | PASS lokal | 70–71 |
| Schema database dan role | PASS pemeriksaan metadata | 73–74 |
| PAKSI UI/endpoint | PASS lokal dan browser, mode demo | 78–86 |
| Git push | PASS, commit 50209b7 | 87 |
| Repo cleanup | PASS | 88 |
| Stop container, 502, pemulihan 200 | PASS | 89–92 |
| Automatic restart | PASS | 93–94 |
| Autostart reboot | PASS | 96–97 |

Nomor screenshot adalah rujukan penamaan, bukan pernyataan bahwa semua file screenshot sudah tersedia.

- [ ] Integrasi kredensial PostgreSQL A4, uji data asli dan health DB.
- [ ] Uji NFS melalui HTTPS dan DNS/ZeroTier antarserver bersama A2.
- [ ] Distribusi CA publik ke anggota dan uji browser tanpa tunnel.
- [ ] Koordinasi pembatasan port dan hardening bersama A5.
- [ ] Integrasi monitoring bersama A6.
- [ ] Investigasi worker timeout apabila berulang.
- [ ] Snapshot kelima setelah koordinasi anggota (belum dibuat saat runbook ini disusun).
- [ ] Review akhir A1/A3 dan perbarui runbook berdasarkan hasil integrasi.

## Referensi internal

- `docs/03-anggota3-web-docker.md` — rancangan A3 yang diberikan kelompok (versi awal yang tersedia).
- `docs/00-grand-design.md` — rancangan kelompok; subnet dan IP disesuaikan dengan kesepakatan aktual ZeroTier.
- Hasil terminal srv2-app yang dilaporkan 7–8 Desember 2026.
