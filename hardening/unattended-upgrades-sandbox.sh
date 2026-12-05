
#!/usr/bin/env bash
set -Eeuo pipefail

# Automatic security updates for projectAkhir_kel3 sandbox.

log() {
    echo "[AUTO-UPDATES] $*"
}

die() {
    echo "[ERROR] $*" >&2
    exit 1
}

# Ensure root privileges.
if [[ "$(id -u)" -ne 0 ]]; then
    die "Jalankan menggunakan sudo bash."
fi

# Install unattended-upgrades.
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y unattended-upgrades

# Create a separate managed configuration.
CONF="/etc/apt/apt.conf.d/99-projectAkhir-unattended-upgrades"

# Do not overwrite an unrelated configuration.
if [[ -f "$CONF" ]] &&
   ! grep -q '^// Managed by projectAkhir_kel03' "$CONF"; then
    die "$CONF sudah ada dan bukan milik proyek ini."
fi

cat > "$CONF" <<'EOF'
// Managed by projectAkhir_kel03

APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";

Unattended-Upgrade::Automatic-Reboot "false";
EOF
chmod 0644 "$CONF"

# Enable the standard APT timers.
systemctl enable --now apt-daily.timer apt-daily-upgrade.timer

log "Unattended-upgrades berhasil dikonfigurasi."

echo
echo "=== APT CONFIGURATION ==="
apt-config dump | grep -E \
'APT::Periodic::(Update-Package-Lists|Unattended-Upgrade)|Unattended-Upgrade::Automatic-Reboot'

echo
echo "=== APT TIMERS ==="
systemctl is-active apt-daily.timer
systemctl is-active apt-daily-upgrade.timer

echo
echo "=== CONFIG FILE ==="
cat "$CONF"
