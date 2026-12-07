#!/usr/bin/env bash
# backup/restore-test.sh [dumpfile] : uji restore ke DB sementara portal_restore + ukur waktu.
# Jalankan di srv2 dengan sudo. Tidak menyentuh DB 'portal'.
set -euo pipefail
DUMP="${1:-$(ls -1t /var/backups/proyek/srv2-portal-*.dump | head -n1)}"
SUM="$(ls -1t "$(dirname "$DUMP")"/srv2-*.sha256 | head -n1)"
START=$(date +%s)

echo ">> Checksum"; ( cd "$(dirname "$DUMP")" && sha256sum -c "$(basename "$SUM")" )
echo ">> Restore $DUMP -> portal_restore"
sudo -u postgres dropdb --if-exists portal_restore
sudo -u postgres createdb portal_restore
sudo -u postgres pg_restore -d portal_restore --no-owner "$DUMP"
echo ">> Verifikasi isi"
for t in mahasiswa matakuliah krs; do
  printf '%s: ' "$t"; sudo -u postgres psql -d portal_restore -tAc "SELECT count(*) FROM $t"
done
echo ">> Umur data (RPO terukur): $(( ( $(date +%s) - $(stat -c %Y "$DUMP") ) / 60 )) menit"
echo ">> Durasi (RTO bagian DB): $(( $(date +%s) - START )) detik"
sudo -u postgres dropdb portal_restore
