#!/usr/bin/env bash
# db/setup-db.sh : buat role, database, skema, privilege, data contoh. Idempoten.
# Jalankan dari root repo di srv2 (atau sandbox): sudo ./db/setup-db.sh
# Password portal_app diketik INTERAKTIF (tidak ditulis di file/skrip).
set -euo pipefail
cd "$(dirname "$0")/.."

# cd /tmp: user postgres tidak boleh masuk ke home kamu. File SQL dibaca lewat stdin (<)
# oleh shell pemanggil, bukan oleh postgres, jadi aman walau home berizin 750.
psql_pg() { ( cd /tmp && sudo -u postgres psql -v ON_ERROR_STOP=1 "$@" ); }

psql_pg <<'SQL'
DO $$ BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='portal_owner') THEN
    CREATE ROLE portal_owner NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='portal_app') THEN
    CREATE ROLE portal_app LOGIN;
  END IF;
END $$;
SQL

if ! psql_pg -tAc "SELECT 1 FROM pg_database WHERE datname='portal'" | grep -q 1; then
  psql_pg -c "CREATE DATABASE portal OWNER portal_owner"
fi

if [[ -t 0 ]] && ! psql_pg -tAc "SELECT rolpassword IS NOT NULL FROM pg_authid WHERE rolname='portal_app'" | grep -q t; then
  echo ">> Set password portal_app (simpan di password manager):"
  ( cd /tmp && sudo -u postgres psql -c "\password portal_app" )
fi

psql_pg -d portal -f - < db/schema.sql
psql_pg -d portal -f - < db/grants.sql
psql_pg -d portal -f - < db/seed.sql

echo ">> listen_addresses (harus 'localhost'):"
psql_pg -tAc "SHOW listen_addresses;"
echo ">> Selesai. Verifikasi: ./db/verify-privileges.sh"
