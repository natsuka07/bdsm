-- ============================================================================
-- SEEDS EKSTENSI (Idempotent, aman dijalankan berulang)
-- ============================================================================

-- 1. Kategori barang
INSERT INTO dbo.kategori_barang (nama_kategori, deskripsi)
SELECT src.nama_kategori, src.deskripsi
FROM (
    VALUES
        (N'Kain & Tekstil', N'Bahan kain utama untuk produksi'),
        (N'Benang & Kancing', N'Aksesoris jahit dan pelengkap'),
        (N'Kemasan', N'Plastik, dus, dan label kemasan')
) AS src (nama_kategori, deskripsi)
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.kategori_barang k WHERE k.nama_kategori = src.nama_kategori
);
GO

-- 2. Pekerja contoh
INSERT INTO dbo.pekerja (kode_pekerja, nama_pekerja, no_kontak, jabatan, tipe_upah, tarif_dasar)
SELECT src.kode_pekerja, src.nama_pekerja, src.no_kontak, src.jabatan, src.tipe_upah, src.tarif_dasar
FROM (
    VALUES
        (N'PKJ-001', N'Siti Aminah',  N'081200000001', N'Penjahit',  N'Borongan', 25000),
        (N'PKJ-002', N'Budi Santoso', N'081200000002', N'Pemotong',  N'Harian',   120000),
        (N'PKJ-003', N'Agus Pratama', N'081200000003', N'Kurir',     N'Harian',   100000)
) AS src (kode_pekerja, nama_pekerja, no_kontak, jabatan, tipe_upah, tarif_dasar)
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.pekerja p WHERE p.kode_pekerja = src.kode_pekerja
);
GO

-- 3. Pihak eksternal contoh (Supplier, Mitra Jahit, Ekspedisi)
INSERT INTO dbo.pihak_eksternal (kode_eksternal, nama_pihak, kategori, pic_nama, no_kontak, termin_pembayaran_hari)
SELECT src.kode_eksternal, src.nama_pihak, src.kategori, src.pic_nama, src.no_kontak, src.termin
FROM (
    VALUES
        (N'EKS-001', N'CV Tekstil Nusantara', N'Supplier Bahan', N'Hendra', N'0215550101', 14),
        (N'EKS-002', N'Rumah Bordir Sejati',  N'Percetakan/Bordir', N'Rina', N'081300000099', 7),
        (N'EKS-003', N'JNE Express',          N'Ekspedisi',      N'CS JNE', N'02129278888', 0)
) AS src (kode_eksternal, nama_pihak, kategori, pic_nama, no_kontak, termin)
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.pihak_eksternal e WHERE e.kode_eksternal = src.kode_eksternal
);
GO

-- 4. Kurir contoh (Internal terhubung ke pekerja PKJ-003, Eksternal terhubung ke EKS-003)
INSERT INTO dbo.kurir (kode_kurir, nama_kurir, tipe_kurir, pekerja_id, eksternal_id, no_kontak, no_plat_kendaraan)
SELECT
    N'KUR-INT-01',
    N'Agus Pratama (Internal)',
    N'Internal',
    (SELECT TOP (1) pekerja_id FROM dbo.pekerja WHERE kode_pekerja = N'PKJ-003'),
    NULL,
    N'081200000003',
    N'B 1234 XYZ'
WHERE NOT EXISTS (SELECT 1 FROM dbo.kurir WHERE kode_kurir = N'KUR-INT-01');

INSERT INTO dbo.kurir (kode_kurir, nama_kurir, tipe_kurir, pekerja_id, eksternal_id, no_kontak, no_plat_kendaraan)
SELECT
    N'KUR-EKS-01',
    N'JNE Express',
    N'Eksternal',
    NULL,
    (SELECT TOP (1) eksternal_id FROM dbo.pihak_eksternal WHERE kode_eksternal = N'EKS-003'),
    N'02129278888',
    NULL
WHERE NOT EXISTS (SELECT 1 FROM dbo.kurir WHERE kode_kurir = N'KUR-EKS-01');
GO

-- 5. Stok barang contoh
INSERT INTO dbo.stok_barang (kode_barang, nama_barang, kategori_id, jenis_barang, satuan, stok_tersedia, stok_minimum, harga_beli_terakhir, eksternal_id_utama, lokasi_rak)
SELECT
    N'BRG-KAIN-01',
    N'Kain Katun Combed 30s Hitam',
    (SELECT TOP (1) kategori_id FROM dbo.kategori_barang WHERE nama_kategori = N'Kain & Tekstil'),
    N'Bahan Baku',
    N'Roll',
    12,
    5,
    1850000,
    (SELECT TOP (1) eksternal_id FROM dbo.pihak_eksternal WHERE kode_eksternal = N'EKS-001'),
    N'RAK-A1'
WHERE NOT EXISTS (SELECT 1 FROM dbo.stok_barang WHERE kode_barang = N'BRG-KAIN-01');

INSERT INTO dbo.stok_barang (kode_barang, nama_barang, kategori_id, jenis_barang, satuan, stok_tersedia, stok_minimum, harga_beli_terakhir, eksternal_id_utama, lokasi_rak)
SELECT
    N'BRG-BNG-01',
    N'Benang Jahit Hitam 5000y',
    (SELECT TOP (1) kategori_id FROM dbo.kategori_barang WHERE nama_kategori = N'Benang & Kancing'),
    N'Aksesoris',
    N'Cones',
    40,
    10,
    18000,
    (SELECT TOP (1) eksternal_id FROM dbo.pihak_eksternal WHERE kode_eksternal = N'EKS-001'),
    N'RAK-B2'
WHERE NOT EXISTS (SELECT 1 FROM dbo.stok_barang WHERE kode_barang = N'BRG-BNG-01');
GO
