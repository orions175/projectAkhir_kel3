import psycopg
from flask import Blueprint, abort, flash, redirect, render_template, request, url_for
from werkzeug.security import generate_password_hash
from auth import admin_required, username_valid, password_valid
from database import query, execute

bp = Blueprint('admin', __name__, url_prefix='/admin')
# Table and column identifiers are fixed, never taken from user input.
TABLES = {
    'mahasiswa': ('nim', 'Mahasiswa', [('nim','NIM',12),('nama','Nama mahasiswa',200),('prodi','Program studi',150),('angkatan','Angkatan',4)]),
    'matakuliah': ('kode', 'Mata Kuliah', [('kode','Kode',10),('nama','Nama mata kuliah',200),('sks','SKS',1)]),
    'krs': ('id','KRS', [('nim','NIM',12),('kode','Kode mata kuliah',10),('semester','Semester',10)]),
}

@bp.get('/')
@admin_required
def dashboard():
    counts = query('''SELECT (SELECT count(*) FROM public.mahasiswa) mahasiswa,
      (SELECT count(*) FROM public.matakuliah) matakuliah, (SELECT count(*) FROM public.krs) krs,
      (SELECT count(*) FROM paksi_auth.app_users WHERE is_active) akun''')[0]
    return render_template('admin/dashboard.html', active='admin', counts=counts)

@bp.get('/data/<section>')
@admin_required
def directory(section):
    if section not in TABLES: abort(404)
    pk, title, fields = TABLES[section]
    rows = query(f'SELECT * FROM public.{section} ORDER BY {pk} LIMIT 1000')
    return render_template('admin/list.html', active='admin', section=section, pk=pk, title=title, fields=fields, rows=rows)

@bp.route('/data/<section>/new', methods=['GET','POST'])
@bp.route('/data/<section>/edit/<key>', methods=['GET','POST'])
@admin_required
def edit(section, key=None):
    if section not in TABLES: abort(404)
    pk, title, fields = TABLES[section]
    if pk == 'id' and key is not None:
        try: key = int(key)
        except ValueError: abort(404)
        if not 0 < key <= 9223372036854775807: abort(404)
    row = {}
    if key is not None:
        found = query(f'SELECT * FROM public.{section} WHERE {pk}=%s', (key,))
        if not found: abort(404)
        row = found[0]
    editable = [f for f in fields if key is None or f[0] != pk]
    if request.method == 'POST':
        values = {}
        try:
            for name, label, length in editable:
                val = request.form.get(name, '').strip()
                if not val or len(val) > length: raise ValueError(f'{label} tidak valid.')
                if name in ('angkatan','sks'):
                    val = int(val)
                    if name=='angkatan' and not 2000 <= val <= 2100: raise ValueError('Angkatan harus 2000–2100.')
                    if name=='sks' and not 1 <= val <= 6: raise ValueError('SKS harus 1–6.')
                values[name] = val
            if key is None:
                columns = ','.join(values)
                placeholders = ','.join(['%s']*len(values))
                execute(f'INSERT INTO public.{section} ({columns}) VALUES ({placeholders})', tuple(values.values()))
            else:
                assignments = ','.join(f'{name}=%s' for name in values)
                if execute(f'UPDATE public.{section} SET {assignments} WHERE {pk}=%s', (*values.values(),key)) != 1:
                    abort(404)
            flash('Data berhasil disimpan.', 'success')
            return redirect(url_for('admin.directory',section=section))
        except (ValueError, psycopg.IntegrityError):
            flash('Data tidak valid, duplikat, atau referensi NIM/kode belum tersedia. Periksa kembali.', 'error')
            row = {**row, **{name:request.form.get(name,'') for name,_,_ in editable}}
    return render_template('admin/form.html', active='admin', section=section, title=title, fields=editable, row=row, editing=key is not None)

@bp.get('/users')
@admin_required
def users():
    rows = query('SELECT id, username, role, nim, is_active FROM paksi_auth.app_users ORDER BY username')
    return render_template('admin/users.html', active='admin', rows=rows)

@bp.post('/users/new')
@admin_required
def create_user():
    username = request.form.get('username','').strip().lower()
    nim = request.form.get('nim','').strip()
    password = request.form.get('password','')
    if not username_valid(username) or not password_valid(password) or not 0 < len(nim) <= 12:
        flash('Username, NIM, atau password tidak memenuhi syarat.', 'error')
    else:
        try:
            execute('INSERT INTO paksi_auth.app_users (username,password_hash,role,nim) VALUES (%s,%s,\'mahasiswa\',%s)', (username,generate_password_hash(password),nim))
            flash('Akun mahasiswa berhasil dibuat.', 'success')
        except psycopg.IntegrityError:
            flash('Username/NIM sudah digunakan atau NIM tidak ditemukan.', 'error')
    return redirect(url_for('admin.users'))

@bp.post('/users/<int:uid>/status')
@admin_required
def user_status(uid):
    if uid > 9223372036854775807: abort(404)
    if execute('UPDATE paksi_auth.app_users SET is_active=NOT is_active, session_version=session_version+1 WHERE id=%s AND role=\'mahasiswa\'', (uid,)) != 1: abort(404)
    flash('Status akun diperbarui.', 'success')
    return redirect(url_for('admin.users'))

@bp.post('/users/<int:uid>/password')
@admin_required
def reset_password(uid):
    if uid > 9223372036854775807: abort(404)
    password = request.form.get('password','')
    if not password_valid(password):
        flash('Password harus 12–128 karakter.', 'error')
    else:
        if execute('''UPDATE paksi_auth.app_users SET password_hash=%s, session_version=session_version+1,
                   failed_attempts=0, locked_until=NULL WHERE id=%s AND role='mahasiswa' ''', (generate_password_hash(password),uid)) != 1: abort(404)
        flash('Password akun diperbarui.', 'success')
    return redirect(url_for('admin.users'))
