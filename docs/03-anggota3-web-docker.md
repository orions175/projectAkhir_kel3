# Anggota 3 — Web (Nginx + HTTPS) & Container (Docker) · Host `srv2`

**Nama:** ____________  **Buddy:** Anggota 2 (DNS/NFS)
**VM:** `srv2-app` · 192.168.56.12 · **host: laptop kamu** · **Rubrik utama:** K2, K3 (sisi HTTPS)

Di srv2 juga bekerja A4 (PostgreSQL, backup) dan A5 (hardening) sebagai tamu lewat SSH. Kamu sebagai host menyiapkan VM-nya dan menjaga laptop online sesuai `docs/jadwal-host.md`.

## Tujuan Akhir (hari presentasi)

- `https://portal.kel03.lab` terbuka dari laptop anggota mana pun (lewat ZeroTier) dengan **gembok valid** (CA internal), `http://` otomatis redirect ke `https://`.
- Aplikasi portal berjalan **di Docker**, menampilkan data dari PostgreSQL (kerja sama A4), dan menautkan materi dari share NFS.
- Tidak ada port aplikasi/DB yang terbuka ke jaringan selain 80/443.

```mermaid
sequenceDiagram
    participant B as Browser (laptop anggota)
    participant N as Nginx :80/:443
    participant A as Container portal 127.0.0.1:8000
    participant P as PostgreSQL 127.0.0.1:5432
    participant F as /mnt/materi (NFS dari srv1)
    B->>N: http://portal.kel03.lab
    N-->>B: 301 ke https
    B->>N: https://portal.kel03.lab (TLS 1.2/1.3)
    N->>A: proxy_pass
    A->>P: query sebagai portal_app
    P-->>A: baris data
    A-->>B: halaman portal (lewat Nginx)
    B->>N: GET /materi/
    N->>F: baca file
    N-->>B: daftar materi
```

## Tugas per Pekan

### Pekan 13

- [ ] Buat VM `srv2-app` dari ISO (NAT saja, jalur darurat `127.0.0.1:2222`) dan jalankan `bootstrap/` (panduan di dokumen A1). Minta A1 otorisasi node dan IP `.12`.
- [ ] Isi jadwal online laptopmu di `docs/jadwal-host.md`; atur laptop agar tidak sleep.
- [ ] Pelajari Docker dasar (image, container, compose, volume, network) di sandbox.
- [ ] Instal Nginx; halaman statis tampil via `portal.kel03.lab` (setelah DNS A2 siap).
- [ ] Buat CA internal + sertifikat server (lihat panduan). **`ca.key` tidak masuk repo.**

### Pekan 14

- [ ] Konfigurasi Nginx HTTPS + redirect + header keamanan dasar.
- [ ] Bangun aplikasi portal minimal (Flask) di Docker dan jalankan di `127.0.0.1:8000`.
- [ ] Sambungkan ke DB `portal` dengan user `portal_app` dari A4.
- [ ] Mount NFS (`/mnt/materi`) bersama A2; tautkan di Nginx (`/materi/`).
- [ ] Bagikan `ca.crt` ke semua anggota dan tulis cara mengimpornya ke browser/OS (Windows, macOS, Linux).
- [ ] Beri A5 daftar port; beri A6 info untuk monitoring (opsional: nginx status).
- [ ] Tulis `docs/runbook-web.md`.

### Pekan 15

- [ ] Uji kegagalan: stop container → Nginx menampilkan 502; `restart: unless-stopped` memulihkan setelah reboot.
- [ ] Uji akses dari laptop anggota lain via ZeroTier; cek kecepatan (peers `DIRECT`).
- [ ] Siapkan skenario demo (3:30–5:30): buka HTTPS, tunjukkan redirect, tampilkan data DB, buka materi.
- [ ] Pastikan config Nginx + compose masuk repo di `web/` (tanpa rahasia).

## Panduan Teknis

### 1. CA Internal dan Sertifikat

```bash
mkdir -p ~/ca && cd ~/ca
openssl genrsa -out ca.key 4096
openssl req -x509 -new -key ca.key -sha256 -days 825 \
  -subj "/CN=Kampus kel03 Internal CA" -out ca.crt

openssl req -new -newkey rsa:2048 -nodes -keyout portal.key -out portal.csr \
  -subj "/CN=portal.kel03.lab"
printf "subjectAltName=DNS:portal.kel03.lab,DNS:www.kel03.lab\n" > san.ext
openssl x509 -req -in portal.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
  -out portal.crt -days 365 -sha256 -extfile san.ext

sudo mkdir -p /etc/ssl/kel03
sudo install -m 600 portal.key /etc/ssl/kel03/portal.key
sudo install -m 644 portal.crt /etc/ssl/kel03/portal.crt
```

Simpan `ca.key` di password manager/penyimpanan aman, bukan di repo. `ca.crt` (sertifikat publik) boleh dibagikan; **tiap anggota** mengimpornya ke trust store laptop masing-masing agar gembok valid. Tanpa itu browser memberi peringatan; untuk `curl` pakai `--cacert ca.crt`.

### 2. Nginx

```bash
sudo apt install -y nginx
```

`/etc/nginx/sites-available/portal` (aktifkan dengan symlink ke `sites-enabled`, hapus `default`):

```nginx
server {
    listen 80;
    server_name portal.kel03.lab www.kel03.lab;
    return 301 https://portal.kel03.lab$request_uri;
}

server {
    listen 443 ssl;
    http2 on;
    server_name portal.kel03.lab;

    ssl_certificate     /etc/ssl/kel03/portal.crt;
    ssl_certificate_key /etc/ssl/kel03/portal.key;
    ssl_protocols TLSv1.2 TLSv1.3;

    server_tokens off;
    add_header X-Content-Type-Options nosniff always;
    add_header X-Frame-Options SAMEORIGIN always;

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    location /materi/ {
        alias /mnt/materi/;
        autoindex on;
    }
}
```

