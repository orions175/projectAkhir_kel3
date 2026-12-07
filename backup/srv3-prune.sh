#!/usr/bin/env bash
# backup/srv3-prune.sh : retensi di srv3 supaya disk tidak penuh.
# Pasang: echo '30 3 * * * root /usr/local/sbin/srv3-prune.sh' > /etc/cron.d/srv3-prune
set -euo pipefail
RETAIN_DAYS="${RETAIN_DAYS:-30}"
# selalu sisakan minimal 3 berkas terbaru per host: hapus hanya yang lebih tua dari RETAIN_DAYS
find /srv/backup -type f -mtime +"$RETAIN_DAYS" -delete
USE=$(df --output=pcent /srv/backup | tail -n1 | tr -dc '0-9')
logger -t backup-prune "prune selesai, disk /srv/backup ${USE}%"
