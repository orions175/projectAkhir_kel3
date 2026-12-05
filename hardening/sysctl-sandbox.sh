
#!/usr/bin/env bash
set -Eeuo pipefail

# Sysctl hardening untuk sandbox kel03.
# Jalankan menggunakan: sudo bash ~/sysctl-sandbox.sh

CONF="/etc/sysctl.d/99-hardening.conf"
ROLLBACK="rollback-sysctl.timer"

log() {
    echo "[SYSCTL HARDENING] $*"
}

die() {
    echo "[ERROR] $*" >&2
    exit 1
}

# 1. Periksa hak akses.
if [[ "$(id -u)" -ne 0 ]]; then
    die "Jalankan menggunakan sudo."
fi

command -v sysctl >/dev/null 2>&1 ||
    die "sysctl tidak ditemukan."

# 2. Jangan menimpa konfigurasi yang bukan milik proyek.
if [[ -f "$CONF" ]] &&
   ! grep -q '^# Managed by projectAkhir_kel3' "$CONF"; then
    die "$CONF sudah ada dan bukan milik skrip ini."
fi

# 3. Jadwalkan rollback otomatis 10 menit.
if ! systemctl is-active --quiet "$ROLLBACK"; then
    systemd-run \
      --on-active=10m \
      --unit=rollback-sysctl \
      /bin/sh -c \
      'rm -f /etc/sysctl.d/99-hardening.conf && /usr/sbin/sysctl --system'
fi

log "Rollback otomatis telah disiapkan."

# 4. Buat konfigurasi sementara.
TMP_FILE="$(mktemp /etc/sysctl.d/99-hardening.XXXXXX)"

trap 'rm -f "$TMP_FILE"' EXIT

cat > "$TMP_FILE" <<'EOF'
# Managed by projectAkhir_kel03

net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.tcp_syncookies = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
kernel.randomize_va_space = 2
EOF

chmod 0644 "$TMP_FILE"
mv "$TMP_FILE" "$CONF"

# 5. Terapkan konfigurasi.
sysctl --system

# 6. Verifikasi semua parameter.
check_value() {
    local key="$1"
    local expected="$2"
    local actual

    actual="$(sysctl -n "$key")"

    if [[ "$actual" != "$expected" ]]; then
        die "$key bernilai $actual, seharusnya $expected"
    fi

    log "$key = $actual [OK]"
}

check_value net.ipv4.conf.all.rp_filter 1
check_value net.ipv4.conf.all.accept_redirects 0
check_value net.ipv4.conf.all.send_redirects 0
check_value net.ipv4.tcp_syncookies 1
check_value net.ipv4.icmp_echo_ignore_broadcasts 1
check_value kernel.randomize_va_space 2

# 7. Pastikan forwarding tidak diubah.
echo
log "IP forwarding tidak diubah oleh skrip."
sysctl net.ipv4.ip_forward

echo
log "Sysctl hardening berhasil diterapkan."
log "Uji SSH dan jaringan sebelum membatalkan rollback."

echo
echo "=== ROLLBACK TIMER ==="
systemctl list-timers "$ROLLBACK"
