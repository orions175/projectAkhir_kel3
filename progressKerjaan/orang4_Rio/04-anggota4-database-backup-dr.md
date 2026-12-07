# Anggota 4 — Database (PostgreSQL), Backup & Disaster Recovery

**Nama:** Rio Meidi Ataurrahman  **Buddy:** Anggota 6 (Monitoring/Automasi)
**VM:** tamu di `srv2-app` (DB), `srv1`, `srv3` (backup) · **Rubrik utama:** K2, K4

Kamu memegang dua hal yang paling sering ditanya dosen: **privilege minimal** dan **restore yang benar-benar diuji**. Backup harus mulai berjalan di **pekan 14**, bukan pekan 15. Karena tiap VM ada di laptop yang berbeda, desain backup kita kebetulan memenuhi 3-2-1 secara nyata.

## Tujuan Akhir (hari presentasi)

- PostgreSQL hanya mendengarkan localhost; aplikasi memakai user dengan hak minimal.
- Backup otomatis harian di srv1, srv2, srv3 → disalin ke srv3 (laptop A6) → ditarik ke laptopmu (salinan ke-3).
- Demo live: hapus data → pulihkan dari backup → data kembali. RTO/RPO tercatat dan terbukti.

```mermaid
flowchart LR
    subgraph L2["Laptop A2"]
        S1["srv1: dump config DNS + NFS"]
    end
    subgraph L3["Laptop A3"]
        S2["srv2: pg_dump + config Nginx + web"]
    end
    subgraph L6["Laptop A6"]
        S3["srv3: /srv/backup<br/>(salinan ke-2)"]
    end
    subgraph L4["Laptop A4"]
        K3["Salinan ke-3<br/>(rsync tarik atau rclone cloud)"]
    end
    S1 -- "timer harian 02:00<br/>rsync via SSH" --> S3
    S2 -- "timer harian 02:00<br/>rsync via SSH" --> S3
    S3 -- "tarik harian/mingguan<br/>kunci read-only" --> K3
    S3 -. "metrik textfile<br/>backup_last_success" .-> MON["Prometheus alert BackupStale"]
```

| Aturan 3-2-1 | Implementasi |
| --- | --- |
| **3** salinan | Data produksi (laptop A2/A3) + salinan srv3 (laptop A6) + salinan laptop A4 |
| **2** media berbeda | Disk virtual VM vs disk fisik laptop A4 (atau cloud) |
| **1** di lokasi lain | Laptop A6 dan A4 berada di lokasi fisik berbeda dari host sumber |

## Tugas per Pekan

### Pekan 13

- [ ] Siapkan VM sandbox sendiri; instal PostgreSQL; catat versi (`psql --version`).
- [ ] Rancang skema (`mahasiswa`, `matakuliah`, `krs`) + data contoh fiktif di `db/schema.sql` & `db/seed.sql`.
- [ ] Rancang role: `portal_owner` (pemilik), `portal_app` (aplikasi). Uji seluruhnya di sandbox.
- [ ] Tetapkan **usulan RTO/RPO** (saran: RPO 24 jam, RTO 60 menit) dan diskusikan di chat.

### Pekan 14

- [ ] Promote ke srv2: terapkan role + privilege minimal; serahkan detail koneksi ke A3 lewat password manager.
- [ ] Buat user `backup` di srv3 + kunci SSH khusus dari srv1 dan srv2 (kunci tidak masuk repo).
- [ ] Tulis skrip `backup.sh` + systemd timer; jalankan manual → verifikasi file & checksum.
- [ ] **Aktifkan timer harian** di srv1, srv2, srv3 (gerbang G2: backup pertama sukses).
- [ ] Beri A6 kontrak metrik `backup_last_success_timestamp_seconds`.
- [ ] Uji restore ke DB sementara (`portal_restore`) dan catat waktunya.

### Pekan 15

- [ ] Atur salinan ke-3 di laptopmu (lihat panduan); jalankan minimal sekali dan buktikan isinya.
- [ ] **DR drill penuh** (lihat skenario di bawah), termasuk skenario "laptop host hilang": bangun ulang VM di laptop lain.
- [ ] Pastikan backup otomatis sudah berjalan ≥ 3 hari berturut-turut sebelum G3.
- [ ] Finalisasi `docs/dr-plan.md` + `docs/runbook-db.md`.

## Panduan Teknis — PostgreSQL

```bash
sudo apt install -y postgresql
sudo -u postgres psql -c "SHOW listen_addresses;"      # harus 'localhost'
```

Jangan ubah `listen_addresses` ke `*`. Di `pg_hba.conf` pastikan koneksi TCP memakai `scram-sha-256`.

Pembuatan role dan database (kata sandi diketik interaktif, **bukan** ditulis di file/skrip):

