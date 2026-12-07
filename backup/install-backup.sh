#!/usr/bin/env bash
# backup/install-backup.sh <srv1|srv2|srv3> : pasang skrip, config, timer. Idempoten.
# Jalankan dari root repo dengan sudo.
set -euo pipefail
cd "$(dirname "$0")/.."
H="${1:?Usage: $0 <srv1|srv2|srv3>}"
[[ -f "backup/proyek-backup.conf.${H}.example" ]] || { echo "host tidak dikenal"; exit 1; }

install -m 755 backup/backup.sh /usr/local/sbin/backup.sh
[[ -f /etc/proyek-backup.conf ]] || install -m 600 "backup/proyek-backup.conf.${H}.example" /etc/proyek-backup.conf
install -m 644 backup/backup.service backup/backup.timer /etc/systemd/system/
apt-get install -y rsync >/dev/null
[[ "$H" == "srv2" ]] && apt-get install -y gnupg >/dev/null
systemctl daemon-reload
systemctl enable --now backup.timer
echo ">> Edit /etc/proyek-backup.conf (ganti kelXX, path). Lalu: systemctl start backup.service; journalctl -u backup -n 20"
echo ">> Buat kunci: ssh-keygen -t ed25519 -N '' -f /root/.ssh/backup_ed25519 ; kirim .pub ke A4/srv3"
