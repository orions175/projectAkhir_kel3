import os

import psycopg
from psycopg.rows import dict_row
from flask import Flask, abort, jsonify, render_template, g, redirect, url_for
from database import query
from auth import init_auth
from admin import bp as admin_bp

app = Flask(__name__)
app.config['MAX_CONTENT_LENGTH'] = 16 * 1024
secret = os.environ.get('PAKSI_SECRET_KEY', '')
if len(secret) < 32:
    raise RuntimeError('PAKSI_SECRET_KEY must contain at least 32 characters')
app.secret_key = secret
init_auth(app)
app.register_blueprint(admin_bp)

# Preview contains synthetic records only; never substitute it on DB failure.
STUDENTS = [dict(nim=f'DEMO{i:04d}', nama=n, prodi=p, angkatan=y) for i, (n,p,y) in enumerate([
    ('Alya Contoh', 'Informatika', 2024), ('Bima Contoh', 'Informatika', 2024),
    ('Citra Contoh', 'Sistem Informasi', 2025), ('Danu Contoh', 'Informatika', 2023),
    ('Eka Contoh', 'Sistem Informasi', 2024), ('Fara Contoh', 'Informatika', 2025),
    ('Gita Contoh', 'Informatika', 2023), ('Hadi Contoh', 'Sistem Informasi', 2024),
], 1)]
COURSES = [dict(kode=k, nama=n, sks=s) for k,n,s in [
    ('IF301','Administrasi Server',3), ('IF302','Jaringan Komputer',3),
    ('IF303','Basis Data',3), ('IF304','Pemrograman Web',3),
    ('IF305','Keamanan Informasi',2), ('IF306','Data Science',3),
]]
KRS = [dict(id=i+1, nim=STUDENTS[i%8]['nim'], mahasiswa=STUDENTS[i%8]['nama'],
            kode=COURSES[i%6]['kode'], matakuliah=COURSES[i%6]['nama'],
            sks=COURSES[i%6]['sks'], semester='2026/1') for i in range(14)]
PAGES = {
    'mahasiswa': dict(title='Mahasiswa', eyebrow='01 / DIREKTORI', description='Jelajahi direktori mahasiswa dalam sistem akademik.',
        columns=[('nim','NIM'),('nama','Nama mahasiswa'),('prodi','Program studi'),('angkatan','Angkatan')],
        query='SELECT nim, nama, prodi, angkatan FROM public.mahasiswa ORDER BY nim', sample=STUDENTS),
    'matakuliah': dict(title='Mata Kuliah', eyebrow='02 / KATALOG', description='Katalog mata kuliah dan bobot satuan kredit semester.',
        columns=[('kode','Kode'),('nama','Mata kuliah'),('sks','SKS')],
        query='SELECT kode, nama, sks FROM public.matakuliah ORDER BY kode', sample=COURSES),
    'krs': dict(title='Kartu Rencana Studi', eyebrow='03 / RENCANA STUDI', description='Keterkaitan mahasiswa, mata kuliah, dan semester dalam satu tampilan.',
        columns=[('nim','NIM'),('mahasiswa','Mahasiswa'),('kode','Kode'),('matakuliah','Mata kuliah'),('sks','SKS'),('semester','Semester')],
        query='''SELECT k.nim, m.nama AS mahasiswa, k.kode, mk.nama AS matakuliah, mk.sks, k.semester
                 FROM public.krs k JOIN public.mahasiswa m ON k.nim=m.nim
                 JOIN public.matakuliah mk ON k.kode=mk.kode ORDER BY k.semester DESC,k.nim,k.kode''', sample=KRS),
}
COUNT_SQL = '''SELECT (SELECT COUNT(*) FROM public.mahasiswa) AS mahasiswa,
                      (SELECT COUNT(*) FROM public.matakuliah) AS matakuliah,
                      (SELECT COUNT(*) FROM public.krs) AS krs'''

def preview():
    return not bool(os.environ.get('DB_PASSWORD'))

@app.context_processor
def common():
    return dict(is_preview=preview())

@app.after_request
def no_cache(response):
    if not response.mimetype.startswith(('text/css','application/javascript','text/javascript')):
        response.headers['Cache-Control'] = 'no-store'
    return response

@app.get('/')
def index():
    if preview():
        counts = dict(mahasiswa=len(STUDENTS), matakuliah=len(COURSES), krs=len(KRS))
    else:
        counts = query(COUNT_SQL)[0]
    return render_template('index.html', active='home', counts=counts)

@app.get('/materi')
def materials():
    # The actual files remain served by Nginx at /materi/.
    return render_template('materials.html', active='materi')

@app.get('/<section>')
def directory(section):
    if section not in PAGES:
        abort(404)
    page = PAGES[section]
    if section == 'matakuliah':
        rows = page['sample'] if preview() else query(page['query'])
    else:
        if not g.user:
            return redirect(url_for('auth.login'))
        if g.user['role'] == 'admin':
            rows = query(page['query'])
        elif section == 'mahasiswa':
            rows = query('SELECT nim,nama,prodi,angkatan FROM public.mahasiswa WHERE nim=%s', (g.user['nim'],))
        else:
            rows = query('''SELECT k.nim,m.nama AS mahasiswa,k.kode,mk.nama AS matakuliah,mk.sks,k.semester
                  FROM public.krs k JOIN public.mahasiswa m ON k.nim=m.nim
                  JOIN public.matakuliah mk ON k.kode=mk.kode WHERE k.nim=%s ORDER BY k.semester DESC,k.kode''', (g.user['nim'],))
    return render_template('directory.html', active=section, page=page, rows=rows, locked=False)

@app.get('/profil')
def profile():
    if not g.user:
        return redirect(url_for('auth.login'))
    if g.user['role'] == 'admin':
        return redirect(url_for('admin.dashboard'))
    rows = query('SELECT nim,nama,prodi,angkatan FROM public.mahasiswa WHERE nim=%s', (g.user['nim'],))
    if not rows: abort(404)
    return render_template('user/profile.html', active='profil', student=rows[0])

@app.get('/health')
def health():
    return jsonify(status='ok', service='portal-kel03')

@app.get('/health/db')
def health_db():
    if preview():
        return jsonify(status='not_configured'), 503
    try:
        query('SELECT 1')
        return jsonify(status='ok'), 200
    except psycopg.Error:
        app.logger.warning('Database health check failed')
        return jsonify(status='unavailable'), 503

@app.errorhandler(psycopg.Error)
def database_error(error):
    app.logger.warning('Portal database query failed: %s', type(error).__name__)
    return render_template('error.html', active='', code='503', title='Data belum tersedia', message='Koneksi atau query database belum berhasil. Silakan hubungi pengelola portal.'), 503

@app.errorhandler(404)
def not_found(error):
    return render_template('error.html', active='', code='404', title='Halaman tidak ditemukan', message='Alamat yang kamu buka tidak tersedia.'), 404

@app.errorhandler(403)
def forbidden(error):
    return render_template('error.html', active='', code='403', title='Akses ditolak', message='Akun ini tidak memiliki izin untuk halaman tersebut.'), 403

@app.errorhandler(400)
def bad_request(error):
    return render_template('error.html', active='', code='400', title='Permintaan tidak valid', message='Muat ulang halaman dan coba lagi.'), 400
