# Runbook Database & Backup (A4)

Server: PostgreSQL di `srv2-app` (192.168.56.12). Backup: srv1, srv2, srv3 → `srv3:/srv/backup` → salinan ke-3 di laptop A4.

## 1. Instal & setup DB (srv2)


```bash
ssh adm-namamu@srv2.kelXX.lab        # atau 192.168.56.12 jika DNS belum aktif
```

**1. Instal**

```bash
sudo apt update
sudo apt install -y postgresql postgresql-contrib
systemctl status postgresql --no-pager
psql --version                                        # catat versi untuk dokumentasi
sudo -u postgres psql -c "SELECT version();"
```

**2. Pastikan hanya localhost (wajib)**

```bash
sudo -u postgres psql -tAc "SHOW listen_addresses;"   # harus: localhost
sudo ss -lntp | grep 5432                             # harus 127.0.0.1:5432, bukan 0.0.0.0
```

**3. Cek autentikasi TCP**

```bash
HBA=$(sudo -u postgres psql -tAc "SHOW hba_file;")
sudo grep -vE '^(#|$)' "$HBA"
```

Baris `127.0.0.1/32` harus `scram-sha-256` (default Ubuntu). Jika bukan, ubah lalu `sudo systemctl reload postgresql`.

**4. Buat role, database, skema**

```bash
git clone <url-repo> ~/proyek-kelXX && cd ~/proyek-kelXX
sudo ./db/setup-db.sh           # password portal_app diketik interaktif, simpan di password manager
```

**5. Verifikasi**

```bash
./db/verify-privileges.sh       # SELECT berhasil; DROP/TRUNCATE/DELETE/CREATE ditolak
sudo -u postgres psql -d portal -c "\dt"
sudo -u postgres psql -d portal -c "SELECT * FROM mahasiswa;"
sudo -u postgres psql -d portal -c "\du"
```

**Kendala umum**

| Gejala | Solusi |
|---|---|
| `apt install` gagal/lambat | VM tanpa internet lewat NAT: cek `ping 8.8.8.8`, `apt update` |
| Versi beda dari sandbox | Tidak masalah; catat versi di runbook |
| `sudo -u postgres` minta password | Jalankan sebagai akun `adm-nama` yang ada di sudoers |
| `setup-db.sh` tidak ketemu | Jalankan dari root repo; `chmod +x db/*.sh` |

- `pg_hba.conf`: koneksi TCP `host all all 127.0.0.1/32 scram-sha-256`. Jangan ubah `listen_addresses`.
- Role: `portal_owner` (NOLOGIN, pemilik objek), `portal_app` (LOGIN; hanya SELECT/INSERT/UPDATE; tanpa DELETE, TRUNCATE, DDL).
- Kredensial `portal_app` dibagikan ke A3 lewat password manager, diisi ke `web/.env` (tidak di repo).
- Catatan Docker: app memakai `network_mode: host` agar bisa mencapai PostgreSQL yang hanya localhost.

## 2. Setup backup

**srv3 (penerima)** — sekali saja:
```bash
sudo ./backup/srv3-setup-receiver.sh
echo '30 3 * * * root /usr/local/sbin/srv3-prune.sh' | sudo tee /etc/cron.d/srv3-prune
sudo install -m 755 backup/srv3-prune.sh /usr/local/sbin/srv3-prune.sh
```

**Tiap host (srv1/srv2/srv3):**
```bash
sudo ./backup/install-backup.sh srv2          # sesuaikan nama host
sudo nano /etc/proyek-backup.conf             # ganti kelXX, cek path
sudo ssh-keygen -t ed25519 -N '' -f /root/.ssh/backup_ed25519
sudo cat /root/.ssh/backup_ed25519.pub        # kirim ke A4 → dipasang di srv3
sudo systemctl start backup.service && journalctl -u backup -n 20
systemctl list-timers backup.timer
```

srv2 saja (arsip rahasia terenkripsi): `sudo install -m 600 /dev/null /root/.backup-gpg-pass`, isi passphrase acak, simpan salinannya di password manager.

## 3. Menghubungkan SSH srv1/srv2 → srv3

Di srv3, `/home/backup/.ssh/authorized_keys` — satu baris per kunci push, dibatasi (ganti path `rrsync` sesuai `dpkg -L rsync | grep rrsync`):