```bash
sudo -u postgres psql <<'SQL'
CREATE ROLE portal_owner NOLOGIN;
CREATE DATABASE portal OWNER portal_owner;
CREATE ROLE portal_app LOGIN;
SQL
sudo -u postgres psql -c "\password portal_app"
sudo -u postgres psql -d portal -f db/schema.sql      # buat tabel sebagai portal_owner (SET ROLE di awal schema.sql)
sudo -u postgres psql -d portal <<'SQL'
REVOKE ALL ON DATABASE portal FROM PUBLIC;
GRANT CONNECT ON DATABASE portal TO portal_app;
GRANT USAGE ON SCHEMA public TO portal_app;
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA public TO portal_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO portal_app;
ALTER DEFAULT PRIVILEGES FOR ROLE portal_owner IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE ON TABLES TO portal_app;
SQL
```

Bukti least privilege: `psql -h 127.0.0.1 -U portal_app portal -c "DROP TABLE mahasiswa;"` harus ditolak (*must be owner*).

## Panduan Teknis — Backup

**Desain:** satu skrip `backup.sh` untuk semua server, perilaku diatur oleh `/etc/proyek-backup.conf` per host.

```
# /etc/proyek-backup.conf  (contoh srv2)
HOST_TAG=srv2
PATHS="/etc/nginx /etc/ssl/kel03 /opt/portal"
PRE_HOOK="pg"            # srv2: dump PostgreSQL; srv1/srv3: kosong
REMOTE="backup@backup.kel03.lab:/srv/backup/${HOST_TAG}/"
KEEP_DAYS=14
```

| Host | Yang dibackup |
| --- | --- |
| srv1 | `/etc/bind`, `/etc/exports`, `/srv/nfs` |
| srv2 | dump DB `portal`, `/etc/nginx`, `/etc/ssl/kel03`, `web/` (salin `.env` hanya dalam arsip terenkripsi, bukan di repo) |
| srv3 | `/etc/prometheus`, `/etc/alertmanager`, `/etc/grafana`, ekspor dashboard |

`/usr/local/sbin/backup.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
source /etc/proyek-backup.conf
TS=$(date +%Y%m%d-%H%M%S)
DEST=/var/backups/proyek
install -d -m 700 "$DEST"

if [[ "${PRE_HOOK:-}" == "pg" ]]; then
  runuser -u postgres -- pg_dump -Fc portal > "$DEST/${HOST_TAG}-portal-$TS.dump"
fi

tar -czf "$DEST/${HOST_TAG}-files-$TS.tgz" $PATHS
( cd "$DEST" && sha256sum ${HOST_TAG}-*-"$TS".* > "${HOST_TAG}-$TS.sha256" )

rsync -a -e "ssh -i /root/.ssh/backup_ed25519" "$DEST/" "$REMOTE"
find "$DEST" -type f -mtime +"$KEEP_DAYS" -delete

# metrik untuk Prometheus (kontrak dengan A6; cek path textfile collector)
echo "backup_last_success_timestamp_seconds $(date +%s)" \
  > /var/lib/prometheus/node-exporter/backup.prom.$$ \
  && mv /var/lib/prometheus/node-exporter/backup.prom.$$ /var/lib/prometheus/node-exporter/backup.prom
logger -t backup "OK $HOST_TAG $TS"
```

Timer systemd (`/etc/systemd/system/backup.service` dan `backup.timer`):

```ini
# backup.service
[Unit]
Description=Backup harian proyek
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/backup.sh

# backup.timer
[Unit]
Description=Jadwal backup harian
[Timer]
OnCalendar=*-*-* 02:00:00
Persistent=true
RandomizedDelaySec=300
[Install]
WantedBy=timers.target
```

```bash
sudo systemctl daemon-reload && sudo systemctl enable --now backup.timer
systemctl list-timers backup.timer ; sudo systemctl start backup.service ; journalctl -u backup -n 20
```

> `Persistent=true` penting: laptop host bisa mati pada jam 02:00; backup akan dijalankan saat VM menyala kembali.

Keamanan backup: user `backup` di srv3 hanya untuk menerima file (opsional batasi dengan `rrsync`; cek `dpkg -L rsync | grep rrsync`); kunci privat milik root, mode 600; `/srv/backup` mode 700. SSH antar-VM berjalan lewat ZeroTier dan tunduk pada aturan UFW A5.

### Salinan ke-3 di Laptopmu

Tambahkan kunci khusus-baca laptopmu di `~backup/.ssh/authorized_keys` srv3 dengan batasan:

```
command="rrsync -ro /srv/backup",restrict ssh-ed25519 AAAA... a4-laptop-pull
```

Lalu tarik dari laptopmu (Linux/macOS/WSL) dan jadwalkan lewat cron/Task Scheduler:

