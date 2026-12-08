import re
import secrets
from functools import wraps
from datetime import timedelta

from flask import Blueprint, abort, g, redirect, render_template, request, session, url_for, flash
from werkzeug.security import generate_password_hash, check_password_hash
from database import connect, query

bp = Blueprint('auth', __name__)
DUMMY_HASH = generate_password_hash(secrets.token_hex(32))


def username_valid(value):
    return bool(re.fullmatch(r'[a-z0-9_.-]{3,64}', value))


def password_valid(value):
    return 12 <= len(value) <= 128


def csrf_token():
    if 'csrf' not in session:
        session['csrf'] = secrets.token_urlsafe(32)
    return session['csrf']


def init_auth(app):
    app.config.update(SESSION_COOKIE_SECURE=True, SESSION_COOKIE_HTTPONLY=True,
                      SESSION_COOKIE_SAMESITE='Lax', PERMANENT_SESSION_LIFETIME=timedelta(hours=4))
    @app.before_request
    def load_user():
        g.user = None
        if request.method not in ('GET', 'HEAD', 'OPTIONS'):
            token = session.get('csrf', '')
            provided = request.form.get('csrf_token', '')
            if not token or not secrets.compare_digest(token.encode(), provided.encode()):
                abort(400)
        if request.endpoint in ('static', 'health', 'health_db'):
            return
        uid = session.get('uid')
        if uid is not None:
            rows = query('SELECT id, username, role, nim, is_active, session_version FROM paksi_auth.app_users WHERE id=%s', (uid,))
            if rows and rows[0]['is_active'] and rows[0]['session_version'] == session.get('version'):
                g.user = rows[0]
            else:
                session.clear()
    @app.context_processor
    def auth_context():
        return dict(current_user=g.get('user'), csrf_token=csrf_token)
    app.register_blueprint(bp)


def admin_required(fn):
    @wraps(fn)
    def wrapper(*args, **kwargs):
        if not g.user:
            return redirect(url_for('auth.login'))
        if g.user['role'] != 'admin':
            abort(403)
        return fn(*args, **kwargs)
    return wrapper


@bp.route('/login', methods=['GET','POST'])
def login():
    if g.user:
        return redirect(url_for('admin.dashboard' if g.user['role']=='admin' else 'profile'))
    if request.method == 'POST':
        username = request.form.get('username', '').strip().lower()
        password = request.form.get('password', '')
        user = None
        if username_valid(username) and 0 < len(password) <= 128:
            with connect(write=True) as conn:
                row = conn.execute('''SELECT id, password_hash, role, is_active, session_version,
                    failed_attempts, (locked_until > now()) AS locked
                    FROM paksi_auth.app_users WHERE username=%s FOR UPDATE''', (username,)).fetchone()
                verified = check_password_hash(row['password_hash'] if row else DUMMY_HASH, password)
                if row and row['is_active'] and not row['locked']:
                    if verified:
                        conn.execute('UPDATE paksi_auth.app_users SET failed_attempts=0, locked_until=NULL WHERE id=%s', (row['id'],))
                        user = row
                    else:
                        conn.execute('''UPDATE paksi_auth.app_users SET failed_attempts=CASE WHEN failed_attempts>=4 THEN 0 ELSE failed_attempts+1 END,
                            locked_until=CASE WHEN failed_attempts>=4 THEN now()+interval '5 minutes' ELSE NULL END WHERE id=%s''', (row['id'],))
        if user:
            session.clear()
            session.permanent = True
            session['uid'] = user['id']
            session['version'] = user['session_version']
            return redirect(url_for('admin.dashboard' if user['role']=='admin' else 'profile'))
        flash('Login gagal. Periksa kredensial atau coba lagi nanti.', 'error')
        return render_template('auth/login.html', active='login'), 401
    return render_template('auth/login.html', active='login')


@bp.post('/logout')
def logout():
    session.clear()
    return redirect(url_for('index'))
