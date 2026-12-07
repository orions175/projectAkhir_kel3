# Disaster Recovery Plan (A4)

## 1. Aset kritis & urutan pemulihan

**ZeroTier → DNS → NFS → DB → Web → Monitoring**

Alasan: tanpa ZeroTier tidak ada akses; tanpa DNS nama `kelXX.lab` tak ter-resolve; DB dan NFS dibutuhkan web; monitoring terakhir.

## 2. Strategi backup (3-2-1)

| Aturan | Implementasi |
|---|---|
| 3 salinan | Data produksi (laptop A2/A3) + `srv3:/srv/backup` (laptop A6) + `~/backup-kelXX` (laptop A4) |
| 2 media | Disk virtual VM vs disk fisik laptop A4 |
| 1 lokasi lain | Laptop A6 dan A4 di lokasi berbeda dari host sumber |

Harian 02:00 (`Persistent=true`, delay acak ≤5 menit); retensi 14 hari di host, 30 hari di srv3. Isi: lihat `runbook-db.md`. Integritas: `sha256sum -c`. Deteksi gagal diam-diam: metrik `backup_last_success_timestamp_seconds` + alert `BackupStale` (>26 jam).

## 3. RTO / RPO

| Layanan | RPO | RTO | Catatan |
|---|---|---|---|
| Database | 24 jam | 60 menit | RPO = interval backup harian |
| DNS | 24 jam (config jarang berubah) | 30 menit | |
| NFS | 24 jam | 45 menit | data `/srv/nfs` dari backup |
| Web | 0 (config di Git) | 45 menit | |
| Monitoring | n/a (config di Git+backup) | 60 menit | |

RTO mencakup **join ulang ZeroTier**: VM baru mendapat Node ID baru; A1 mengotorisasi, memberi IP lama, dan menghapus node lama.
RPO bisa diperkecil dengan menaikkan frekuensi (mis. tiap 6 jam), dengan biaya ruang dan beban.

## 4. Skenario & langkah pemulihan

### Skenario A — Data terhapus (DB masih hidup)
1. Ambil dump terbaru: lokal `/var/backups/proyek/` atau tarik dari srv3.
2. Verifikasi: `sha256sum -c srv2-<TS>.sha256`; uji dulu dengan `backup/restore-test.sh`.
3. Pulihkan: `sudo ./backup/restore-live.sh <dump>` (hentikan container, drop+create+restore, `grants.sql`, start container).
4. Verifikasi portal menampilkan data; catat durasi.

### Skenario B — VM srv2 rusak/dihapus
1. Host membuat VM dari ISO (NAT, jalur darurat `127.0.0.1:2222`), jalankan `bootstrap/00,10,20`.
2. A1: otorisasi node baru, beri IP `192.168.56.12`, hapus node lama.
3. Instal paket: `nginx docker.io docker-compose-v2 postgresql nfs-common` (atau jalankan playbook Ansible A6).
4. `git clone` repo; pulihkan config dari arsip `srv2-files-<TS>.tgz`; `.env` dari `srv2-secrets-<TS>.tgz.gpg` (passphrase di password manager).
5. Ambil backup: dari laptop A4 `scp` ke srv2 (kunci push lama hilang bersama VM).
6. DB: `sudo -u postgres psql -f srv2-globals-<TS>.sql`, lalu `createdb -O portal_owner portal`, `pg_restore -d portal`, `psql -d portal -f db/grants.sql`.
7. Mount NFS, `docker compose up -d --build`, reload Nginx; verifikasi HTTPS + data.
8. Buat kunci push baru (`backup_ed25519`), pasang di srv3, jalankan `backup.service`, pastikan metrik muncul.
9. Hubungi A5 untuk menerapkan hardening/UFW kembali (dengan prosedur perubahan aman).

### Skenario C — Laptop host hilang
Sama dengan B, dengan laptop anggota lain sebagai host baru. Tambahan: perbarui `docs/jadwal-host.md`. Jika yang hilang host **srv3**, salinan ke-3 di laptop A4 menjadi satu-satunya salinan sampai srv3 dibangun ulang: segera lakukan pull manual dan jangan hapus `~/backup-kelXX`.

## 5. Log drill (isi saat drill, jangan dikarang)

| # | Tanggal | Skenario | Mulai | Selesai | RTO terukur | Umur dump (RPO) | Temuan | Perbaikan |
|---|---|---|---|---|---|---|---|---|
| 1 | | A: DROP/TRUNCATE → restore-live | | | | | | |
| 2 | | B: VM srv2 dihapus → bangun ulang | | | | | | |
| 3 | | C: simulasi laptop host hilang (host baru) | | | | | | |

Bukti yang ditempel: output `restore-test.sh`/`restore-live.sh`, `list-timers`, isi `/srv/backup/*`, isi `~/backup-kelXX/`, tangkapan metrik di Prometheus.

## 6. Risiko tersisa (jujur)

- Dump DB logis harian: tidak ada PITR; data sejak backup terakhir bisa hilang (RPO 24 jam).
- `globals.sql` berisi hash password role; dilindungi mode 600/700 dan tidak masuk Git.
- Jika laptop A4 dan A6 sama-sama offline lama, salinan ke-2/3 sulit diambil.
- Semua kegiatan restore bergantung pada ZeroTier dan otorisasi A1.