```bash
rsync -a -e "ssh -i ~/.ssh/a4_pull_ed25519" backup@backup.kel03.lab:/ ~/backup-kel03/
```

Alternatif: kirim ke cloud storage dengan `rclone` (remote terenkripsi `crypt`). Pilih satu dan dokumentasikan.

### Restore (harus benar-benar dicoba)

```bash
sudo -u postgres createdb portal_restore
sudo -u postgres pg_restore -d portal_restore --clean --if-exists /var/backups/proyek/srv2-portal-<TS>.dump
sudo -u postgres psql -d portal_restore -c "SELECT count(*) FROM mahasiswa;"
sha256sum -c srv2-<TS>.sha256
```

```mermaid
flowchart TB
    X{"Kejadian"} --> A["Data terhapus"]
    X --> B["VM rusak"]
    X --> C["Laptop host hilang"]
    A --> R1["Ambil dump terbaru dari srv3<br/>pg_restore ke portal_restore, verifikasi, lalu pulihkan"]
    B --> R2["Bangun VM dari ISO + bootstrap<br/>join ZeroTier, A1 otorisasi + IP lama"]
    C --> R3["Laptop lain jadi host baru<br/>proses sama seperti VM rusak"]
    R2 --> R4["Terapkan config dari Git atau Ansible<br/>lalu restore data dari srv3 atau salinan ke-3"]
    R3 --> R4
    R1 --> V["Verifikasi portal + catat durasi (RTO) dan umur data (RPO)"]
    R4 --> V
```

Skenario DR drill (catat jam mulai/selesai di `dr-plan.md`):

1. `DROP TABLE mahasiswa` pada DB `portal` → pulihkan dari backup terbaru di srv3.
2. VM srv2 dihapus (host menghapus VM) → bangun ulang dari `bootstrap/` + config Git + restore.
3. Verifikasi portal kembali menampilkan data; ukur waktu.

## `docs/dr-plan.md` — Kerangka

1. Aset kritis & urutan pemulihan: **ZeroTier → DNS → NFS → DB → Web → Monitoring**.
2. Tabel RTO/RPO per layanan (usulan: DB RPO 24 jam/RTO 60 menit; DNS RTO 30 menit). RTO mencakup langkah **join ulang ZeroTier** (VM baru mendapat Node ID baru; A1 mengotorisasi dan memberi IP lama).
3. Skenario: data terhapus, satu VM rusak, laptop host hilang.
4. Langkah pemulihan per skenario (perintah nyata, bisa diikuti orang lain).
5. Hasil drill: tanggal, durasi (RTO terukur), umur data (RPO terukur), temuan, perbaikan.

## Yang Kamu Terima / Serahkan

| Dari/Ke | Isi |
| --- | --- |
| ➜ A3 | Detail koneksi DB (lewat password manager), skema, data contoh |
| ◄ A2, A3, A6 | Daftar path yang perlu dibackup |
| ➜ A6 | Metrik `backup_last_success_timestamp_seconds` untuk alert `BackupStale` |
| ➜ A5 | Port: SSH srv1/srv2 → srv3 untuk rsync; kunci pull laptop A4 |
| ➜ A1 | `dr-plan.md`, runbook DB, hasil drill untuk laporan |

## Bukti untuk Demo & Dokumentasi

- `\du` / `\dp` + percobaan `DROP TABLE` oleh `portal_app` yang ditolak.
- `systemctl list-timers`, isi `/srv/backup/*` di srv3, isi `~/backup-kel03/` di laptopmu, checksum cocok.
- Restore live; angka RTO terukur; `dr-plan.md` dengan log drill.

## Pertanyaan yang Mungkin Muncul

- Apa itu RTO dan RPO? Bagaimana menentukan nilainya? Apa hubungannya dengan frekuensi backup?
- Jelaskan aturan 3-2-1 dan buktikan di rancangan kalian.
- Mengapa `pg_dump -Fc`? Apa beda dengan backup fisik / PITR?
- Mengapa privilege minimal penting? Apa yang terjadi jika aplikasi terkena SQL injection?
- Bagaimana kalian tahu backup tidak diam-diam gagal? (metrik + alert, uji restore)
- Jika laptop host srv2 hilang, apa saja yang harus dilakukan, dan berapa lama?

## Jebakan Umum

- Backup tidak pernah di-restore → baru ketahuan rusak saat darurat.
- Password DB tertulis di skrip/repo/riwayat shell.
- Semua salinan berada di laptop yang sama.
- Disk srv3 penuh karena retensi tidak diatur.
- Lupa `Persistent=true` sehingga backup terlewat saat laptop host mati pada jam jadwal.
- Lupa bahwa VM pengganti butuh otorisasi ZeroTier baru oleh A1.
