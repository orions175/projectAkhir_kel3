#!/usr/bin/env bash
# /usr/local/sbin/backup.sh : satu skrip untuk srv1/srv2/srv3; perilaku dari /etc/proyek-backup.conf
set -euo pipefail
umask 077
cd /

CONF="${BACKUP_CONF:-/etc/proyek-backup.conf}"
# shellcheck source=/dev/null
source "$CONF"
: "${HOST_TAG:?HOST_TAG belum diset}" "${PATHS:?PATHS belum diset}" "${REMOTE:?REMOTE belum diset}"
KEEP_DAYS="${KEEP_DAYS:-14}"
SSH_KEY="${SSH_KEY:-/root/.ssh/backup_ed25519}"
DB_NAME="${DB_NAME:-portal}"
TEXTFILE_DIR="${TEXTFILE_DIR:-/var/lib/prometheus/node-exporter}"
DEST=/var/backups/proyek
TS="$(date +%Y%m%d-%H%M%S)"

read -ra PATH_ARR <<< "$PATHS"
read -ra RSYNC_ARR <<< "${RSYNC_EXTRA:-}"

trap 'logger -t backup -p user.err "GAGAL ${HOST_TAG} ${TS} (baris $LINENO)"' ERR

install -d -m 700 "$DEST"

# 1) dump database (srv2)
if [[ "${PRE_HOOK:-}" == "pg" ]]; then
  runuser -u postgres -- pg_dump -Fc "$DB_NAME" > "$DEST/${HOST_TAG}-portal-${TS}.dump"
  # role + hash password, agar DR di VM baru tidak perlu membuat role manual
  runuser -u postgres -- pg_dumpall --globals-only > "$DEST/${HOST_TAG}-globals-${TS}.sql"
fi

# 2) arsip berkas konfigurasi
tar -czf "$DEST/${HOST_TAG}-files-${TS}.tgz" "${PATH_ARR[@]}"

# 3) rahasia (mis. web/.env) hanya dalam arsip TERENKRIPSI
if [[ -n "${SECRET_FILES:-}" ]]; then
  : "${GPG_PASSFILE:?GPG_PASSFILE wajib bila SECRET_FILES diisi}"
  read -ra SEC_ARR <<< "$SECRET_FILES"
  tar -czf - "${SEC_ARR[@]}" \
    | gpg --batch --yes --symmetric --cipher-algo AES256 \
          --passphrase-file "$GPG_PASSFILE" -o "$DEST/${HOST_TAG}-secrets-${TS}.tgz.gpg"
fi

# 4) checksum
( cd "$DEST" && sha256sum "${HOST_TAG}"-*-"${TS}".* > "${HOST_TAG}-${TS}.sha256" )

# 5) kirim ke srv3
rsync -a --mkpath "${RSYNC_ARR[@]}" \
  -e "ssh -i ${SSH_KEY} -o BatchMode=yes -o StrictHostKeyChecking=accept-new" \
  "$DEST/" "$REMOTE"

# 6) retensi lokal
find "$DEST" -type f -mtime +"$KEEP_DAYS" -delete

# 7) metrik Prometheus (HANYA ditulis bila semua langkah di atas sukses)
install -d -m 755 "$TEXTFILE_DIR"
TMP="$(mktemp "$TEXTFILE_DIR/backup.prom.XXXXXX")"
{
  echo "# HELP backup_last_success_timestamp_seconds Waktu backup sukses terakhir (epoch)."
  echo "# TYPE backup_last_success_timestamp_seconds gauge"
  echo "backup_last_success_timestamp_seconds $(date +%s)"
} > "$TMP"
chmod 644 "$TMP"
mv "$TMP" "$TEXTFILE_DIR/backup.prom"

logger -t backup "OK ${HOST_TAG} ${TS}"
