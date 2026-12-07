#!/usr/bin/env bash
# db/verify-privileges.sh : bukti least privilege (untuk demo). Minta password portal_app.
set -uo pipefail
run() {
  echo "--- $1"
  psql -h 127.0.0.1 -U portal_app -d portal -c "$1" 2>&1 | head -n 3
}
run "SELECT count(*) FROM mahasiswa;"            # harus berhasil
run "DROP TABLE mahasiswa;"                      # harus ditolak (must be owner)
run "TRUNCATE mahasiswa CASCADE;"                # harus ditolak
run "DELETE FROM mahasiswa;"                     # harus ditolak (tidak ada hak DELETE)
run "CREATE TABLE x (a int);"                    # harus ditolak (tidak ada CREATE di public)
