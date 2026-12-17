USE SekarMelati_Miniworld;
GO

-- 1. Seed level_utang
MERGE dbo.level_utang AS target
USING (
    VALUES
        (N'Rendah', 0,       500000),
        (N'Sedang', 500000,  2000000),
        (N'Tinggi', 2000000, NULL),
        (N'Kritis', 2000000, NULL)
) AS src (nama_level, batas_min_piutang, batas_max_piutang)
ON target.nama_level = src.nama_level
WHEN MATCHED THEN
    UPDATE SET batas_min_piutang = src.batas_min_piutang, batas_max_piutang = src.batas_max_piutang
WHEN NOT MATCHED THEN
    INSERT (nama_level, batas_min_piutang, batas_max_piutang)
    VALUES (src.nama_level, src.batas_min_piutang, src.batas_max_piutang);
GO

-- 2. Seed contoh ekspedisi
MERGE dbo.ekspedisi AS target
USING (
    VALUES
        (N'TOKO',   N'Kurir Toko Sekar Melati', N'Same Day'),
        (N'JNE',    N'JNE Express',             N'REG'),
        (N'JNT',    N'J&T Express',             N'EZ'),
        (N'SICEPAT',N'SiCepat Ekspres',         N'REG')
) AS src (kode_ekspedisi, nama_ekspedisi, layanan_default)
ON target.kode_ekspedisi = src.kode_ekspedisi
WHEN NOT MATCHED THEN
    INSERT (kode_ekspedisi, nama_ekspedisi, layanan_default)
    VALUES (src.kode_ekspedisi, src.nama_ekspedisi, src.layanan_default);
GO

-- 3. Seed contoh supplier
MERGE dbo.suppliers AS target
USING (
    VALUES
        (N'SUP-001', N'Toko Kain Nusantara',   N'Bapak Hendra', N'081234567890', N'Pasar Tanah Abang Blok A', N'Kain'),
        (N'SUP-002', N'Mitra Benang & Payet',  N'Ibu Sari',     N'081298765432', N'Jl. Cipadu Raya No. 12',   N'Aksesoris')
) AS src (kode_supplier, nama_supplier, kontak_person, no_telepon, alamat, kategori)
ON target.kode_supplier = src.kode_supplier
WHEN NOT MATCHED THEN
    INSERT (kode_supplier, nama_supplier, kontak_person, no_telepon, alamat, kategori)
    VALUES (src.kode_supplier, src.nama_supplier, src.kontak_person, src.no_telepon, src.alamat, src.kategori);
GO

-- 4. Seed contoh pegawai internal
INSERT INTO dbo.pegawai_internal (nama_pegawai, divisi, no_telepon)
SELECT src.nama_pegawai, src.divisi, src.no_telepon
FROM (
    VALUES
        (N'Pak Slamet', N'Pemotongan',      N'081311112222'),
        (N'Bu Yanti',   N'Penjahitan',      N'081322223333'),
        (N'Mbak Rina',  N'Bordir/Payet',    N'081333334444'),
        (N'Mas Budi',   N'Quality Control', N'081344445555')
) AS src (nama_pegawai, divisi, no_telepon)
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.pegawai_internal p WHERE p.nama_pegawai = src.nama_pegawai AND p.divisi = src.divisi
);
GO
