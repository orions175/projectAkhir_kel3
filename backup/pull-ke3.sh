#!/usr/bin/env bash
# backup/pull-ke3.sh : (laptop A4, Linux/macOS/WSL) tarik salinan ke-3 dari srv3 + verifikasi checksum.
# Jadwalkan: cron '0 6 * * *'  (sesudah backup 02:00)
set -euo pipefail
KEY="${KEY:-$HOME/.ssh/a4_pull_ed25519}"
OUT="${OUT:-$HOME/backup-kelXX}"
mkdir -p "$OUT"
rsync -a -e "ssh -i $KEY -o BatchMode=yes" backup@backup.kelXX.lab:/ "$OUT/"

fail=0
for host in srv1 srv2 srv3; do
  latest="$(ls -1t "$OUT/$host"/*.sha256 2>/dev/null | head -n1 || true)"
  [[ -n "$latest" ]] || { echo "!! $host: tidak ada checksum"; fail=1; continue; }
  ( cd "$OUT/$host" && sha256sum -c "$(basename "$latest")" ) || fail=1
done
echo "$(date -Is) pull selesai, fail=$fail" >> "$OUT/pull.log"
exit "$fail"