```
command="/usr/bin/rrsync /srv/backup/srv1",restrict ssh-ed25519 AAAA... srv1-push
command="/usr/bin/rrsync /srv/backup/srv2",restrict ssh-ed25519 AAAA... srv2-push
```
Dengan `rrsync` per host, `REMOTE` di config memakai path relatif: `backup@backup.kelXX.lab:./` . Jika `rrsync` merepotkan, minimal pakai `restrict` + kunci khusus, lalu catat sebagai risiko tersisa.

## 4. Salinan ke-3 (laptop A4)

Di srv3 tambahkan kunci pull read-only:
```
command="/usr/bin/rrsync -ro /srv/backup",restrict ssh-ed25519 AAAA... a4-laptop-pull
```
Di laptop A4: `./backup/pull-ke3.sh` (jadwalkan harian 06:00). Skrip memverifikasi checksum terbaru tiap host. Bukti: isi `~/backup-kelXX/`, `pull.log`.

Peran SSH untuk `backup`: user harus anggota `sshusers` (A5) dan UFW srv3 mengizinkan 22 dari 192.168.56.0/24.

## 5. Metrik untuk Prometheus (kontrak dengan A6)

`backup.sh` menulis `/var/lib/prometheus/node-exporter/backup.prom` (mode 644) hanya jika **seluruh** langkah sukses, berisi `backup_last_success_timestamp_seconds`. Cek path textfile collector sama dengan `ARGS` node_exporter. Alert `BackupStale` menyala bila > 26 jam.

## 6. Uji restore

```bash
sudo ./backup/restore-test.sh                       # ke DB sementara portal_restore, ukur waktu
sudo ./backup/restore-live.sh /var/backups/proyek/srv2-portal-<TS>.dump   # restore produksi (destruktif)
```

**Skrip demo (5:30–8:00):**
1. `./db/verify-privileges.sh` → `DROP TABLE` ditolak (privilege minimal).
2. Portal tampil data → sebagai postgres: `sudo -u postgres psql -d portal -c "TRUNCATE mahasiswa CASCADE;"` → portal kosong.
3. Ambil dump terbaru (srv3 atau lokal) → `restore-live.sh` → refresh portal, data kembali.
4. Sebutkan angka RTO & RPO dari output skrip dan `dr-plan.md`.

## 7. Troubleshooting

| Gejala | Penyebab/Solusi |
|---|---|
| `Permission denied (publickey)` saat rsync | Kunci belum di `authorized_keys` srv3; user `backup` belum di `sshusers`; UFW srv3 belum izinkan 22 |
| rsync `--mkpath` tak dikenal | rsync < 3.2.3: buat dulu `/srv/backup/<host>` (sudah dibuat receiver script) dan hapus `--mkpath` |
| Metrik tidak muncul | Path textfile beda; file bukan mode 644; node_exporter belum direstart |
| `could not change directory` dari runuser | Abaikan; skrip `cd /` sebelum dump |
| Backup terlewat | Laptop host mati 02:00; `Persistent=true` menjalankan saat VM hidup. Cek `systemctl list-timers` |
| Disk srv3 penuh | Turunkan `RETAIN_DAYS` di `srv3-prune.sh`; cek `du -sh /srv/backup/*` |
| `pg_restore` error role tidak ada | Pulihkan role dulu: `sudo -u postgres psql -f srv2-globals-<TS>.sql` |

## 8. Bangun ulang srv2 (ringkas; detail di `dr-plan.md`)

Host buat VM + `bootstrap/` → A1 otorisasi node & IP `.12` → instal paket → tarik config dari Git → restore globals + dump → `grants.sql` → buat kunci push baru dan pasang di srv3.

## 9. Akses admin dari DBeaver (Windows)

PostgreSQL tetap hanya di localhost. DBeaver memakai **SSH tunnel**: tab SSH → host `srv2.kelXX.lab`, port 22, user `adm-nama`, autentikasi *Public Key*; tab Main → host `localhost`, port 5432, DB `portal`, user `portal_app`. Alternatif: `ssh -N -L 15432:127.0.0.1:5432 adm-nama@192.168.56.12` lalu DBeaver ke `localhost:15432`. Jangan membuka 5432 di UFW atau mengubah `listen_addresses`.
