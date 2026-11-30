#!/usr/bin/env bash
set -euo pipefail

echo "=== Konfigurasi akun administrator ==="

if [[ $EUID -ne 0 ]]; then
    echo "Jalankan script menggunakan sudo."
    exit 1
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEY_DIR="$ROOT_DIR/keys"

shopt -s nullglob
KEYS=("$KEY_DIR"/*.pub)

if [[ ${#KEYS[@]} -eq 0 ]]; then
    echo "Tidak ada public key di folder keys."
    exit 1
fi

# Validasi seluruh public key sebelum membuat akun
for KEY in "${KEYS[@]}"; do
    NAME="$(basename "$KEY" .pub)"

    if [[ ! "$NAME" =~ ^[a-z][a-z0-9_-]{0,27}$ ]]; then
        echo "Nama file tidak valid: $KEY"
        exit 1
    fi

    if ! ssh-keygen -lf "$KEY" >/dev/null; then
        echo "Public key tidak valid: $KEY"
        exit 1
    fi
done

groupadd -f sshusers

for KEY in "${KEYS[@]}"; do
    NAME="$(basename "$KEY" .pub)"
    USERNAME="adm-$NAME"

    if id "$USERNAME" >/dev/null 2>&1; then
        echo "Akun $USERNAME sudah ada."
    else
        echo "Membuat akun $USERNAME..."
        useradd -m -s /bin/bash "$USERNAME"
        echo "Buat password untuk $USERNAME:"
        passwd "$USERNAME"
    fi

    usermod -aG sudo,sshusers "$USERNAME"

    HOME_DIR="$(getent passwd "$USERNAME" | cut -d: -f6)"
    GROUP="$(id -gn "$USERNAME")"

    install -d -m 700 \
        -o "$USERNAME" -g "$GROUP" \
        "$HOME_DIR/.ssh"

    AUTH_KEYS="$HOME_DIR/.ssh/authorized_keys"

    touch "$AUTH_KEYS"
    chown "$USERNAME:$GROUP" "$AUTH_KEYS"
    chmod 600 "$AUTH_KEYS"

    PUBLIC_KEY="$(cat "$KEY")"

    if ! grep -Fxq -- "$PUBLIC_KEY" "$AUTH_KEYS"; then
        printf '\n%s\n' "$PUBLIC_KEY" >> "$AUTH_KEYS"
        echo "Public key $USERNAME ditambahkan."
    else
        echo "Public key $USERNAME sudah terpasang."
    fi

    echo "Akun $USERNAME berhasil dikonfigurasi."
done

echo "=== Konfigurasi akun selesai ==="
