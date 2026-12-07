-- db/seed.sql : data contoh FIKTIF. Idempoten (aman dijalankan ulang).
SET ROLE portal_owner;

INSERT INTO mahasiswa (nim, nama, prodi, angkatan) VALUES
 ('2301001','Andi Pratama','Teknik Informatika',2023),
 ('2301002','Budi Santoso','Teknik Informatika',2023),
 ('2301003','Citra Lestari','Sistem Informasi',2023),
 ('2301004','Dewi Anggraini','Sistem Informasi',2023),
 ('2401001','Eko Wijaya','Teknik Informatika',2024),
 ('2401002','Fitri Handayani','Teknik Komputer',2024),
 ('2401003','Gilang Ramadhan','Teknik Komputer',2024),
 ('2501001','Hana Putri','Teknik Informatika',2025)
ON CONFLICT (nim) DO NOTHING;

INSERT INTO matakuliah (kode, nama, sks) VALUES
 ('IF101','Pengantar Informatika',3),
 ('IF201','Administrasi Server',3),
 ('IF202','Basis Data',3),
 ('IF203','Jaringan Komputer',3),
 ('IF301','Keamanan Sistem',3),
 ('IF302','Komputasi Awan',2)
ON CONFLICT (kode) DO NOTHING;

INSERT INTO krs (nim, kode, semester) VALUES
 ('2301001','IF201','2026-1'),('2301001','IF202','2026-1'),('2301001','IF301','2026-1'),
 ('2301002','IF201','2026-1'),('2301002','IF203','2026-1'),
 ('2301003','IF202','2026-1'),('2301003','IF302','2026-1'),
 ('2301004','IF202','2026-1'),('2301004','IF203','2026-1'),
 ('2401001','IF101','2026-1'),('2401001','IF202','2026-1'),
 ('2401002','IF101','2026-1'),('2401003','IF101','2026-1'),
 ('2501001','IF101','2026-1')
ON CONFLICT (nim, kode, semester) DO NOTHING;

RESET ROLE;
