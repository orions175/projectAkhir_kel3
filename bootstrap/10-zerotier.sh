#!/usr/bin/env bash
set -euo pipefail

echo "=== Konfigurasi ZeroTier ==="

# Memastikan hak akses root
if [[ $EUID -ne 0 ]]; then
    echo "Jalankan script menggunakan sudo."
    exit 1
fi

# Validasi Network ID
NETWORK_ID="${1:-}"

if [[ ! "$NETWORK_ID" =~ ^[0-9a-fA-F]{16}$ ]]; then
    echo "Penggunaan: sudo $0 <NETWORK_ID>"
    exit 1
fi

# Instalasi ZeroTier
echo "[1/4] Memeriksa instalasi ZeroTier..."

if ! command -v zerotier-cli >/dev/null 2>&1; then
    curl -fsSL https://install.zerotier.com | bash
else
    echo "ZeroTier sudah terinstal."
fi

# Mengaktifkan service
echo "[2/4] Mengaktifkan service ZeroTier..."
systemctl enable --now zerotier-one

# Bergabung ke jaringan
echo "[3/4] Bergabung ke jaringan ZeroTier..."
zerotier-cli join "$NETWORK_ID"

# Mengizinkan konfigurasi DNS
echo "[4/4] Konfigurasi DNS..."
zerotier-cli set "$NETWORK_ID" allowDNS=1

echo "=== Konfigurasi ZeroTier selesai ==="
zerotier-cli info
zerotier-cli listnetworks

echo "Lakukan otorisasi perangkat di ZeroTier Central."