```bash
sudo nginx -t && sudo systemctl reload nginx && sudo systemctl enable nginx
curl -I http://portal.kel03.lab                           # 301
curl --cacert ca.crt -I https://portal.kel03.lab          # 200
openssl s_client -connect portal.kel03.lab:443 -tls1_1    # harus gagal
```

### 3. Docker dan Aplikasi

```bash
sudo apt install -y docker.io docker-compose-v2     # cek `apt policy`; fallback: repo resmi Docker
sudo systemctl enable --now docker
```

> Jangan masukkan semua anggota ke grup `docker` (setara akses root). Pakai `sudo docker ...`.

Struktur `web/`:

```
web/
├── docker-compose.yml
├── .env.example        # contoh variabel; .env asli TIDAK di repo
└── app/
    ├── Dockerfile
    ├── requirements.txt   # flask, gunicorn, psycopg[binary]
    └── app.py
```

`web/docker-compose.yml`:

```yaml
services:
  portal:
    build: ./app
    network_mode: host          # app bind 127.0.0.1:8000, tidak ada published port
    env_file: .env              # DB_HOST=127.0.0.1 DB_NAME=portal DB_USER=portal_app DB_PASSWORD=...
    restart: unless-stopped
```

`web/app/Dockerfile`:

```dockerfile
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
RUN useradd -r appuser
USER appuser
CMD ["gunicorn", "-b", "127.0.0.1:8000", "app:app"]
```

`web/app/app.py` (kerangka minimal):

```python
import os, psycopg
from flask import Flask

app = Flask(__name__)

def rows():
    with psycopg.connect(host=os.environ["DB_HOST"], dbname=os.environ["DB_NAME"],
                         user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"]) as c:
        return c.execute("SELECT nim, nama FROM mahasiswa ORDER BY nim").fetchall()

@app.route("/")
def index():
    items = "".join(f"<li>{n} — {m}</li>" for n, m in rows())
    return f"<h1>Portal Akademik kel03</h1><ul>{items}</ul><a href='/materi/'>Materi kuliah</a>"
```

```bash
cd web && cp .env.example .env && nano .env      # isi dari password manager
sudo docker compose up -d --build
sudo docker compose ps ; curl -s http://127.0.0.1:8000 | head
```

> **Docker melewati UFW** jika memakai `ports:`. Karena itu app memakai `network_mode: host` dan bind ke `127.0.0.1`; jika terpaksa publish port, tulis `127.0.0.1:8000:8000`. Fallback bila Docker bermasalah: jalankan gunicorn lewat systemd (catat alasannya di dokumentasi).

### 4. Pengembangan Tanpa Menunggu Orang Lain

Di sandbox lokalmu, jalankan PostgreSQL dan NFS tiruan agar kamu tidak bergantung pada A2/A4: PostgreSQL lokal dengan `db/schema.sql` + `seed.sql` dari repo, dan folder biasa sebagai ganti `/mnt/materi`. Setelah PR disetujui buddy, *promote* ke srv2 dengan `git pull` + `docker compose up -d --build` lewat SSH.

## Yang Kamu Terima / Serahkan

| Dari/Ke | Isi |
|---|---|
| ◄ A1 | Otorisasi node + IP `.12`, skrip bootstrap |
| ◄ A2 | DNS aktif; share NFS (`/mnt/materi`) |
| ◄ A4 | DB `portal`, user `portal_app`, skema + data contoh (kredensial lewat password manager) |
| ➜ semua | `ca.crt` + cara impor |
| ➜ A4 | Path backup: `/etc/nginx`, `/etc/ssl/kel03` (tanpa `ca.key`), `web/` |
| ➜ A5 | Port 80/443 dari subnet; app & DB hanya localhost |
| ➜ A6 | Unit/proses yang perlu dipantau (nginx, docker) |

## Bukti untuk Demo & Dokumentasi

- Browser: gembok valid; `curl -I` menunjukkan 301 lalu 200.
- `openssl s_client` menolak TLS 1.1; `sudo ss -lntp` menunjukkan app hanya di `127.0.0.1:8000`.
- `docker compose ps`; data dari DB tampil; materi NFS tampil.
- Runbook: pembuatan sertifikat, perpanjangan, deploy ulang container, **cara bangun ulang srv2**.

## Pertanyaan yang Mungkin Muncul

- Apa itu reverse proxy dan mengapa app tidak diekspos langsung?
- Bagaimana HTTPS bekerja (CA, SAN, handshake)? Mengapa tidak bisa Let's Encrypt untuk `.lab`?
- Apa beda image dan container? Mengapa `restart: unless-stopped`?
- Mengapa Docker bisa melewati UFW dan bagaimana kalian mengatasinya?
- Jaringan ZeroTier sudah terenkripsi; mengapa tetap perlu HTTPS? (defense in depth, identitas server, standar praktik)

## Jebakan Umum

- SAN kosong → browser modern menolak sertifikat walau CA sudah dipercaya.
- Anggota lain belum mengimpor `ca.crt` → peringatan sertifikat saat demo.
- `ca.key` atau `.env` ter-commit ke Git.
- Container tidak bisa konek DB karena PostgreSQL hanya localhost dan app tidak memakai host network.
- Nginx start sebelum NFS ter-mount → `nofail` dan `x-systemd.automount` membantu.
- Laptop host sleep saat anggota lain bekerja atau saat demo.
- Sintaks `http2` berbeda antar versi Nginx; ikuti pesan `nginx -t`.
