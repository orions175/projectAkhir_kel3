#!/usr/bin/env bash
set -euo pipefail

echo "=== Memulai konfigurasi dasar server ==="

# Memastikan script dijalankan sebagai root
if [[ $EUID -ne 0 ]]; then
    echo "Jalankan script menggunakan sudo."
    exit 1
fi

# Update dan upgrade sistem
echo "[1/4] Update sistem..."
apt-get update
apt-get full-upgrade -y

# Instalasi paket dasar
echo "[2/4] Instalasi paket dasar..."
apt-get install -y \
    chrony \
    curl \
    vim \
    git \
    rsync \
    htop \
    dnsutils

# Konfigurasi timezone
echo "[3/4] Konfigurasi timezone..."
timedatectl set-timezone Asia/Jakarta

# Mengaktifkan sinkronisasi waktu
echo "[4/4] Mengaktifkan Chrony..."
systemctl enable --now chrony

echo "=== Konfigurasi dasar selesai ==="
timedatectl
