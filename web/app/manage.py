"""Bootstrap/reset admin website interactively, never accept password as CLI arg."""
from getpass import getpass
from auth import username_valid, password_valid
from database import execute
from werkzeug.security import generate_password_hash
import psycopg

username = input('Username admin website: ').strip().lower()
password = getpass('Password baru (12–128 karakter): ')
if not username_valid(username) or not password_valid(password) or password != getpass('Ulangi password: '):
    raise SystemExit('Input tidak valid.')
try:
    n = execute('''INSERT INTO paksi_auth.app_users AS u (username,password_hash,role) VALUES (%s,%s,'admin')
        ON CONFLICT (username) DO UPDATE SET password_hash=EXCLUDED.password_hash,
        session_version=u.session_version+1, failed_attempts=0,locked_until=NULL,is_active=true
        WHERE u.role='admin' ''', (username,generate_password_hash(password)))
except psycopg.Error:
    raise SystemExit('Gagal. Periksa migrasi dan konfigurasi DB.')
if n != 1: raise SystemExit('Username sudah digunakan mahasiswa.')
print('Akun admin website siap.')
