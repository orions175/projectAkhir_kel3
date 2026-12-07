#!/usr/bin/env bash
# backup/restore-live.sh <dumpfile> : pulihkan DB 'portal' PRODUKSI dari dump (untuk demo/DR).
# DESTRUKTIF: menghapus DB portal lalu membuatnya ulang. Hentikan aplikasi dulu.
set -euo pipefail
DUMP="${1:?Usage: $0 <file.dump>}"
cd "$(dirname "$0")/.."
START=$(date +%s)

( cd /srv/proyek-web 2>/dev/null && docker compose stop portal ) || echo "(container portal tidak dihentikan: sesuaikan path)"
sudo -u postgres psql -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname='portal' AND pid<>pg_backend_pid();" >/dev/null
sudo -u postgres dropdb --if-exists portal
sudo -u postgres createdb -O portal_owner portal
sudo -u postgres pg_restore -d portal "$DUMP"
sudo -u postgres psql -d portal < db/grants.sql >/dev/null   # stdin: postgres tak perlu akses ke home
( cd /srv/proyek-web 2>/dev/null && docker compose start portal ) || true

echo ">> mahasiswa: $(sudo -u postgres psql -d portal -tAc 'SELECT count(*) FROM mahasiswa')"
echo ">> RTO bagian DB: $(( $(date +%s) - START )) detik"
