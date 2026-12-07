#!/usr/bin/env bash
# backup/srv3-setup-receiver.sh : (srv3) siapkan user penerima 'backup' + /srv/backup.
# Setelah ini, tambahkan kunci publik srv1/srv2 dan kunci pull A4 (lihat docs/runbook-db.md §4).
set -euo pipefail
id backup &>/dev/null || useradd -m -s /bin/bash backup
passwd -l backup >/dev/null
install -d -m 700 -o backup -g backup /srv/backup /srv/backup/srv1 /srv/backup/srv2 /srv/backup/srv3
install -d -m 700 -o backup -g backup /home/backup/.ssh
touch /home/backup/.ssh/authorized_keys
chown backup:backup /home/backup/.ssh/authorized_keys && chmod 600 /home/backup/.ssh/authorized_keys
# login SSH hanya untuk grup sshusers (A5): izinkan juga user backup
groupadd -f sshusers && usermod -aG sshusers backup
echo ">> rrsync: $(dpkg -L rsync | grep -m1 rrsync || echo 'TIDAK ADA - cari: dpkg -L rsync | grep rrsync')"
