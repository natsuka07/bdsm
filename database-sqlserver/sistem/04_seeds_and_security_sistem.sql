USE SekarMelati_Sistem;
GO

-- 1. Seed Pengaturan Sistem (aturan bisnis & keamanan dikendalikan dari database)
MERGE dbo.pengaturan_sistem AS target
USING (
    VALUES
        (N'ZONA_WAKTU_OFFSET_JAM',         N'7',       N'INT',     N'Umum',      N'Offset jam zona waktu bisnis terhadap UTC (WIB = 7)'),
        (N'MAX_FAILED_LOGIN',              N'3',       N'INT',     N'Keamanan',  N'Batas percobaan login gagal sebelum akun dikunci'),
        (N'LOCKOUT_MINUTES',               N'15',      N'INT',     N'Keamanan',  N'Durasi penguncian akun dalam menit'),
        (N'PREFIX_NO_PESANAN',             N'SM-',     N'STRING',  N'Pesanan',   N'Awalan nomor nota pesanan'),
        (N'PREFIX_NO_PENGIRIMAN',          N'KRM-',    N'STRING',  N'Pengiriman',N'Awalan nomor dokumen pengiriman'),
        (N'BATAS_PIUTANG_RENDAH',          N'500000',  N'DECIMAL', N'Piutang',   N'Batas atas nominal piutang kategori Rendah'),
        (N'BATAS_PIUTANG_TINGGI',          N'2000000', N'DECIMAL', N'Piutang',   N'Batas atas nominal piutang kategori Sedang (> ini = Tinggi)'),
        (N'BATAS_TELAT_SEDANG_HARI',       N'14',      N'INT',     N'Piutang',   N'Batas hari keterlambatan kategori Sedang'),
        (N'BATAS_TELAT_KRITIS_HARI',       N'30',      N'INT',     N'Piutang',   N'Batas hari keterlambatan memicu kategori Kritis'),
        (N'BATAS_RASIO_FREK_SERING',       N'40',      N'DECIMAL', N'Piutang',   N'Persentase rasio utang minimum kategori Sering'),
        (N'BATAS_RASIO_FREK_SANGAT_SERING',N'70',      N'DECIMAL', N'Piutang',   N'Persentase rasio utang minimum kategori Sangat Sering'),
        (N'BATAS_KALI_TELAT_SANGAT_SERING',N'3',       N'INT',     N'Piutang',   N'Jumlah keterlambatan minimum kategori Sangat Sering'),
        (N'MAKS_RESCHEDULE_TANPA_PEMILIK', N'2',       N'INT',     N'Produksi',  N'Maksimal reschedule sebelum wajib persetujuan Pemilik')
) AS src (kode_pengaturan, nilai, tipe_data, kategori, deskripsi)
ON target.kode_pengaturan = src.kode_pengaturan
WHEN MATCHED THEN
    UPDATE SET
        nilai     = src.nilai,
        tipe_data = src.tipe_data,
        kategori  = src.kategori,
        deskripsi = src.deskripsi
WHEN NOT MATCHED THEN
    INSERT (kode_pengaturan, nilai, tipe_data, kategori, deskripsi)
    VALUES (src.kode_pengaturan, src.nilai, src.tipe_data, src.kategori, src.deskripsi);
GO

-- 2. Seed Admin Awal
INSERT INTO dbo.admins (username, password_hash, full_name, role)
SELECT src.username, src.password_hash, src.full_name, src.role
FROM (
    VALUES
        (N'sukamto', N'$2b$12$s1BQEHcYrG5MtpzLFRfXreTY7n3n3SvTNMbdWw3EVjV2a7muyLa/2', N'Sukamto', N'Pemilik'),
        (N'emy',     N'$2b$12$grqvW1Xx9/CVXAyQ7VBsdeOEQYXVebRESrVvUQEIL87.ji5kj0nE.', N'Emy',     N'Admin'),
        (N'kasir',   N'$2b$12$grqvW1Xx9/CVXAyQ7VBsdeOEQYXVebRESrVvUQEIL87.ji5kj0nE.', N'Kasir',   N'Kasir')
) AS src (username, password_hash, full_name, role)
WHERE NOT EXISTS (SELECT 1 FROM dbo.admins a WHERE a.username = src.username);
GO

-- 3. Security: Append-only audit_logs
DECLARE @app_user SYSNAME = N'sekar_app';
IF DATABASE_PRINCIPAL_ID(@app_user) IS NOT NULL
BEGIN
    DECLARE @sql NVARCHAR(MAX) =
        N'GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::dbo TO ' + QUOTENAME(@app_user) + N'; ' +
        N'GRANT EXECUTE ON SCHEMA::dbo TO ' + QUOTENAME(@app_user) + N'; ' +
        N'DENY UPDATE, DELETE ON dbo.audit_logs TO ' + QUOTENAME(@app_user) + N';';
    EXEC sp_executesql @sql;
END;
GO
