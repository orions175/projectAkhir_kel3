
#!/usr/bin/env bash
set -Eeuo pipefail

# Fail2ban sandbox untuk proyek kel03.

log() {
    echo "[FAIL2BAN] $*"
}

die() {
    echo "[ERROR] $*" >&2
    exit 1
}

if [[ "$EUID" -ne 0 ]]; then
    die "Jalankan menggunakan sudo."
fi

# Pastikan UFW aktif.
ufw status | grep -q "Status: active" ||
    die "UFW harus aktif sebelum Fail2ban dipasang."

# Instal Fail2ban.
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y fail2ban

JAIL="/etc/fail2ban/jail.local"

# Pastikan UFW action tersedia.
if [[ ! -f /etc/fail2ban/action.d/ufw.conf ]]; then
    die "Fail2ban UFW action tidak ditemukan."
fi

# Backup konfigurasi lama jika bukan milik skrip ini.
if [[ -f "$JAIL" ]] &&
   ! grep -q '^# Managed by projectAkhir_kel3' "$JAIL"; then
    cp -a "$JAIL" "${JAIL}.backup.$(date +%Y%m%d%H%M%S)"
fi

# Buat konfigurasi Fail2ban.
cat > "$JAIL" <<'EOF'
# Managed by projectAkhir_kel3

[DEFAULT]
backend = systemd
bantime = 10m
findtime = 10m
maxretry = 3
ignoreip = 127.0.0.1/8 10.0.2.2
banaction = ufw

[sshd]
enabled = true
mode = aggressive
EOF

chmod 0644 "$JAIL"

# Validasi sebelum menjalankan layanan.
fail2ban-client -t

# Aktifkan layanan.
systemctl enable --now fail2ban
systemctl restart fail2ban

log "Fail2ban berhasil dikonfigurasi."

echo
echo "=== FAIL2BAN STATUS ==="
fail2ban-client status

echo
echo "=== SSH JAIL STATUS ==="
fail2ban-client status sshd
