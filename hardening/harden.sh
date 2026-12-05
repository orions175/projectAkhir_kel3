#!/usr/bin/env bash
set -Eeuo pipefail

# SSH hardening untuk sandbox proyek kel03.
# Jalankan: sudo ./harden.sh
# Rollback otomatis jika tidak dibatalkan dalam 10 menit.

DROPIN="/etc/ssh/sshd_config.d/00-hardening.conf"
ROLLBACK_TIMER="rollback-ssh.timer"

log() {
    echo "[HARDENING] $*"
}

die() {
    echo "[ERROR] $*" >&2
    exit 1
}

# 1. Pastikan dijalankan sebagai root melalui sudo.
if [[ "$EUID" -ne 0 ]]; then
    die "Jalankan menggunakan sudo: sudo $0"
fi

ADMIN_USER="${SUDO_USER:-}"

if [[ -z "$ADMIN_USER" || "$ADMIN_USER" == "root" ]]; then
    die "Jalankan melalui sudo dari akun SSH administrator."
fi

id "$ADMIN_USER" >/dev/null 2>&1 ||
    die "Akun administrator tidak ditemukan."

# 2. Pastikan SSH aktif.
systemctl is-active --quiet ssh ||
    die "Layanan SSH tidak aktif."

# 3. Pastikan administrator memiliki public key.
ADMIN_HOME="$(getent passwd "$ADMIN_USER" | cut -d: -f6)"
AUTH_KEYS="$ADMIN_HOME/.ssh/authorized_keys"

[[ -s "$AUTH_KEYS" ]] ||
    die "authorized_keys administrator tidak ditemukan atau kosong."

# 4. Siapkan grup sshusers.
groupadd --force sshusers
usermod -aG sshusers "$ADMIN_USER"

# 5. Buat direktori konfigurasi jika belum ada.
install -d -m 0755 /etc/ssh/sshd_config.d

# Jangan menimpa file konfigurasi asing.
if [[ -e "$DROPIN" ]] &&
   ! grep -q '^# Managed by projectAkhir_kel3' "$DROPIN"; then
    die "File $DROPIN sudah ada dan bukan milik skrip ini."
fi

# 6. Jadwalkan rollback otomatis selama 10 menit.
if ! systemctl is-active --quiet "$ROLLBACK_TIMER"; then
    systemd-run --on-active=10m --unit=rollback-ssh \
      /bin/sh -c 'rm -f /etc/ssh/sshd_config.d/00-hardening.conf && systemctl reload ssh'
fi

# 7. Tulis konfigurasi SSH.
TMP_FILE="$(mktemp /etc/ssh/sshd_config.d/00-hardening.XXXXXX)"

cat > "$TMP_FILE" <<'EOF'
# Managed by projectAkhir_kel3
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
PermitRootLogin no
AllowGroups sshusers
MaxAuthTries 3
LoginGraceTime 30
X11Forwarding no
ClientAliveInterval 300
ClientAliveCountMax 2
EOF

chmod 0644 "$TMP_FILE"
mv -f "$TMP_FILE" "$DROPIN"

# 8. Validasi sebelum reload.
if ! sshd -t; then
    rm -f "$DROPIN"
    die "Validasi SSH gagal. Drop-in dihapus; konfigurasi lama dipertahankan."
fi

# 9. Terapkan tanpa memutus sesi SSH yang sudah berjalan.
systemctl reload ssh

log "SSH hardening berhasil diterapkan."
log "Rollback masih aktif. Uji login baru sebelum membatalkannya."

echo
echo "=== KONFIGURASI SSH AKTIF ==="
sshd -T | grep -Ei \
'^(passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication|permitrootlogin|allowgroups|maxauthtries|logingracetime|x11forwarding|clientaliveinterval|clientalivecountmax) '

echo
echo "=== ROLLBACK TIMER ==="
systemctl list-timers "$ROLLBACK_TIMER"
