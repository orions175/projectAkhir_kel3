-- db/schema.sql : skema portal akademik mini. Idempoten.
-- Jalankan sebagai superuser postgres; semua objek dimiliki portal_owner.
SET ROLE portal_owner;

CREATE TABLE IF NOT EXISTS mahasiswa (
    nim       varchar(12) PRIMARY KEY,
    nama      text        NOT NULL,
    prodi     text        NOT NULL,
    angkatan  smallint    NOT NULL CHECK (angkatan BETWEEN 2000 AND 2100)
);

CREATE TABLE IF NOT EXISTS matakuliah (
    kode  varchar(10) PRIMARY KEY,
    nama  text        NOT NULL,
    sks   smallint    NOT NULL CHECK (sks BETWEEN 1 AND 6)
);

CREATE TABLE IF NOT EXISTS krs (
    id        bigserial PRIMARY KEY,
    nim       varchar(12) NOT NULL REFERENCES mahasiswa(nim),
    kode      varchar(10) NOT NULL REFERENCES matakuliah(kode),
    semester  varchar(10) NOT NULL,          -- contoh: 2026-1
    UNIQUE (nim, kode, semester)
);

CREATE INDEX IF NOT EXISTS krs_nim_idx ON krs(nim);

RESET ROLE;
