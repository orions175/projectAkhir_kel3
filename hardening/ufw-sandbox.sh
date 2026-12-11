#!/usr/bin/env bash
set -Eeuo pipefail

# UFW firewall untuk Ubuntu Server sandbox.
# Jalankan: sudo ./ufw-sandbox.sh
# Rollback otomatis: menonaktifkan UFW setelah 10 menit.

log() {
    echo "[UFW HARDENING] $*"
}

die() {
    echo "[ERROR] $*" >&2
    exit 1
}

# 1. Pastikan dijalankan menggunakan sudo.
if [[ "$EUID" -ne 0 ]]; then
    die "Jalankan menggunakan sudo."
fi

ADMIN_USER="${SUDO_USER:-}"

if [[ -z "$ADMIN_USER" || "$ADMIN_USER" == "root" ]]; then
    die "Jalankan melalui sudo dari akun administrator."
fi

# 2. Periksa perangkat dan layanan yang dibutuhkan.
command -v ufw >/dev/null 2>&1 ||
    die "UFW belum terpasang."

command -v systemd-run >/dev/null 2>&1 ||
    die "systemd-run tidak ditemukan."

systemctl is-active --quiet ssh ||
    die "Layanan SSH tidak aktif."

# 3. Pastikan administrator memiliki SSH Key dan grup yang benar.
getent passwd "$ADMIN_USER" >/dev/null || die "Akun administrator tidak ditemukan."
ADMIN_HOME="$(getent passwd "$ADMIN_USER" | cut -d: -f6)"

[[ -s "$ADMIN_HOME/.ssh/authorized_keys" ]] ||
    die "SSH public key administrator tidak ditemukan."

id -nG "$ADMIN_USER" | tr ' ' '\n' | grep -qx sshusers ||
    die "Administrator belum menjadi anggota sshusers."

# 4. Pastikan timer rollback belum aktif.
if systemctl is-active --quiet rollback-ufw.timer; then
    die "Timer rollback-ufw.timer sudah aktif. Periksa timer lama sebelum melanjutkan."
fi

# Siapkan rollback otomatis setelah 10 menit.
systemd-run \
    --on-active=10m \
    --unit=rollback-ufw \
    /usr/sbin/ufw disable

log "Rollback otomatis 10 menit telah disiapkan."

# 5. Atur kebijakan dasar firewall.
ufw default deny incoming
ufw default allow outgoing

# 6. Izinkan SSH melalui ZeroTier.
ufw allow from 10.202.210.0/24 \
    to any port 22 proto tcp \
    comment 'SSH via ZeroTier'

# 7. Izinkan jalur darurat VirtualBox NAT.
ufw allow from 10.0.2.2 \
    to any port 22 proto tcp \
    comment 'Emergency SSH from VirtualBox NAT'

# 8. Aktifkan firewall.
ufw --force enable

# 9. Tampilkan hasil konfigurasi.
log "UFW berhasil diaktifkan."
log "Jangan batalkan rollback sebelum koneksi SSH baru diuji."

echo
echo "=== UFW STATUS ==="
ufw status verbose

echo
echo "=== ROLLBACK TIMER ==="
systemctl list-timers rollback-ufw.timer
