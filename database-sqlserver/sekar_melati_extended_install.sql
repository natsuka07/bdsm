-- ============================================================================
-- SEKAR MELATI - INSTALL / ALTER SCRIPT (satu file) - SQL Server (T-SQL)
-- Target : SQL Server 2016+ (2019/2022/Azure SQL OK).
-- Aman dijalankan BERULANG KALI (idempotent):
--   * Tabel & index           : IF OBJECT_ID IS NULL / sys.indexes check
--   * Function/View/SP/Trigger: CREATE OR ALTER
--   * Seed                    : MERGE / WHERE NOT EXISTS
-- Cara pakai:
--   sqlcmd -S localhost -d sekar_melati_db -i sekar_melati_install.sql
--   atau buka di SSMS / Azure Data Studio lalu Execute (F5).
-- ============================================================================

SET NOCOUNT ON;
GO

-- ======================================================================
-- 0. HELPER
-- ======================================================================

-- >>> schema/00_helpers.sql
-- Helper umum (dipakai default kolom, view, SP, dan trigger) - SQL Server 2016+.
-- Zona waktu bisnis = WIB (UTC+7); semua timestamp disimpan sebagai DATETIME2 (UTC).

-- Tanggal "hari ini" menurut WIB (UTC+7).
CREATE OR ALTER FUNCTION dbo.fn_hari_ini()
RETURNS DATE
AS
BEGIN
    RETURN CAST(DATEADD(HOUR, 7, SYSUTCDATETIME()) AS DATE);
END;
GO

-- True bila teks adalah JSON object / array yang valid.
CREATE OR ALTER FUNCTION dbo.fn_is_json_container(@text NVARCHAR(MAX))
RETURNS BIT
AS
BEGIN
    IF @text IS NULL
        RETURN 0;

    DECLARE @trimmed NVARCHAR(MAX) = LTRIM(@text);
    IF LEFT(@trimmed, 1) NOT IN (N'{', N'[')
        RETURN 0;

    IF ISJSON(@text) = 1
        RETURN 1;

    RETURN 0;
END;
GO

-- Menyimpan konteks audit ke SESSION_CONTEXT (berlaku pada koneksi/sesi aktif).
CREATE OR ALTER PROCEDURE dbo.sp_set_audit_ctx
    @admin_id       UNIQUEIDENTIFIER = NULL,
    @admin_username NVARCHAR(50)     = NULL,
    @ip_address     NVARCHAR(45)     = NULL,
    @user_agent     NVARCHAR(500)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC sp_set_session_context @key = N'admin_id',       @value = @admin_id,       @read_only = 0;
    EXEC sp_set_session_context @key = N'admin_username', @value = @admin_username, @read_only = 0;
    EXEC sp_set_session_context @key = N'ip_address',     @value = @ip_address,     @read_only = 0;
    EXEC sp_set_session_context @key = N'user_agent',     @value = @user_agent,     @read_only = 0;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_ctx(@key NVARCHAR(128))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    RETURN NULLIF(CAST(SESSION_CONTEXT(@key) AS NVARCHAR(MAX)), N'');
END;
GO

-- Membaca nilai UUID dari SESSION_CONTEXT; NULL bila kosong / bukan UUID valid.
CREATE OR ALTER FUNCTION dbo.fn_ctx_uuid(@key NVARCHAR(128))
RETURNS UNIQUEIDENTIFIER
AS
BEGIN
    RETURN TRY_CAST(SESSION_CONTEXT(@key) AS UNIQUEIDENTIFIER);
END;
GO

-- ======================================================================
-- 1. TABEL & INDEX
-- ======================================================================

-- >>> schema/01_tables_and_indexes.sql
-- Skema tabel & index (SQL Server 2016+). Aman dijalankan berulang (IF OBJECT_ID IS NULL).

-- 1. Tabel admins (TSD 4.3a & TSD 5.1 sp_catat_percobaan_login)
IF OBJECT_ID(N'dbo.admins', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.admins (
        admin_id           UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_admins_id DEFAULT NEWID() CONSTRAINT pk_admins PRIMARY KEY,
        username           NVARCHAR(50)     NOT NULL CONSTRAINT uq_admins_username UNIQUE,
        password_hash      NVARCHAR(255)    NOT NULL,
        full_name          NVARCHAR(100)    NOT NULL,
        role               NVARCHAR(20)     NOT NULL CONSTRAINT ck_admins_role CHECK (role IN (N'Pemilik', N'Admin', N'Kasir')),
        is_active          BIT              NOT NULL CONSTRAINT df_admins_is_active DEFAULT 1,
        failed_login_count INT              NOT NULL CONSTRAINT df_admins_failed_login DEFAULT 0,
        locked_until       DATETIME2        NULL,
        last_login_at      DATETIME2        NULL,
        active_jti         NVARCHAR(64)     NULL,
        created_at         DATETIME2        NOT NULL CONSTRAINT df_admins_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 2. Tabel revoked_tokens (TSD 3.3b & TSD 6.2)
IF OBJECT_ID(N'dbo.revoked_tokens', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.revoked_tokens (
        jti        NVARCHAR(100)    NOT NULL CONSTRAINT pk_revoked_tokens PRIMARY KEY,
        admin_id   UNIQUEIDENTIFIER NULL CONSTRAINT fk_revoked_tokens_admin REFERENCES dbo.admins(admin_id) ON DELETE SET NULL,
        expires_at DATETIME2        NOT NULL,
        revoked_at DATETIME2        NOT NULL CONSTRAINT df_revoked_tokens_revoked_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 3. Tabel customers (TSD 4.3b)
IF OBJECT_ID(N'dbo.customers', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.customers (
        customer_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_customers_id DEFAULT NEWID() CONSTRAINT pk_customers PRIMARY KEY,
        nama_customer NVARCHAR(100)    NOT NULL,
        no_kontak     NVARCHAR(20)     NOT NULL,
        created_at    DATETIME2        NOT NULL CONSTRAINT df_customers_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 4. Tabel pesanan (TSD 4.3c & TSD 5.4 trg_update_status_pesanan)
IF OBJECT_ID(N'dbo.pesanan', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pesanan (
        pesanan_id     UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pesanan_id DEFAULT NEWID() CONSTRAINT pk_pesanan PRIMARY KEY,
        no_pesanan     NVARCHAR(20)     NOT NULL CONSTRAINT uq_pesanan_no_pesanan UNIQUE,
        customer_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pesanan_customer REFERENCES dbo.customers(customer_id),
        admin_id       UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pesanan_admin REFERENCES dbo.admins(admin_id),
        tanggal_masuk  DATE             NOT NULL CONSTRAINT df_pesanan_tanggal_masuk DEFAULT dbo.fn_hari_ini(),
        tenggat        DATE             NOT NULL,
        harga_total    DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_pesanan_harga_total CHECK (harga_total > 0),
        status_pesanan NVARCHAR(20)     NOT NULL CONSTRAINT df_pesanan_status DEFAULT N'Belum Lunas'
            CONSTRAINT ck_pesanan_status CHECK (status_pesanan IN (N'Belum Lunas', N'Lunas')),
        tanggal_lunas  DATE             NULL,
        created_at     DATETIME2        NOT NULL CONSTRAINT df_pesanan_created_at DEFAULT SYSUTCDATETIME(),
        CONSTRAINT ck_pesanan_tenggat CHECK (tenggat >= tanggal_masuk)
    );
END;
GO

-- 5. Tabel item_pesanan (TSD 4.3d)
IF OBJECT_ID(N'dbo.item_pesanan', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.item_pesanan (
        item_id         UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_item_pesanan_id DEFAULT NEWID() CONSTRAINT pk_item_pesanan PRIMARY KEY,
        pesanan_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_item_pesanan_pesanan REFERENCES dbo.pesanan(pesanan_id) ON DELETE CASCADE,
        rincian_pesanan NVARCHAR(200)    NOT NULL,
        jumlah          INT              NOT NULL CONSTRAINT ck_item_pesanan_jumlah CHECK (jumlah > 0),
        harga_per_item  DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_item_pesanan_harga CHECK (harga_per_item > 0)
    );
END;
GO

-- 6. Tabel pembayaran (TSD 4.3e)
IF OBJECT_ID(N'dbo.pembayaran', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pembayaran (
        pembayaran_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pembayaran_id DEFAULT NEWID() CONSTRAINT pk_pembayaran PRIMARY KEY,
        pesanan_id       UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pembayaran_pesanan REFERENCES dbo.pesanan(pesanan_id),
        admin_id         UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pembayaran_admin REFERENCES dbo.admins(admin_id),
        tanggal_bayar    DATE             NOT NULL CONSTRAINT df_pembayaran_tanggal_bayar DEFAULT dbo.fn_hari_ini(),
        jumlah           DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_pembayaran_jumlah CHECK (jumlah > 0),
        jenis_pembayaran NVARCHAR(20)     NOT NULL CONSTRAINT ck_pembayaran_jenis CHECK (jenis_pembayaran IN (N'DP', N'Cicilan', N'Pelunasan')),
        created_at       DATETIME2        NOT NULL CONSTRAINT df_pembayaran_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 7. Tabel pengeluaran (TSD 4.3f)
IF OBJECT_ID(N'dbo.pengeluaran', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pengeluaran (
        pengeluaran_id       UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pengeluaran_id DEFAULT NEWID() CONSTRAINT pk_pengeluaran PRIMARY KEY,
        admin_id             UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pengeluaran_admin REFERENCES dbo.admins(admin_id),
        tanggal_pengeluaran  DATE             NOT NULL,
        kategori_pengeluaran NVARCHAR(20)     NOT NULL
            CONSTRAINT ck_pengeluaran_kategori CHECK (kategori_pengeluaran IN (N'Bahan Baku', N'Upah Jahit', N'Listrik', N'Lain-lain')),
        jumlah               DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_pengeluaran_jumlah CHECK (jumlah > 0),
        keterangan           NVARCHAR(255)    NULL,
        created_at           DATETIME2        NOT NULL CONSTRAINT df_pengeluaran_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 8. Tabel level_utang (TSD 4.3g)
IF OBJECT_ID(N'dbo.level_utang', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.level_utang (
        level_id          UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_level_utang_id DEFAULT NEWID() CONSTRAINT pk_level_utang PRIMARY KEY,
        nama_level        NVARCHAR(20)     NOT NULL CONSTRAINT uq_level_utang_nama UNIQUE
            CONSTRAINT ck_level_utang_nama CHECK (nama_level IN (N'Rendah', N'Sedang', N'Tinggi', N'Kritis')),
        batas_min_piutang DECIMAL(12, 2)   NOT NULL,
        batas_max_piutang DECIMAL(12, 2)   NULL
    );
END;
GO

-- 9. Tabel audit_logs (TSD 6.3 - Append-Only). old_values/new_values divalidasi dengan ISJSON.
IF OBJECT_ID(N'dbo.audit_logs', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.audit_logs (
        log_id         UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_audit_logs_id DEFAULT NEWID() CONSTRAINT pk_audit_logs PRIMARY KEY,
        admin_id       UNIQUEIDENTIFIER NULL CONSTRAINT fk_audit_logs_admin REFERENCES dbo.admins(admin_id) ON DELETE SET NULL,
        admin_username NVARCHAR(50)     NOT NULL,
        action_type    NVARCHAR(50)     NOT NULL,
        resource_type  NVARCHAR(50)     NULL,
        resource_id    UNIQUEIDENTIFIER NULL,
        old_values     NVARCHAR(MAX)    NULL CONSTRAINT ck_audit_logs_old_json CHECK (old_values IS NULL OR ISJSON(old_values) = 1),
        new_values     NVARCHAR(MAX)    NULL CONSTRAINT ck_audit_logs_new_json CHECK (new_values IS NULL OR ISJSON(new_values) = 1),
        ip_address     NVARCHAR(45)     NOT NULL,
        user_agent     NVARCHAR(500)    NULL,
        created_at     DATETIME2        NOT NULL CONSTRAINT df_audit_logs_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 10. Tabel password_reset_tokens (Lupa password via email pemilik)
IF OBJECT_ID(N'dbo.password_reset_tokens', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.password_reset_tokens (
        token_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_password_reset_tokens_id DEFAULT NEWID() CONSTRAINT pk_password_reset_tokens PRIMARY KEY,
        admin_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_password_reset_tokens_admin REFERENCES dbo.admins(admin_id) ON DELETE CASCADE,
        token_hash NVARCHAR(128)    NOT NULL,
        expires_at DATETIME2        NOT NULL,
        used_at    DATETIME2        NULL,
        created_at DATETIME2        NOT NULL CONSTRAINT df_password_reset_tokens_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- Indexing Strategy (TSD 4.3)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pesanan_customer_id' AND object_id = OBJECT_ID(N'dbo.pesanan'))
    CREATE INDEX ix_pesanan_customer_id ON dbo.pesanan(customer_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pesanan_status_pesanan' AND object_id = OBJECT_ID(N'dbo.pesanan'))
    CREATE INDEX ix_pesanan_status_pesanan ON dbo.pesanan(status_pesanan);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pembayaran_pesanan_id' AND object_id = OBJECT_ID(N'dbo.pembayaran'))
    CREATE INDEX ix_pembayaran_pesanan_id ON dbo.pembayaran(pesanan_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_audit_logs_admin_id' AND object_id = OBJECT_ID(N'dbo.audit_logs'))
    CREATE INDEX ix_audit_logs_admin_id ON dbo.audit_logs(admin_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_audit_logs_created_at' AND object_id = OBJECT_ID(N'dbo.audit_logs'))
    CREATE INDEX ix_audit_logs_created_at ON dbo.audit_logs(created_at DESC);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_revoked_tokens_expires_at' AND object_id = OBJECT_ID(N'dbo.revoked_tokens'))
    CREATE INDEX ix_revoked_tokens_expires_at ON dbo.revoked_tokens(expires_at);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_password_reset_tokens_admin_id' AND object_id = OBJECT_ID(N'dbo.password_reset_tokens'))
    CREATE INDEX ix_password_reset_tokens_admin_id ON dbo.password_reset_tokens(admin_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_password_reset_tokens_expires_at' AND object_id = OBJECT_ID(N'dbo.password_reset_tokens'))
    CREATE INDEX ix_password_reset_tokens_expires_at ON dbo.password_reset_tokens(expires_at);
GO

-- ======================================================================
-- 2. FUNCTIONS
-- ======================================================================

-- >>> functions/fn_hitung_frekuensi_utang.sql
-- fn_hitung_frekuensi_utang (TSD 5.2 / FSD-2.9)
-- Rasio >= 70 ATAU keterlambatan >= 3 kali -> 'Sangat Sering'; 40-69 -> 'Sering'; < 40 -> 'Jarang'.
CREATE OR ALTER FUNCTION dbo.fn_hitung_frekuensi_utang(
    @ratio      DECIMAL(5, 2),
    @late_count INT
)
RETURNS NVARCHAR(20)
AS
BEGIN
    RETURN CASE
        WHEN COALESCE(@ratio, 0) >= 70 OR COALESCE(@late_count, 0) >= 3 THEN N'Sangat Sering'
        WHEN COALESCE(@ratio, 0) >= 40 THEN N'Sering'
        ELSE N'Jarang'
    END;
END;
GO

-- >>> functions/fn_hitung_total_dibayar.sql
-- fn_hitung_total_dibayar (TSD 5.2): total pembayaran satu pesanan, 0 bila belum ada.
CREATE OR ALTER FUNCTION dbo.fn_hitung_total_dibayar(@pesanan_id UNIQUEIDENTIFIER)
RETURNS DECIMAL(12, 2)
AS
BEGIN
    DECLARE @total DECIMAL(12, 2);
    SELECT @total = COALESCE(SUM(b.jumlah), 0)
    FROM dbo.pembayaran b
    WHERE b.pesanan_id = @pesanan_id;

    RETURN COALESCE(@total, 0);
END;
GO

-- >>> functions/fn_hitung_sisa_piutang.sql
-- fn_hitung_sisa_piutang (TSD 5.2): harga_total - total dibayar.
-- Bernilai 0 bila pesanan lunas atau tidak ditemukan.
CREATE OR ALTER FUNCTION dbo.fn_hitung_sisa_piutang(@pesanan_id UNIQUEIDENTIFIER)
RETURNS DECIMAL(12, 2)
AS
BEGIN
    DECLARE @sisa DECIMAL(12, 2);
    SELECT @sisa = CASE
        WHEN ps.harga_total - dbo.fn_hitung_total_dibayar(ps.pesanan_id) > 0
            THEN ps.harga_total - dbo.fn_hitung_total_dibayar(ps.pesanan_id)
        ELSE 0
    END
    FROM dbo.pesanan ps
    WHERE ps.pesanan_id = @pesanan_id;

    RETURN COALESCE(@sisa, 0);
END;
GO

-- >>> functions/fn_riwayat_pembayaran.sql
-- fn_riwayat_pembayaran (TSD 5.2): riwayat pembayaran satu pesanan (inline table-valued).
-- Urutkan di sisi pemanggil: SELECT * FROM dbo.fn_riwayat_pembayaran(@pesanan_id) ORDER BY tanggal_bayar DESC;
CREATE OR ALTER FUNCTION dbo.fn_riwayat_pembayaran(@pesanan_id UNIQUEIDENTIFIER)
RETURNS TABLE
AS
RETURN (
    SELECT b.tanggal_bayar, b.jenis_pembayaran, b.jumlah
    FROM dbo.pembayaran b
    WHERE b.pesanan_id = @pesanan_id
);
GO

-- >>> functions/fn_tentukan_level_utang.sql
-- fn_tentukan_level_utang (TSD 5.2 / FSD-2.10)
-- Level nominal : < 500rb Rendah | 500rb-2jt Sedang | > 2jt Tinggi
-- Level waktu   : telat 0 Rendah | 1-14 hari Sedang | >= 15 hari Tinggi
-- Diambil yang tertinggi (AF-1). Kritis bila (> 2jt DAN telat > 30 hari)
-- ATAU (frekuensi 'Sangat Sering' DAN telat > 30 hari). Data kosong -> 'Sedang' (EF-1).
CREATE OR ALTER FUNCTION dbo.fn_tentukan_level_utang(
    @remaining DECIMAL(12, 2),
    @days_late INT,
    @freq      NVARCHAR(20)
)
RETURNS NVARCHAR(20)
AS
BEGIN
    IF @remaining IS NULL OR @days_late IS NULL
        RETURN N'Sedang';

    IF (@remaining > 2000000 AND @days_late > 30)
       OR (@freq = N'Sangat Sering' AND @days_late > 30)
        RETURN N'Kritis';

    DECLARE @rank_nominal INT = CASE
        WHEN @remaining < 500000 THEN 1
        WHEN @remaining <= 2000000 THEN 2
        ELSE 3
    END;

    DECLARE @rank_waktu INT = CASE
        WHEN @days_late <= 0 THEN 1
        WHEN @days_late <= 14 THEN 2
        ELSE 3
    END;

    DECLARE @max_rank INT = CASE
        WHEN @rank_nominal >= @rank_waktu THEN @rank_nominal
        ELSE @rank_waktu
    END;

    RETURN CASE @max_rank
        WHEN 1 THEN N'Rendah'
        WHEN 2 THEN N'Sedang'
        ELSE N'Tinggi'
    END;
END;
GO

-- ======================================================================
-- 3. VIEWS
-- ======================================================================

-- >>> views/v_audit_detail.sql
-- v_audit_detail (TSD 5.3)
CREATE OR ALTER VIEW dbo.v_audit_detail AS
SELECT
    log_id,
    created_at,
    admin_username,
    action_type,
    resource_type,
    resource_id,
    old_values,
    new_values,
    ip_address,
    user_agent
FROM dbo.audit_logs;
GO

-- >>> views/v_total_pembayaran.sql
-- v_total_pembayaran (TSD 5.3): agregasi pembayaran per pesanan.
-- late_count = jumlah pembayaran yang dilakukan SETELAH tenggat pesanan (FSD-2.9 langkah 3).
CREATE OR ALTER VIEW dbo.v_total_pembayaran AS
SELECT
    p.pesanan_id,
    SUM(b.jumlah) AS total_paid,
    COUNT(*) AS payment_count,
    SUM(CASE WHEN b.tanggal_bayar > p.tenggat THEN 1 ELSE 0 END) AS late_count
FROM dbo.pembayaran b
INNER JOIN dbo.pesanan p ON p.pesanan_id = b.pesanan_id
GROUP BY p.pesanan_id;
GO

-- >>> views/v_ringkasan_pesanan.sql
-- v_ringkasan_pesanan (TSD 5.3): ringkasan pesanan = total, terbayar, sisa, keterlambatan.
-- days_late: hari lewat tenggat untuk pesanan yang MASIH Belum Lunas (tanggal WIB).
CREATE OR ALTER VIEW dbo.v_ringkasan_pesanan AS
SELECT
    p.pesanan_id,
    p.no_pesanan,
    p.customer_id,
    c.nama_customer,
    p.tanggal_masuk,
    p.tenggat,
    p.tanggal_lunas,
    p.harga_total,
    COALESCE(t.total_paid, 0) AS total_paid,
    p.harga_total - COALESCE(t.total_paid, 0) AS remaining_debt,
    COALESCE(t.payment_count, 0) AS payment_count,
    COALESCE(t.late_count, 0) AS late_count,
    CASE
        WHEN p.status_pesanan = N'Belum Lunas' AND h.hari_ini > p.tenggat
            THEN DATEDIFF(DAY, p.tenggat, h.hari_ini)
        ELSE 0
    END AS days_late,
    p.status_pesanan
FROM dbo.pesanan p
INNER JOIN dbo.customers c ON c.customer_id = p.customer_id
LEFT JOIN dbo.v_total_pembayaran t ON t.pesanan_id = p.pesanan_id
CROSS APPLY (SELECT dbo.fn_hari_ini() AS hari_ini) h;
GO

-- >>> views/v_daftar_piutang.sql
-- v_daftar_piutang (TSD 5.3 / FSD-2.5): pesanan berstatus Belum Lunas.
CREATE OR ALTER VIEW dbo.v_daftar_piutang AS
SELECT
    customer_id,
    nama_customer,
    pesanan_id,
    no_pesanan,
    harga_total,
    remaining_debt,
    tenggat,
    status_pesanan
FROM dbo.v_ringkasan_pesanan
WHERE status_pesanan = N'Belum Lunas';
GO

-- >>> views/v_frekuensi_utang.sql
-- v_frekuensi_utang (TSD 5.3 / FSD-2.9): statistik berutang per pelanggan.
-- Pesanan dianggap "berutang" bila belum lunas ATAU lunasnya setelah tanggal masuk
-- (artinya tidak dibayar penuh di hari pemesanan).
CREATE OR ALTER VIEW dbo.v_frekuensi_utang AS
SELECT
    customer_id,
    nama_customer,
    COUNT(*) AS total_pesanan,
    SUM(CASE WHEN status_pesanan = N'Belum Lunas' OR tanggal_lunas > tanggal_masuk THEN 1 ELSE 0 END) AS debt_pesanan,
    SUM(late_count) AS total_late,
    SUM(remaining_debt) AS total_debt,
    MAX(days_late) AS max_days_late
FROM dbo.v_ringkasan_pesanan
GROUP BY customer_id, nama_customer;
GO

-- >>> views/v_laporan_level_utang.sql
-- v_laporan_level_utang (TSD 5.3 / FSD-2.8 - 2.10): level utang per pelanggan yang MASIH berutang.
-- AF-1 FSD-2.9: pelanggan dengan 1 pesanan dikategorikan dari status keterlambatan pesanan itu saja
-- (rasio 100% / 0%), bukan dari rasio, supaya pelanggan baru tidak otomatis 'Sangat Sering'.
CREATE OR ALTER VIEW dbo.v_laporan_level_utang AS
SELECT
    f.customer_id,
    f.nama_customer,
    f.total_debt,
    fr.freq_category,
    f.total_late,
    f.max_days_late AS days_late,
    lv.debt_level
FROM dbo.v_frekuensi_utang f
CROSS APPLY (
    SELECT dbo.fn_hitung_frekuensi_utang(
        CAST(
            CASE
                WHEN f.total_pesanan = 1
                    THEN CASE WHEN f.total_late > 0 OR f.max_days_late > 0 THEN 100 ELSE 0 END
                ELSE 100.0 * f.debt_pesanan / NULLIF(f.total_pesanan, 0)
            END AS DECIMAL(5, 2)
        ),
        f.total_late
    ) AS freq_category
) fr
CROSS APPLY (
    SELECT dbo.fn_tentukan_level_utang(f.total_debt, f.max_days_late, fr.freq_category) AS debt_level
) lv
WHERE f.total_debt > 0;
GO

-- >>> views/v_riwayat_transaksi.sql
-- v_riwayat_transaksi (TSD 5.3 / FSD-2.6): sumber pencarian riwayat.
CREATE OR ALTER VIEW dbo.v_riwayat_transaksi AS
SELECT
    pesanan_id,
    no_pesanan,
    nama_customer,
    tanggal_masuk,
    harga_total,
    total_paid,
    remaining_debt,
    status_pesanan
FROM dbo.v_ringkasan_pesanan;
GO

-- ======================================================================
-- 4. TRIGGERS
-- ======================================================================

-- >>> triggers/trg_update_status_pesanan.sql
-- trg_update_status_pesanan (TSD 5.4): status Lunas ditentukan di database.
-- Bila akumulasi pembayaran >= harga_total dan status masih Belum Lunas ->
-- status_pesanan = 'Lunas', tanggal_lunas = tanggal bayar terakhir.
CREATE OR ALTER TRIGGER dbo.trg_update_status_pesanan
ON dbo.pembayaran
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE ps
    SET ps.status_pesanan = N'Lunas',
        ps.tanggal_lunas  = x.tanggal_terakhir
    FROM dbo.pesanan ps
    INNER JOIN (
        SELECT
            b.pesanan_id,
            SUM(b.jumlah)        AS total_bayar,
            MAX(b.tanggal_bayar) AS tanggal_terakhir
        FROM dbo.pembayaran b
        INNER JOIN (SELECT DISTINCT pesanan_id FROM INSERTED) ins
            ON ins.pesanan_id = b.pesanan_id
        GROUP BY b.pesanan_id
    ) x ON ps.pesanan_id = x.pesanan_id
    WHERE ps.status_pesanan = N'Belum Lunas'
      AND x.total_bayar >= ps.harga_total;
END;
GO

-- >>> triggers/trg_audit_login.sql
-- trg_audit_login (TSD 5.4): login berhasil, gagal, dan lockout dicatat dari perubahan tabel admins
-- yang dilakukan sp_catat_percobaan_login. IP dari SESSION_CONTEXT('ip_address').
-- action_type: LOGIN_SUCCESS | LOGIN_FAILED | LOGIN_LOCKED.
-- Kegagalan menulis log tidak boleh membatalkan login (TRY/CATCH).
CREATE OR ALTER TRIGGER dbo.trg_audit_login
ON dbo.admins
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT (UPDATE(last_login_at) OR UPDATE(failed_login_count) OR UPDATE(locked_until))
        RETURN;

    BEGIN TRY
        INSERT INTO dbo.audit_logs (
            admin_id,
            admin_username,
            action_type,
            resource_type,
            resource_id,
            old_values,
            new_values,
            ip_address,
            user_agent
        )
        SELECT
            i.admin_id,
            i.username,
            CASE
                WHEN flags.v_success = 1 THEN N'LOGIN_SUCCESS'
                WHEN flags.v_locked  = 1 THEN N'LOGIN_LOCKED'
                ELSE N'LOGIN_FAILED'
            END,
            N'Autentikasi',
            i.admin_id,
            NULL,
            (
                SELECT
                    CASE
                        WHEN flags.v_success = 1 THEN N'Berhasil'
                        WHEN flags.v_locked  = 1 THEN N'Terkunci'
                        ELSE N'Gagal'
                    END AS hasil,
                    i.failed_login_count AS percobaan_gagal
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            ),
            COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
            dbo.fn_ctx(N'user_agent')
        FROM INSERTED i
        INNER JOIN DELETED d ON d.admin_id = i.admin_id
        CROSS APPLY (
            SELECT
                CASE
                    WHEN i.last_login_at IS NOT NULL
                     AND (d.last_login_at IS NULL OR i.last_login_at > d.last_login_at)
                        THEN 1 ELSE 0
                END AS v_success,
                CASE
                    WHEN i.locked_until IS NOT NULL
                     AND (d.locked_until IS NULL OR i.locked_until <> d.locked_until)
                        THEN 1 ELSE 0
                END AS v_locked,
                CASE
                    WHEN i.failed_login_count <> d.failed_login_count AND i.failed_login_count > 0
                        THEN 1 ELSE 0
                END AS v_failed
        ) flags
        WHERE flags.v_success = 1 OR flags.v_locked = 1 OR flags.v_failed = 1;
    END TRY
    BEGIN CATCH
        -- Sengaja ditelan: proses login tetap berjalan.
    END CATCH;
END;
GO

-- >>> triggers/trg_audit_pembayaran.sql
-- trg_audit_pembayaran (TSD 5.4): PAYMENT_CREATED ke audit_logs.
CREATE OR ALTER TRIGGER dbo.trg_audit_pembayaran
ON dbo.pembayaran
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.audit_logs (
        admin_id,
        admin_username,
        action_type,
        resource_type,
        resource_id,
        old_values,
        new_values,
        ip_address,
        user_agent
    )
    SELECT
        dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(dbo.fn_ctx(N'admin_username'), N'system'),
        N'PAYMENT_CREATED',
        N'pembayaran',
        i.pembayaran_id,
        NULL,
        (
            SELECT
                i.pesanan_id,
                i.jumlah,
                i.jenis_pembayaran
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
        dbo.fn_ctx(N'user_agent')
    FROM INSERTED i;
END;
GO

-- >>> triggers/trg_audit_pengeluaran.sql
-- trg_audit_pengeluaran (TSD 5.4): EXPENSE_CREATED ke audit_logs.
CREATE OR ALTER TRIGGER dbo.trg_audit_pengeluaran
ON dbo.pengeluaran
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.audit_logs (
        admin_id,
        admin_username,
        action_type,
        resource_type,
        resource_id,
        old_values,
        new_values,
        ip_address,
        user_agent
    )
    SELECT
        dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(dbo.fn_ctx(N'admin_username'), N'system'),
        N'EXPENSE_CREATED',
        N'pengeluaran',
        i.pengeluaran_id,
        NULL,
        (
            SELECT
                i.kategori_pengeluaran,
                i.jumlah
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
        dbo.fn_ctx(N'user_agent')
    FROM INSERTED i;
END;
GO

-- >>> triggers/trg_audit_pesanan.sql
-- trg_audit_pesanan (TSD 5.4): ORDER_CREATED / ORDER_UPDATED ke audit_logs.
-- Identitas pelaku dibaca dari SESSION_CONTEXT (diisi sp_set_audit_ctx oleh SP).
CREATE OR ALTER TRIGGER dbo.trg_audit_pesanan
ON dbo.pesanan
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.audit_logs (
        admin_id,
        admin_username,
        action_type,
        resource_type,
        resource_id,
        old_values,
        new_values,
        ip_address,
        user_agent
    )
    SELECT
        dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(dbo.fn_ctx(N'admin_username'), N'system'),
        CASE WHEN d.pesanan_id IS NULL THEN N'ORDER_CREATED' ELSE N'ORDER_UPDATED' END,
        N'pesanan',
        i.pesanan_id,
        CASE
            WHEN d.pesanan_id IS NULL THEN NULL
            ELSE (
                SELECT
                    d.no_pesanan,
                    d.harga_total,
                    d.status_pesanan
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            )
        END,
        (
            SELECT
                i.no_pesanan,
                i.harga_total,
                i.status_pesanan
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
        dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pesanan_id = i.pesanan_id;
END;
GO

-- ======================================================================
-- 5. STORED PROCEDURES
-- ======================================================================

-- >>> stored-procedures/sp_tulis_audit_log.sql
-- sp_tulis_audit_log (TSD 5.1): kejadian yang tidak dicatat trigger
-- (LOGIN_FAILED tanpa baris admin, LOGOUT, ACCESS_DENIED, ROLE_CHANGED, dst.). Append-only.
CREATE OR ALTER PROCEDURE dbo.sp_tulis_audit_log
    @admin_username NVARCHAR(50),
    @action_type    NVARCHAR(50),
    @ip_address     NVARCHAR(45),
    @admin_id       UNIQUEIDENTIFIER = NULL,
    @resource_type  NVARCHAR(50)     = NULL,
    @resource_id    UNIQUEIDENTIFIER = NULL,
    @new_values     NVARCHAR(MAX)    = NULL,
    @user_agent     NVARCHAR(500)    = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @new_json NVARCHAR(MAX) = NULL;
    IF @new_values IS NOT NULL
    BEGIN
        IF dbo.fn_is_json_container(@new_values) = 1
            SET @new_json = @new_values;
        ELSE
            SET @new_json = (SELECT @new_values AS pesan FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    END;

    INSERT INTO dbo.audit_logs (
        admin_id,
        admin_username,
        action_type,
        resource_type,
        resource_id,
        old_values,
        new_values,
        ip_address,
        user_agent
    )
    VALUES (
        @admin_id,
        COALESCE(@admin_username, N'unknown'),
        @action_type,
        @resource_type,
        @resource_id,
        NULL,
        @new_json,
        COALESCE(@ip_address, N'unknown'),
        @user_agent
    );
END;
GO

-- >>> stored-procedures/sp_catat_percobaan_login.sql
-- SP 2: sp_catat_percobaan_login (TSD 5.1)
-- Audit LOGIN_* dicatat trg_audit_login dari perubahan tabel admins.
CREATE OR ALTER PROCEDURE dbo.sp_catat_percobaan_login
    @username   NVARCHAR(50),
    @success    BIT,
    @ip_address NVARCHAR(45),
    @user_agent NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @admin_id UNIQUEIDENTIFIER;
    SELECT @admin_id = a.admin_id FROM dbo.admins a WHERE a.username = @username;

    IF @admin_id IS NULL
        RETURN;

    EXEC dbo.sp_set_audit_ctx NULL, NULL, @ip_address, @user_agent;

    DECLARE @now DATETIME2 = SYSUTCDATETIME();

    IF @success = 1
    BEGIN
        UPDATE dbo.admins
        SET failed_login_count = 0,
            locked_until       = NULL,
            last_login_at      = @now
        WHERE admin_id = @admin_id;
    END
    ELSE
    BEGIN
        UPDATE dbo.admins
        SET failed_login_count = CASE
                WHEN locked_until IS NOT NULL AND locked_until <= @now THEN 1
                ELSE failed_login_count + 1
            END,
            locked_until = CASE
                WHEN (CASE WHEN locked_until IS NOT NULL AND locked_until <= @now THEN 1
                           ELSE failed_login_count + 1 END) >= 3
                    THEN DATEADD(MINUTE, 15, @now)
                ELSE NULL
            END
        WHERE admin_id = @admin_id;
    END;
END;
GO

-- >>> stored-procedures/sp_catat_pembayaran.sql
-- sp_catat_pembayaran (TSD 5.1 / FSD-2.3)
-- Mengembalikan 1 baris: result | pembayaran_id | sisa_piutang_baru | status_pesanan
-- result: SUCCESS | ORDER_NOT_FOUND | AMOUNT_INVALID | DATE_INVALID | OVERPAYMENT | SYSTEM_ERROR
-- Status 'Lunas' diubah oleh trg_update_status_pesanan.
CREATE OR ALTER PROCEDURE dbo.sp_catat_pembayaran
    @pesanan_id       UNIQUEIDENTIFIER,
    @admin_id         UNIQUEIDENTIFIER,
    @tanggal_bayar    DATE,
    @jumlah           DECIMAL(12, 2),
    @jenis_pembayaran NVARCHAR(20),
    @ip_address       NVARCHAR(45),
    @user_agent       NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @jumlah_clean DECIMAL(12, 2) = ROUND(@jumlah, 2);
    IF @jumlah_clean IS NULL OR @jumlah_clean <= 0
    BEGIN
        SELECT N'AMOUNT_INVALID' AS result,
               CAST(NULL AS UNIQUEIDENTIFIER) AS pembayaran_id,
               CAST(NULL AS DECIMAL(12, 2)) AS sisa_piutang_baru,
               CAST(NULL AS NVARCHAR(20)) AS status_pesanan;
        RETURN;
    END;

    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @harga_total DECIMAL(12, 2);
    DECLARE @tanggal_masuk DATE;
    DECLARE @sisa DECIMAL(12, 2);
    DECLARE @sudah_ada BIT = 0;
    DECLARE @jenis NVARCHAR(20);
    DECLARE @new_id UNIQUEIDENTIFIER = NULL;
    DECLARE @sisa_baru DECIMAL(12, 2) = NULL;
    DECLARE @status NVARCHAR(20) = NULL;
    DECLARE @result NVARCHAR(30);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Kunci baris pesanan: dua pembayaran bersamaan tidak bisa sama-sama lolos cek sisa.
        SELECT
            @harga_total   = ps.harga_total,
            @tanggal_masuk = ps.tanggal_masuk
        FROM dbo.pesanan ps WITH (UPDLOCK, ROWLOCK)
        WHERE ps.pesanan_id = @pesanan_id;

        IF @harga_total IS NULL
        BEGIN
            SET @result = N'ORDER_NOT_FOUND';
            ROLLBACK TRANSACTION;
        END
        ELSE IF @tanggal_bayar IS NULL OR @tanggal_bayar < @tanggal_masuk
        BEGIN
            SET @result = N'DATE_INVALID';
            ROLLBACK TRANSACTION;
        END
        ELSE
        BEGIN
            SET @sisa = dbo.fn_hitung_sisa_piutang(@pesanan_id);

            IF @jumlah_clean > @sisa
            BEGIN
                SET @result = N'OVERPAYMENT';
                ROLLBACK TRANSACTION;
            END
            ELSE
            BEGIN
                IF EXISTS (SELECT 1 FROM dbo.pembayaran b WHERE b.pesanan_id = @pesanan_id)
                    SET @sudah_ada = 1;

                -- Aturan jenis:
                -- 1) Sama dengan sisa => Pelunasan
                -- 2) 'Pelunasan' tapi kurang dari sisa => Cicilan
                -- 3) 'DP' hanya berlaku jika belum ada pembayaran sebelumnya; jika sudah ada => Cicilan
                SET @jenis = CASE
                    WHEN @jumlah_clean = @sisa THEN N'Pelunasan'
                    WHEN @jenis_pembayaran = N'Pelunasan' THEN N'Cicilan'
                    WHEN @jenis_pembayaran = N'DP' AND @sudah_ada = 0 THEN N'DP'
                    ELSE N'Cicilan'
                END;

                SET @new_id = NEWID();

                INSERT INTO dbo.pembayaran (pembayaran_id, pesanan_id, admin_id, tanggal_bayar, jumlah, jenis_pembayaran)
                VALUES (@new_id, @pesanan_id, @admin_id, @tanggal_bayar, @jumlah_clean, @jenis);

                -- Trigger trg_update_status_pesanan sudah mengubah status bila lunas.
                SET @sisa_baru = dbo.fn_hitung_sisa_piutang(@pesanan_id);
                SELECT @status = ps.status_pesanan FROM dbo.pesanan ps WHERE ps.pesanan_id = @pesanan_id;

                SET @result = N'SUCCESS';
                COMMIT TRANSACTION;
            END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @result = N'SYSTEM_ERROR';
        SET @new_id = NULL;
        SET @sisa_baru = NULL;
        SET @status = NULL;
    END CATCH;

    SELECT
        @result    AS result,
        @new_id    AS pembayaran_id,
        @sisa_baru AS sisa_piutang_baru,
        @status    AS status_pesanan;
END;
GO

-- >>> stored-procedures/sp_catat_pengeluaran.sql
-- sp_catat_pengeluaran (TSD 5.1 / FSD-2.4)
-- Mengembalikan 1 baris: result (SUCCESS | AMOUNT_INVALID | NOTES_REQUIRED | SYSTEM_ERROR), pengeluaran_id.
CREATE OR ALTER PROCEDURE dbo.sp_catat_pengeluaran
    @admin_id             UNIQUEIDENTIFIER,
    @tanggal_pengeluaran  DATE,
    @kategori_pengeluaran NVARCHAR(20),
    @jumlah               DECIMAL(12, 2),
    @ip_address           NVARCHAR(45),
    @keterangan           NVARCHAR(255) = NULL,
    @user_agent           NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @jumlah_clean DECIMAL(12, 2) = ROUND(@jumlah, 2);
    IF @jumlah_clean IS NULL OR @jumlah_clean <= 0
    BEGIN
        SELECT N'AMOUNT_INVALID' AS result, CAST(NULL AS UNIQUEIDENTIFIER) AS pengeluaran_id;
        RETURN;
    END;

    DECLARE @ket_clean NVARCHAR(255) = NULLIF(LTRIM(RTRIM(@keterangan)), N'');
    IF @kategori_pengeluaran = N'Lain-lain' AND @ket_clean IS NULL
    BEGIN
        SELECT N'NOTES_REQUIRED' AS result, CAST(NULL AS UNIQUEIDENTIFIER) AS pengeluaran_id;
        RETURN;
    END;

    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @new_id UNIQUEIDENTIFIER = NULL;
    DECLARE @result NVARCHAR(30);

    BEGIN TRY
        SET @new_id = NEWID();

        INSERT INTO dbo.pengeluaran (pengeluaran_id, admin_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan)
        VALUES (@new_id, @admin_id, @tanggal_pengeluaran, @kategori_pengeluaran, @jumlah_clean, @ket_clean);

        SET @result = N'SUCCESS';
    END TRY
    BEGIN CATCH
        SET @result = N'SYSTEM_ERROR';
        SET @new_id = NULL;
    END CATCH;

    SELECT @result AS result, @new_id AS pengeluaran_id;
END;
GO

-- >>> stored-procedures/sp_catat_pesanan_baru.sql
-- SP 3: sp_catat_pesanan_baru (TSD 5.1) - mendukung multi-item via JSON
-- Mengembalikan 1 baris: result | pesanan_id | no_pesanan | harga_total | sisa_piutang | status_pesanan
-- result: SUCCESS | ITEMS_INVALID | QTY_INVALID | PRICE_INVALID | DP_NEGATIVE | DP_EXCEEDS_TOTAL
--         | DUE_DATE_INVALID | SYSTEM_ERROR
-- Format @items_json: [{"rincian_pesanan": "...", "kuantitas": 2, "harga_per_item": 150000}, ...]
CREATE OR ALTER PROCEDURE dbo.sp_catat_pesanan_baru
    @admin_id      UNIQUEIDENTIFIER,
    @nama_customer NVARCHAR(100),
    @no_kontak     NVARCHAR(20),
    @items_json    NVARCHAR(MAX),
    @tenggat       DATE,
    @ip_address    NVARCHAR(45),
    @dp            DECIMAL(12, 2) = 0,
    @user_agent    NVARCHAR(500)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @hari_ini DATE = dbo.fn_hari_ini();
    DECLARE @dp_clean DECIMAL(12, 2) = COALESCE(ROUND(@dp, 2), 0);

    -- 1. Validasi & parsing item JSON
    IF dbo.fn_is_json_container(@items_json) = 0 OR LEFT(LTRIM(@items_json), 1) <> N'['
    BEGIN
        SELECT N'ITEMS_INVALID' AS result,
               CAST(NULL AS UNIQUEIDENTIFIER) AS pesanan_id,
               CAST(NULL AS NVARCHAR(20)) AS no_pesanan,
               CAST(NULL AS DECIMAL(12, 2)) AS harga_total,
               CAST(NULL AS DECIMAL(12, 2)) AS sisa_piutang,
               CAST(NULL AS NVARCHAR(20)) AS status_pesanan;
        RETURN;
    END;

    DECLARE @items TABLE (
        rincian NVARCHAR(200),
        qty     INT,
        harga   DECIMAL(12, 2)
    );

    BEGIN TRY
        INSERT INTO @items (rincian, qty, harga)
        SELECT
            LEFT(LTRIM(RTRIM(x.rincian_pesanan)), 200),
            x.kuantitas,
            ROUND(x.harga_per_item, 2)
        FROM OPENJSON(@items_json) WITH (
            rincian_pesanan NVARCHAR(200) N'$.rincian_pesanan',
            kuantitas       INT           N'$.kuantitas',
            harga_per_item  DECIMAL(12, 2) N'$.harga_per_item'
        ) x;
    END TRY
    BEGIN CATCH
        DELETE FROM @items;
    END CATCH;

    DECLARE @n INT = (SELECT COUNT(*) FROM @items);
    IF @n = 0 OR EXISTS (SELECT 1 FROM @items WHERE rincian IS NULL OR rincian = N'')
    BEGIN
        SELECT N'ITEMS_INVALID' AS result, NULL AS pesanan_id, NULL AS no_pesanan, NULL AS harga_total, NULL AS sisa_piutang, NULL AS status_pesanan;
        RETURN;
    END;

    IF EXISTS (SELECT 1 FROM @items WHERE qty IS NULL OR qty <= 0)
    BEGIN
        SELECT N'QTY_INVALID' AS result, NULL AS pesanan_id, NULL AS no_pesanan, NULL AS harga_total, NULL AS sisa_piutang, NULL AS status_pesanan;
        RETURN;
    END;

    DECLARE @total DECIMAL(18, 2) = (SELECT COALESCE(SUM(CAST(qty AS DECIMAL(18, 2)) * harga), 0) FROM @items);
    IF EXISTS (SELECT 1 FROM @items WHERE harga IS NULL OR harga <= 0)
       OR @total <= 0
       OR @total > 9999999999.99
    BEGIN
        SELECT N'PRICE_INVALID' AS result, NULL AS pesanan_id, NULL AS no_pesanan, NULL AS harga_total, NULL AS sisa_piutang, NULL AS status_pesanan;
        RETURN;
    END;

    IF @dp_clean < 0
    BEGIN
        SELECT N'DP_NEGATIVE' AS result, NULL AS pesanan_id, NULL AS no_pesanan, NULL AS harga_total, NULL AS sisa_piutang, NULL AS status_pesanan;
        RETURN;
    END;

    IF @dp_clean > @total
    BEGIN
        SELECT N'DP_EXCEEDS_TOTAL' AS result, NULL AS pesanan_id, NULL AS no_pesanan, NULL AS harga_total, NULL AS sisa_piutang, NULL AS status_pesanan;
        RETURN;
    END;

    IF @tenggat IS NULL OR @tenggat < @hari_ini
    BEGIN
        SELECT N'DUE_DATE_INVALID' AS result, NULL AS pesanan_id, NULL AS no_pesanan, NULL AS harga_total, NULL AS sisa_piutang, NULL AS status_pesanan;
        RETURN;
    END;

    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @customer_id UNIQUEIDENTIFIER;
    DECLARE @prefix NVARCHAR(12) = N'SM-' + CONVERT(CHAR(6), @hari_ini, 12) + N'-';
    DECLARE @last_seq INT;
    DECLARE @no_pesanan NVARCHAR(20);
    DECLARE @pesanan_id UNIQUEIDENTIFIER = NEWID();
    DECLARE @sisa DECIMAL(12, 2);
    DECLARE @status NVARCHAR(20);

    -- 2. Simpan dalam satu transaksi
    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT TOP (1) @customer_id = c.customer_id
        FROM dbo.customers c
        WHERE c.nama_customer = @nama_customer AND c.no_kontak = @no_kontak
        ORDER BY c.created_at;

        IF @customer_id IS NULL
        BEGIN
            SET @customer_id = NEWID();
            INSERT INTO dbo.customers (customer_id, nama_customer, no_kontak)
            VALUES (@customer_id, @nama_customer, @no_kontak);
        END;

        -- Nomor nota unik SM-yyMMdd-XXX dengan UPDLOCK, HOLDLOCK
        SELECT @last_seq = COALESCE(MAX(TRY_CAST(RIGHT(ps.no_pesanan, 3) AS INT)), 0)
        FROM dbo.pesanan ps WITH (UPDLOCK, HOLDLOCK)
        WHERE ps.no_pesanan LIKE @prefix + N'%';

        SET @no_pesanan = @prefix + RIGHT(N'000' + CAST(@last_seq + 1 AS NVARCHAR(10)), 3);

        INSERT INTO dbo.pesanan (pesanan_id, no_pesanan, customer_id, admin_id, tanggal_masuk, tenggat, harga_total, status_pesanan)
        VALUES (@pesanan_id, @no_pesanan, @customer_id, @admin_id, @hari_ini, @tenggat, CAST(@total AS DECIMAL(12, 2)), N'Belum Lunas');

        INSERT INTO dbo.item_pesanan (pesanan_id, rincian_pesanan, jumlah, harga_per_item)
        SELECT @pesanan_id, rincian, qty, harga FROM @items;

        IF @dp_clean > 0
        BEGIN
            INSERT INTO dbo.pembayaran (pesanan_id, admin_id, tanggal_bayar, jumlah, jenis_pembayaran)
            VALUES (
                @pesanan_id,
                @admin_id,
                @hari_ini,
                @dp_clean,
                CASE WHEN @dp_clean = @total THEN N'Pelunasan' ELSE N'DP' END
            );
        END;

        SET @sisa = dbo.fn_hitung_sisa_piutang(@pesanan_id);
        SELECT @status = ps.status_pesanan FROM dbo.pesanan ps WHERE ps.pesanan_id = @pesanan_id;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SELECT N'SYSTEM_ERROR' AS result, NULL AS pesanan_id, NULL AS no_pesanan, NULL AS harga_total, NULL AS sisa_piutang, NULL AS status_pesanan;
        RETURN;
    END CATCH;

    SELECT
        N'SUCCESS'                   AS result,
        @pesanan_id                  AS pesanan_id,
        @no_pesanan                  AS no_pesanan,
        CAST(@total AS DECIMAL(12, 2)) AS harga_total,
        @sisa                        AS sisa_piutang,
        @status                      AS status_pesanan;
END;
GO

-- ======================================================================
-- 6. SEEDS
-- ======================================================================

-- >>> seeds/01_level_utang.sql
-- Seed referensi level_utang (TSD 4.3g).
-- Kritis tidak punya batas atas (batas_max_piutang NULL).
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
    UPDATE SET
        batas_min_piutang = src.batas_min_piutang,
        batas_max_piutang = src.batas_max_piutang
WHEN NOT MATCHED THEN
    INSERT (nama_level, batas_min_piutang, batas_max_piutang)
    VALUES (src.nama_level, src.batas_min_piutang, src.batas_max_piutang);
GO

-- >>> seeds/02_admins.sql
-- Seed akun awal (HANYA UNTUK DEVELOPMENT / DEMO).
-- Password awal semua akun: SekarMelati#2026 (bcrypt cost 12). GANTI sebelum production.
-- Pemilik = Sukamto, Admin = Emy (FSD 1.1), Kasir = Kasir.
INSERT INTO dbo.admins (username, password_hash, full_name, role)
SELECT src.username, src.password_hash, src.full_name, src.role
FROM (
    VALUES
        (N'sukamto', N'$2b$12$s1BQEHcYrG5MtpzLFRfXreTY7n3n3SvTNMbdWw3EVjV2a7muyLa/2', N'Sukamto', N'Pemilik'),
        (N'emy',     N'$2b$12$grqvW1Xx9/CVXAyQ7VBsdeOEQYXVebRESrVvUQEIL87.ji5kj0nE.', N'Emy',     N'Admin'),
        (N'kasir',   N'$2b$12$grqvW1Xx9/CVXAyQ7VBsdeOEQYXVebRESrVvUQEIL87.ji5kj0nE.', N'Kasir',   N'Kasir')
) AS src (username, password_hash, full_name, role)
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.admins a WHERE a.username = src.username
);
GO

-- ======================================================================
-- 7. SECURITY (audit_logs append-only)
-- ======================================================================

-- >>> security/audit_logs_permissions.sql
-- TSD 6.2: audit_logs append-only. User aplikasi hanya boleh INSERT dan SELECT pada audit_logs.
-- Ganti @app_user sesuai database user yang dipakai aplikasi, lalu jalankan.
DECLARE @app_user SYSNAME = N'sekar_app';

IF DATABASE_PRINCIPAL_ID(@app_user) IS NULL
BEGIN
    PRINT N'Database user ' + @app_user + N' tidak ditemukan; permission tidak diubah.';
END
ELSE
BEGIN
    DECLARE @sql NVARCHAR(MAX) =
        N'GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::dbo TO ' + QUOTENAME(@app_user) + N'; ' +
        N'GRANT EXECUTE ON SCHEMA::dbo TO ' + QUOTENAME(@app_user) + N'; ' +
        N'DENY UPDATE, DELETE ON dbo.audit_logs TO ' + QUOTENAME(@app_user) + N';';
    EXEC sp_executesql @sql;
    PRINT N'Permission untuk ' + @app_user + N' berhasil diterapkan (audit_logs append-only).';
END;
GO

-- ======================================================================
-- 8. EKSTENSI (Pekerja, Pihak Eksternal, Stok, Mutasi, PO, Kurir, Pengiriman)
-- ======================================================================

-- >>> extensions/01_extended_tables.sql
-- ============================================================================
-- EKSTENSI SKEMA SQL SERVER: Pekerja, Pihak Eksternal, Stok Barang, Mutasi,
-- Pembelian Eksternal (PO), Penugasan Produksi, Kurir & Pengiriman.
-- Aman dijalankan berulang (idempotent). Membutuhkan tabel inti dari schema/01_tables_and_indexes.sql.
-- ============================================================================

-- 1. Tabel pekerja (Karyawan: Penjahit, Pemotong, Finishing, Kurir, Gudang)
IF OBJECT_ID(N'dbo.pekerja', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pekerja (
        pekerja_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pekerja_id DEFAULT NEWID() CONSTRAINT pk_pekerja PRIMARY KEY,
        kode_pekerja  NVARCHAR(20)     NOT NULL CONSTRAINT uq_pekerja_kode UNIQUE,
        nama_pekerja  NVARCHAR(100)    NOT NULL,
        no_kontak     NVARCHAR(20)     NOT NULL,
        alamat        NVARCHAR(255)    NULL,
        jabatan       NVARCHAR(30)     NOT NULL
            CONSTRAINT ck_pekerja_jabatan CHECK (jabatan IN (N'Penjahit', N'Pemotong', N'Finishing', N'Kurir', N'Gudang', N'Lainnya')),
        tipe_upah     NVARCHAR(20)     NOT NULL CONSTRAINT df_pekerja_tipe_upah DEFAULT N'Borongan'
            CONSTRAINT ck_pekerja_tipe_upah CHECK (tipe_upah IN (N'Harian', N'Borongan', N'Bulanan')),
        tarif_dasar   DECIMAL(12, 2)   NOT NULL CONSTRAINT df_pekerja_tarif DEFAULT 0
            CONSTRAINT ck_pekerja_tarif CHECK (tarif_dasar >= 0),
        admin_id      UNIQUEIDENTIFIER NULL CONSTRAINT fk_pekerja_admin REFERENCES dbo.admins(admin_id) ON DELETE SET NULL,
        is_active     BIT              NOT NULL CONSTRAINT df_pekerja_active DEFAULT 1,
        tanggal_masuk DATE             NOT NULL CONSTRAINT df_pekerja_tgl_masuk DEFAULT dbo.fn_hari_ini(),
        created_at    DATETIME2        NOT NULL CONSTRAINT df_pekerja_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 2. Tabel pihak_eksternal (Supplier Bahan, Mitra Jahit/Subkon, Ekspedisi, Bordir/Sablon)
IF OBJECT_ID(N'dbo.pihak_eksternal', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pihak_eksternal (
        eksternal_id           UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_eksternal_id DEFAULT NEWID() CONSTRAINT pk_pihak_eksternal PRIMARY KEY,
        kode_eksternal         NVARCHAR(20)     NOT NULL CONSTRAINT uq_eksternal_kode UNIQUE,
        nama_pihak             NVARCHAR(120)    NOT NULL,
        kategori               NVARCHAR(30)     NOT NULL
            CONSTRAINT ck_eksternal_kategori CHECK (kategori IN (N'Supplier Bahan', N'Mitra Jahit', N'Ekspedisi', N'Percetakan/Bordir', N'Lainnya')),
        pic_nama               NVARCHAR(100)    NULL,
        no_kontak              NVARCHAR(20)     NOT NULL,
        email                  NVARCHAR(100)    NULL,
        alamat                 NVARCHAR(255)    NULL,
        npwp                   NVARCHAR(30)     NULL,
        termin_pembayaran_hari INT              NOT NULL CONSTRAINT df_eksternal_termin DEFAULT 0
            CONSTRAINT ck_eksternal_termin CHECK (termin_pembayaran_hari >= 0),
        is_active              BIT              NOT NULL CONSTRAINT df_eksternal_active DEFAULT 1,
        created_at             DATETIME2        NOT NULL CONSTRAINT df_eksternal_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 3. Tabel kategori_barang
IF OBJECT_ID(N'dbo.kategori_barang', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.kategori_barang (
        kategori_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_kategori_barang_id DEFAULT NEWID() CONSTRAINT pk_kategori_barang PRIMARY KEY,
        nama_kategori NVARCHAR(50)     NOT NULL CONSTRAINT uq_kategori_barang_nama UNIQUE,
        deskripsi     NVARCHAR(255)    NULL
    );
END;
GO

-- 4. Tabel stok_barang (Bahan baku, aksesoris, kemasan, barang jadi)
IF OBJECT_ID(N'dbo.stok_barang', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.stok_barang (
        barang_id           UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_stok_barang_id DEFAULT NEWID() CONSTRAINT pk_stok_barang PRIMARY KEY,
        kode_barang         NVARCHAR(30)     NOT NULL CONSTRAINT uq_stok_barang_kode UNIQUE,
        nama_barang         NVARCHAR(120)    NOT NULL,
        kategori_id         UNIQUEIDENTIFIER NULL CONSTRAINT fk_stok_barang_kategori REFERENCES dbo.kategori_barang(kategori_id) ON DELETE SET NULL,
        jenis_barang        NVARCHAR(20)     NOT NULL
            CONSTRAINT ck_stok_barang_jenis CHECK (jenis_barang IN (N'Bahan Baku', N'Aksesoris', N'Barang Jadi', N'Kemasan')),
        satuan              NVARCHAR(20)     NOT NULL,
        stok_tersedia       DECIMAL(12, 2)   NOT NULL CONSTRAINT df_stok_tersedia DEFAULT 0
            CONSTRAINT ck_stok_tersedia CHECK (stok_tersedia >= 0),
        stok_minimum        DECIMAL(12, 2)   NOT NULL CONSTRAINT df_stok_minimum DEFAULT 0
            CONSTRAINT ck_stok_minimum CHECK (stok_minimum >= 0),
        harga_beli_terakhir DECIMAL(12, 2)   NOT NULL CONSTRAINT df_stok_harga_beli DEFAULT 0
            CONSTRAINT ck_stok_harga_beli CHECK (harga_beli_terakhir >= 0),
        eksternal_id_utama  UNIQUEIDENTIFIER NULL CONSTRAINT fk_stok_barang_eksternal REFERENCES dbo.pihak_eksternal(eksternal_id) ON DELETE SET NULL,
        lokasi_rak          NVARCHAR(50)     NULL,
        is_active           BIT              NOT NULL CONSTRAINT df_stok_barang_active DEFAULT 1,
        updated_at          DATETIME2        NOT NULL CONSTRAINT df_stok_barang_updated_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 5. Tabel mutasi_stok (Riwayat keluar-masuk & penyesuaian stok)
IF OBJECT_ID(N'dbo.mutasi_stok', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.mutasi_stok (
        mutasi_id           UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_mutasi_stok_id DEFAULT NEWID() CONSTRAINT pk_mutasi_stok PRIMARY KEY,
        barang_id           UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_mutasi_stok_barang REFERENCES dbo.stok_barang(barang_id),
        tipe_mutasi         NVARCHAR(20)     NOT NULL
            CONSTRAINT ck_mutasi_tipe CHECK (tipe_mutasi IN (N'MASUK', N'KELUAR', N'PENYESUAIAN', N'RETUR')),
        jumlah              DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_mutasi_jumlah CHECK (jumlah > 0),
        stok_sebelum        DECIMAL(12, 2)   NOT NULL,
        stok_sesudah        DECIMAL(12, 2)   NOT NULL,
        referensi_tipe      NVARCHAR(30)     NULL
            CONSTRAINT ck_mutasi_ref_tipe CHECK (referensi_tipe IS NULL OR referensi_tipe IN (N'PO', N'PESANAN', N'OPNAME', N'LAINNYA')),
        referensi_id        UNIQUEIDENTIFIER NULL,
        pekerja_id          UNIQUEIDENTIFIER NULL CONSTRAINT fk_mutasi_stok_pekerja REFERENCES dbo.pekerja(pekerja_id),
        eksternal_id        UNIQUEIDENTIFIER NULL CONSTRAINT fk_mutasi_stok_eksternal REFERENCES dbo.pihak_eksternal(eksternal_id),
        keterangan          NVARCHAR(255)    NULL,
        created_by_admin_id UNIQUEIDENTIFIER NULL CONSTRAINT fk_mutasi_stok_admin REFERENCES dbo.admins(admin_id),
        created_at          DATETIME2        NOT NULL CONSTRAINT df_mutasi_stok_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 6. Tabel pembelian_eksternal (Purchase Order ke supplier/mitra)
IF OBJECT_ID(N'dbo.pembelian_eksternal', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pembelian_eksternal (
        po_id               UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_po_id DEFAULT NEWID() CONSTRAINT pk_pembelian_eksternal PRIMARY KEY,
        no_po               NVARCHAR(25)     NOT NULL CONSTRAINT uq_pembelian_no_po UNIQUE,
        eksternal_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_po_eksternal REFERENCES dbo.pihak_eksternal(eksternal_id),
        admin_id            UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_po_admin REFERENCES dbo.admins(admin_id),
        tanggal_po          DATE             NOT NULL CONSTRAINT df_po_tanggal DEFAULT dbo.fn_hari_ini(),
        tanggal_jatuh_tempo DATE             NULL,
        total_nilai         DECIMAL(12, 2)   NOT NULL CONSTRAINT df_po_total DEFAULT 0
            CONSTRAINT ck_po_total CHECK (total_nilai >= 0),
        status_po           NVARCHAR(25)     NOT NULL CONSTRAINT df_po_status DEFAULT N'Draft'
            CONSTRAINT ck_po_status CHECK (status_po IN (N'Draft', N'Dipesan', N'Diterima Sebagian', N'Selesai', N'Dibatalkan')),
        pengeluaran_id      UNIQUEIDENTIFIER NULL CONSTRAINT fk_po_pengeluaran REFERENCES dbo.pengeluaran(pengeluaran_id),
        catatan             NVARCHAR(255)    NULL,
        created_at          DATETIME2        NOT NULL CONSTRAINT df_po_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 7. Tabel detail_pembelian_eksternal (Item PO)
IF OBJECT_ID(N'dbo.detail_pembelian_eksternal', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.detail_pembelian_eksternal (
        detail_po_id UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_detail_po_id DEFAULT NEWID() CONSTRAINT pk_detail_pembelian PRIMARY KEY,
        po_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_detail_po_header REFERENCES dbo.pembelian_eksternal(po_id) ON DELETE CASCADE,
        barang_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_detail_po_barang REFERENCES dbo.stok_barang(barang_id),
        qty_pesan    DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_detail_po_qty_pesan CHECK (qty_pesan > 0),
        qty_diterima DECIMAL(12, 2)   NOT NULL CONSTRAINT df_detail_po_qty_diterima DEFAULT 0
            CONSTRAINT ck_detail_po_qty_diterima CHECK (qty_diterima >= 0),
        harga_satuan DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_detail_po_harga CHECK (harga_satuan >= 0)
    );
END;
GO

-- 8. Tabel penugasan_pesanan (Work Order pekerja / mitra eksternal per pesanan)
IF OBJECT_ID(N'dbo.penugasan_pesanan', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.penugasan_pesanan (
        tugas_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_tugas_id DEFAULT NEWID() CONSTRAINT pk_penugasan_pesanan PRIMARY KEY,
        pesanan_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_tugas_pesanan REFERENCES dbo.pesanan(pesanan_id) ON DELETE CASCADE,
        pekerja_id      UNIQUEIDENTIFIER NULL CONSTRAINT fk_tugas_pekerja REFERENCES dbo.pekerja(pekerja_id),
        eksternal_id    UNIQUEIDENTIFIER NULL CONSTRAINT fk_tugas_eksternal REFERENCES dbo.pihak_eksternal(eksternal_id),
        tahap_kerja     NVARCHAR(30)     NOT NULL
            CONSTRAINT ck_tugas_tahap CHECK (tahap_kerja IN (N'Potong', N'Jahit', N'Bordir/Sablon', N'Finishing', N'QC')),
        qty_target      INT              NOT NULL CONSTRAINT ck_tugas_qty_target CHECK (qty_target > 0),
        qty_selesai     INT              NOT NULL CONSTRAINT df_tugas_qty_selesai DEFAULT 0
            CONSTRAINT ck_tugas_qty_selesai CHECK (qty_selesai >= 0),
        upah_borongan   DECIMAL(12, 2)   NOT NULL CONSTRAINT df_tugas_upah DEFAULT 0
            CONSTRAINT ck_tugas_upah CHECK (upah_borongan >= 0),
        status_tugas    NVARCHAR(20)     NOT NULL CONSTRAINT df_tugas_status DEFAULT N'Menunggu'
            CONSTRAINT ck_tugas_status CHECK (status_tugas IN (N'Menunggu', N'Dikerjakan', N'Selesai', N'Revisi')),
        tanggal_mulai   DATE             NULL,
        tanggal_selesai DATE             NULL,
        catatan         NVARCHAR(255)    NULL,
        created_at      DATETIME2        NOT NULL CONSTRAINT df_tugas_created_at DEFAULT SYSUTCDATETIME(),
        CONSTRAINT ck_tugas_pelaksana CHECK (pekerja_id IS NOT NULL OR eksternal_id IS NOT NULL)
    );
END;
GO

-- 9. Tabel kurir (Kurir internal dari pekerja atau ekspedisi eksternal)
IF OBJECT_ID(N'dbo.kurir', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.kurir (
        kurir_id          UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_kurir_id DEFAULT NEWID() CONSTRAINT pk_kurir PRIMARY KEY,
        kode_kurir        NVARCHAR(20)     NOT NULL CONSTRAINT uq_kurir_kode UNIQUE,
        nama_kurir        NVARCHAR(100)    NOT NULL,
        tipe_kurir        NVARCHAR(20)     NOT NULL
            CONSTRAINT ck_kurir_tipe CHECK (tipe_kurir IN (N'Internal', N'Eksternal')),
        pekerja_id        UNIQUEIDENTIFIER NULL CONSTRAINT fk_kurir_pekerja REFERENCES dbo.pekerja(pekerja_id),
        eksternal_id      UNIQUEIDENTIFIER NULL CONSTRAINT fk_kurir_eksternal REFERENCES dbo.pihak_eksternal(eksternal_id),
        no_kontak         NVARCHAR(20)     NOT NULL,
        no_plat_kendaraan NVARCHAR(20)     NULL,
        is_active         BIT              NOT NULL CONSTRAINT df_kurir_active DEFAULT 1,
        created_at        DATETIME2        NOT NULL CONSTRAINT df_kurir_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 10. Tabel pengiriman_pesanan (Distribusi / pengantaran pesanan ke customer)
IF OBJECT_ID(N'dbo.pengiriman_pesanan', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pengiriman_pesanan (
        pengiriman_id     UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pengiriman_id DEFAULT NEWID() CONSTRAINT pk_pengiriman_pesanan PRIMARY KEY,
        no_pengiriman     NVARCHAR(25)     NOT NULL CONSTRAINT uq_pengiriman_no UNIQUE,
        pesanan_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pengiriman_pesanan REFERENCES dbo.pesanan(pesanan_id),
        kurir_id          UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pengiriman_kurir REFERENCES dbo.kurir(kurir_id),
        alamat_tujuan     NVARCHAR(300)    NOT NULL,
        no_resi           NVARCHAR(60)     NULL,
        ongkos_kirim      DECIMAL(12, 2)   NOT NULL CONSTRAINT df_pengiriman_ongkir DEFAULT 0
            CONSTRAINT ck_pengiriman_ongkir CHECK (ongkos_kirim >= 0),
        ditanggung_oleh   NVARCHAR(20)     NOT NULL CONSTRAINT df_pengiriman_ditanggung DEFAULT N'Pelanggan'
            CONSTRAINT ck_pengiriman_ditanggung CHECK (ditanggung_oleh IN (N'Pelanggan', N'Toko')),
        status_pengiriman NVARCHAR(25)     NOT NULL CONSTRAINT df_pengiriman_status DEFAULT N'Diproses'
            CONSTRAINT ck_pengiriman_status CHECK (status_pengiriman IN (N'Diproses', N'Dikirim', N'Dalam Perjalanan', N'Diterima', N'Gagal/Retur')),
        tanggal_kirim     DATETIME2        NULL,
        tanggal_diterima  DATETIME2        NULL,
        nama_penerima     NVARCHAR(100)    NULL,
        catatan           NVARCHAR(255)    NULL,
        created_at        DATETIME2        NOT NULL CONSTRAINT df_pengiriman_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- Indexes untuk tabel ekstensi
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_stok_barang_jenis' AND object_id = OBJECT_ID(N'dbo.stok_barang'))
    CREATE INDEX ix_stok_barang_jenis ON dbo.stok_barang(jenis_barang);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_mutasi_stok_barang_created' AND object_id = OBJECT_ID(N'dbo.mutasi_stok'))
    CREATE INDEX ix_mutasi_stok_barang_created ON dbo.mutasi_stok(barang_id, created_at DESC);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_po_eksternal_status' AND object_id = OBJECT_ID(N'dbo.pembelian_eksternal'))
    CREATE INDEX ix_po_eksternal_status ON dbo.pembelian_eksternal(eksternal_id, status_po);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_penugasan_pesanan_id' AND object_id = OBJECT_ID(N'dbo.penugasan_pesanan'))
    CREATE INDEX ix_penugasan_pesanan_id ON dbo.penugasan_pesanan(pesanan_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_penugasan_pekerja_status' AND object_id = OBJECT_ID(N'dbo.penugasan_pesanan'))
    CREATE INDEX ix_penugasan_pekerja_status ON dbo.penugasan_pesanan(pekerja_id, status_tugas);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pengiriman_pesanan_id' AND object_id = OBJECT_ID(N'dbo.pengiriman_pesanan'))
    CREATE INDEX ix_pengiriman_pesanan_id ON dbo.pengiriman_pesanan(pesanan_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pengiriman_kurir_status' AND object_id = OBJECT_ID(N'dbo.pengiriman_pesanan'))
    CREATE INDEX ix_pengiriman_kurir_status ON dbo.pengiriman_pesanan(kurir_id, status_pengiriman);
GO

-- >>> extensions/02_extended_views_and_triggers.sql
-- ============================================================================
-- EKSTENSI VIEWS & TRIGGERS SQL SERVER
-- ============================================================================

-- 1. View stok menipis (alert restock)
CREATE OR ALTER VIEW dbo.v_stok_menipis AS
SELECT
    sb.barang_id,
    sb.kode_barang,
    sb.nama_barang,
    kb.nama_kategori,
    sb.jenis_barang,
    sb.satuan,
    sb.stok_tersedia,
    sb.stok_minimum,
    (sb.stok_minimum - sb.stok_tersedia) AS kekurangan_stok,
    sb.harga_beli_terakhir,
    sb.lokasi_rak,
    pe.nama_pihak AS supplier_utama,
    pe.no_kontak  AS kontak_supplier
FROM dbo.stok_barang sb
LEFT JOIN dbo.kategori_barang kb ON kb.kategori_id = sb.kategori_id
LEFT JOIN dbo.pihak_eksternal pe ON pe.eksternal_id = sb.eksternal_id_utama
WHERE sb.is_active = 1
  AND sb.stok_tersedia <= sb.stok_minimum;
GO

-- 2. View progres produksi pesanan (gabungan pesanan + penugasan pekerja/mitra)
CREATE OR ALTER VIEW dbo.v_progres_produksi_pesanan AS
SELECT
    p.pesanan_id,
    p.no_pesanan,
    c.nama_customer,
    p.tanggal_masuk,
    p.tenggat,
    p.status_pesanan,
    COUNT(t.tugas_id) AS total_tugas,
    SUM(CASE WHEN t.status_tugas = N'Selesai' THEN 1 ELSE 0 END) AS tugas_selesai,
    SUM(CASE WHEN t.status_tugas = N'Dikerjakan' THEN 1 ELSE 0 END) AS tugas_berjalan,
    COALESCE(SUM(t.upah_borongan), 0) AS estimasi_total_upah
FROM dbo.pesanan p
INNER JOIN dbo.customers c ON c.customer_id = p.customer_id
LEFT JOIN dbo.penugasan_pesanan t ON t.pesanan_id = p.pesanan_id
GROUP BY
    p.pesanan_id,
    p.no_pesanan,
    c.nama_customer,
    p.tanggal_masuk,
    p.tenggat,
    p.status_pesanan;
GO

-- 3. View monitoring pengiriman pesanan
CREATE OR ALTER VIEW dbo.v_monitoring_pengiriman AS
SELECT
    pg.pengiriman_id,
    pg.no_pengiriman,
    ps.pesanan_id,
    ps.no_pesanan,
    c.nama_customer,
    ps.status_pesanan,
    k.kode_kurir,
    k.nama_kurir,
    k.tipe_kurir,
    pg.alamat_tujuan,
    pg.no_resi,
    pg.ongkos_kirim,
    pg.ditanggung_oleh,
    pg.status_pengiriman,
    pg.tanggal_kirim,
    pg.tanggal_diterima,
    pg.nama_penerima
FROM dbo.pengiriman_pesanan pg
INNER JOIN dbo.pesanan ps ON ps.pesanan_id = pg.pesanan_id
INNER JOIN dbo.customers c ON c.customer_id = ps.customer_id
INNER JOIN dbo.kurir k ON k.kurir_id = pg.kurir_id;
GO

-- 4. View rekap upah borongan per pekerja
CREATE OR ALTER VIEW dbo.v_rekap_upah_pekerja AS
SELECT
    pk.pekerja_id,
    pk.kode_pekerja,
    pk.nama_pekerja,
    pk.jabatan,
    pk.tipe_upah,
    COUNT(t.tugas_id) AS jumlah_tugas,
    SUM(CASE WHEN t.status_tugas = N'Selesai' THEN 1 ELSE 0 END) AS tugas_selesai,
    COALESCE(SUM(CASE WHEN t.status_tugas = N'Selesai' THEN t.upah_borongan ELSE 0 END), 0) AS total_upah_selesai,
    COALESCE(SUM(CASE WHEN t.status_tugas <> N'Selesai' THEN t.upah_borongan ELSE 0 END), 0) AS total_upah_berjalan
FROM dbo.pekerja pk
LEFT JOIN dbo.penugasan_pesanan t ON t.pekerja_id = pk.pekerja_id
GROUP BY
    pk.pekerja_id,
    pk.kode_pekerja,
    pk.nama_pekerja,
    pk.jabatan,
    pk.tipe_upah;
GO

-- 5. Trigger audit mutasi stok -> audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_mutasi_stok
ON dbo.mutasi_stok
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.audit_logs (
        admin_id,
        admin_username,
        action_type,
        resource_type,
        resource_id,
        old_values,
        new_values,
        ip_address,
        user_agent
    )
    SELECT
        COALESCE(i.created_by_admin_id, dbo.fn_ctx_uuid(N'admin_id')),
        COALESCE(dbo.fn_ctx(N'admin_username'), N'system'),
        N'STOCK_MUTATION',
        N'mutasi_stok',
        i.mutasi_id,
        NULL,
        (
            SELECT
                i.barang_id,
                i.tipe_mutasi,
                i.jumlah,
                i.stok_sebelum,
                i.stok_sesudah,
                i.referensi_tipe
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
        dbo.fn_ctx(N'user_agent')
    FROM INSERTED i;
END;
GO

-- 6. Trigger audit pengiriman pesanan -> audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_pengiriman
ON dbo.pengiriman_pesanan
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.audit_logs (
        admin_id,
        admin_username,
        action_type,
        resource_type,
        resource_id,
        old_values,
        new_values,
        ip_address,
        user_agent
    )
    SELECT
        dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(dbo.fn_ctx(N'admin_username'), N'system'),
        CASE WHEN d.pengiriman_id IS NULL THEN N'SHIPMENT_CREATED' ELSE N'SHIPMENT_UPDATED' END,
        N'pengiriman_pesanan',
        i.pengiriman_id,
        CASE
            WHEN d.pengiriman_id IS NULL THEN NULL
            ELSE (
                SELECT
                    d.no_pengiriman,
                    d.status_pengiriman,
                    d.no_resi
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            )
        END,
        (
            SELECT
                i.no_pengiriman,
                i.status_pengiriman,
                i.no_resi,
                i.kurir_id
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
        dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pengiriman_id = i.pengiriman_id;
END;
GO

-- >>> extensions/03_extended_procedures.sql
-- ============================================================================
-- EKSTENSI STORED PROCEDURES SQL SERVER
-- ============================================================================

-- 1. sp_catat_mutasi_stok: mutasi stok atomik dengan locking (UPDLOCK, ROWLOCK)
-- result: SUCCESS | ITEM_NOT_FOUND | AMOUNT_INVALID | INSUFFICIENT_STOCK | TYPE_INVALID | SYSTEM_ERROR
CREATE OR ALTER PROCEDURE dbo.sp_catat_mutasi_stok
    @barang_id      UNIQUEIDENTIFIER,
    @admin_id       UNIQUEIDENTIFIER,
    @tipe_mutasi    NVARCHAR(20),
    @jumlah         DECIMAL(12, 2),
    @referensi_tipe NVARCHAR(30)     = N'LAINNYA',
    @referensi_id   UNIQUEIDENTIFIER = NULL,
    @pekerja_id     UNIQUEIDENTIFIER = NULL,
    @eksternal_id   UNIQUEIDENTIFIER = NULL,
    @keterangan     NVARCHAR(255)    = NULL,
    @ip_address     NVARCHAR(45)     = N'unknown',
    @user_agent     NVARCHAR(500)    = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @jumlah_clean DECIMAL(12, 2) = ROUND(@jumlah, 2);
    IF @jumlah_clean IS NULL OR @jumlah_clean <= 0
    BEGIN
        SELECT N'AMOUNT_INVALID' AS result, CAST(NULL AS UNIQUEIDENTIFIER) AS mutasi_id, CAST(NULL AS DECIMAL(12, 2)) AS stok_sesudah;
        RETURN;
    END;

    IF @tipe_mutasi NOT IN (N'MASUK', N'KELUAR', N'PENYESUAIAN', N'RETUR')
    BEGIN
        SELECT N'TYPE_INVALID' AS result, CAST(NULL AS UNIQUEIDENTIFIER) AS mutasi_id, CAST(NULL AS DECIMAL(12, 2)) AS stok_sesudah;
        RETURN;
    END;

    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @stok_sebelum DECIMAL(12, 2);
    DECLARE @stok_sesudah DECIMAL(12, 2) = NULL;
    DECLARE @mutasi_id UNIQUEIDENTIFIER = NULL;
    DECLARE @result NVARCHAR(30);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @stok_sebelum = sb.stok_tersedia
        FROM dbo.stok_barang sb WITH (UPDLOCK, ROWLOCK)
        WHERE sb.barang_id = @barang_id;

        IF @stok_sebelum IS NULL
        BEGIN
            SET @result = N'ITEM_NOT_FOUND';
            ROLLBACK TRANSACTION;
        END
        ELSE
        BEGIN
            SET @stok_sesudah = CASE
                WHEN @tipe_mutasi IN (N'MASUK', N'RETUR') THEN @stok_sebelum + @jumlah_clean
                WHEN @tipe_mutasi = N'KELUAR' THEN @stok_sebelum - @jumlah_clean
                WHEN @tipe_mutasi = N'PENYESUAIAN' THEN @jumlah_clean
            END;

            IF @stok_sesudah < 0
            BEGIN
                SET @result = N'INSUFFICIENT_STOCK';
                SET @stok_sesudah = NULL;
                ROLLBACK TRANSACTION;
            END
            ELSE
            BEGIN
                UPDATE dbo.stok_barang
                SET stok_tersedia = @stok_sesudah,
                    updated_at    = SYSUTCDATETIME()
                WHERE barang_id = @barang_id;

                SET @mutasi_id = NEWID();

                INSERT INTO dbo.mutasi_stok (
                    mutasi_id, barang_id, tipe_mutasi, jumlah,
                    stok_sebelum, stok_sesudah, referensi_tipe, referensi_id,
                    pekerja_id, eksternal_id, keterangan, created_by_admin_id
                )
                VALUES (
                    @mutasi_id, @barang_id, @tipe_mutasi, @jumlah_clean,
                    @stok_sebelum, @stok_sesudah, @referensi_tipe, @referensi_id,
                    @pekerja_id, @eksternal_id, @keterangan, @admin_id
                );

                SET @result = N'SUCCESS';
                COMMIT TRANSACTION;
            END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @result = N'SYSTEM_ERROR';
        SET @mutasi_id = NULL;
        SET @stok_sesudah = NULL;
    END CATCH;

    SELECT @result AS result, @mutasi_id AS mutasi_id, @stok_sesudah AS stok_sesudah;
END;
GO

-- 2. sp_terima_pembelian_eksternal: menerima item PO dari supplier & otomatis menambah stok
-- result: SUCCESS | PO_DETAIL_NOT_FOUND | AMOUNT_INVALID | OVER_RECEIPT | SYSTEM_ERROR
CREATE OR ALTER PROCEDURE dbo.sp_terima_pembelian_eksternal
    @detail_po_id UNIQUEIDENTIFIER,
    @qty_terima   DECIMAL(12, 2),
    @admin_id     UNIQUEIDENTIFIER,
    @ip_address   NVARCHAR(45)  = N'unknown',
    @user_agent   NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @qty_clean DECIMAL(12, 2) = ROUND(@qty_terima, 2);
    IF @qty_clean IS NULL OR @qty_clean <= 0
    BEGIN
        SELECT N'AMOUNT_INVALID' AS result, CAST(NULL AS NVARCHAR(25)) AS status_po;
        RETURN;
    END;

    DECLARE @po_id UNIQUEIDENTIFIER;
    DECLARE @barang_id UNIQUEIDENTIFIER;
    DECLARE @eksternal_id UNIQUEIDENTIFIER;
    DECLARE @qty_pesan DECIMAL(12, 2);
    DECLARE @qty_sudah DECIMAL(12, 2);
    DECLARE @harga_satuan DECIMAL(12, 2);
    DECLARE @status_po NVARCHAR(25) = NULL;
    DECLARE @result NVARCHAR(30);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @po_id        = d.po_id,
            @barang_id    = d.barang_id,
            @qty_pesan    = d.qty_pesan,
            @qty_sudah    = d.qty_diterima,
            @harga_satuan = d.harga_satuan,
            @eksternal_id = po.eksternal_id
        FROM dbo.detail_pembelian_eksternal d WITH (UPDLOCK, ROWLOCK)
        INNER JOIN dbo.pembelian_eksternal po WITH (UPDLOCK, ROWLOCK) ON po.po_id = d.po_id
        WHERE d.detail_po_id = @detail_po_id;

        IF @po_id IS NULL
        BEGIN
            SET @result = N'PO_DETAIL_NOT_FOUND';
            ROLLBACK TRANSACTION;
        END
        ELSE IF (@qty_sudah + @qty_clean) > @qty_pesan
        BEGIN
            SET @result = N'OVER_RECEIPT';
            ROLLBACK TRANSACTION;
        END
        ELSE
        BEGIN
            UPDATE dbo.detail_pembelian_eksternal
            SET qty_diterima = qty_diterima + @qty_clean
            WHERE detail_po_id = @detail_po_id;

            UPDATE dbo.stok_barang
            SET harga_beli_terakhir = @harga_satuan,
                updated_at          = SYSUTCDATETIME()
            WHERE barang_id = @barang_id;

            -- Catat mutasi masuk (nesting transaksi aman karena sp_catat_mutasi_stok mendukung @@TRANCOUNT)
            DECLARE @mutasi_out TABLE (result NVARCHAR(30), mutasi_id UNIQUEIDENTIFIER, stok_sesudah DECIMAL(12, 2));
            INSERT INTO @mutasi_out
            EXEC dbo.sp_catat_mutasi_stok
                @barang_id      = @barang_id,
                @admin_id       = @admin_id,
                @tipe_mutasi    = N'MASUK',
                @jumlah         = @qty_clean,
                @referensi_tipe = N'PO',
                @referensi_id   = @po_id,
                @eksternal_id   = @eksternal_id,
                @keterangan     = N'Penerimaan PO eksternal',
                @ip_address     = @ip_address,
                @user_agent     = @user_agent;

            IF EXISTS (
                SELECT 1 FROM dbo.detail_pembelian_eksternal
                WHERE po_id = @po_id AND qty_diterima < qty_pesan
            )
                SET @status_po = N'Diterima Sebagian';
            ELSE
                SET @status_po = N'Selesai';

            UPDATE dbo.pembelian_eksternal
            SET status_po = @status_po
            WHERE po_id = @po_id;

            SET @result = N'SUCCESS';
            COMMIT TRANSACTION;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @result = N'SYSTEM_ERROR';
        SET @status_po = NULL;
    END CATCH;

    SELECT @result AS result, @status_po AS status_po;
END;
GO

-- 3. sp_buat_pengiriman: membuat jadwal pengiriman pesanan dengan nomor otomatis KRM-yyMMdd-XXX
-- result: SUCCESS | ORDER_NOT_FOUND | COURIER_NOT_FOUND | ADDRESS_REQUIRED | SYSTEM_ERROR
CREATE OR ALTER PROCEDURE dbo.sp_buat_pengiriman
    @pesanan_id      UNIQUEIDENTIFIER,
    @kurir_id        UNIQUEIDENTIFIER,
    @admin_id        UNIQUEIDENTIFIER,
    @alamat_tujuan   NVARCHAR(300),
    @ongkos_kirim    DECIMAL(12, 2) = 0,
    @ditanggung_oleh NVARCHAR(20)   = N'Pelanggan',
    @no_resi         NVARCHAR(60)   = NULL,
    @catatan         NVARCHAR(255)  = NULL,
    @ip_address      NVARCHAR(45)   = N'unknown',
    @user_agent      NVARCHAR(500)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF LTRIM(RTRIM(COALESCE(@alamat_tujuan, N''))) = N''
    BEGIN
        SELECT N'ADDRESS_REQUIRED' AS result, CAST(NULL AS UNIQUEIDENTIFIER) AS pengiriman_id, CAST(NULL AS NVARCHAR(25)) AS no_pengiriman;
        RETURN;
    END;

    IF NOT EXISTS (SELECT 1 FROM dbo.pesanan WHERE pesanan_id = @pesanan_id)
    BEGIN
        SELECT N'ORDER_NOT_FOUND' AS result, CAST(NULL AS UNIQUEIDENTIFIER) AS pengiriman_id, CAST(NULL AS NVARCHAR(25)) AS no_pengiriman;
        RETURN;
    END;

    IF NOT EXISTS (SELECT 1 FROM dbo.kurir WHERE kurir_id = @kurir_id AND is_active = 1)
    BEGIN
        SELECT N'COURIER_NOT_FOUND' AS result, CAST(NULL AS UNIQUEIDENTIFIER) AS pengiriman_id, CAST(NULL AS NVARCHAR(25)) AS no_pengiriman;
        RETURN;
    END;

    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @hari_ini DATE = dbo.fn_hari_ini();
    DECLARE @prefix NVARCHAR(15) = N'KRM-' + CONVERT(CHAR(6), @hari_ini, 12) + N'-';
    DECLARE @last_seq INT;
    DECLARE @no_pengiriman NVARCHAR(25);
    DECLARE @pengiriman_id UNIQUEIDENTIFIER = NEWID();

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @last_seq = COALESCE(MAX(TRY_CAST(RIGHT(pg.no_pengiriman, 3) AS INT)), 0)
        FROM dbo.pengiriman_pesanan pg WITH (UPDLOCK, HOLDLOCK)
        WHERE pg.no_pengiriman LIKE @prefix + N'%';

        SET @no_pengiriman = @prefix + RIGHT(N'000' + CAST(@last_seq + 1 AS NVARCHAR(10)), 3);

        INSERT INTO dbo.pengiriman_pesanan (
            pengiriman_id, no_pengiriman, pesanan_id, kurir_id,
            alamat_tujuan, no_resi, ongkos_kirim, ditanggung_oleh,
            status_pengiriman, catatan
        )
        VALUES (
            @pengiriman_id, @no_pengiriman, @pesanan_id, @kurir_id,
            LTRIM(RTRIM(@alamat_tujuan)), NULLIF(LTRIM(RTRIM(@no_resi)), N''),
            COALESCE(@ongkos_kirim, 0), @ditanggung_oleh,
            N'Diproses', @catatan
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SELECT N'SYSTEM_ERROR' AS result, CAST(NULL AS UNIQUEIDENTIFIER) AS pengiriman_id, CAST(NULL AS NVARCHAR(25)) AS no_pengiriman;
        RETURN;
    END CATCH;

    SELECT N'SUCCESS' AS result, @pengiriman_id AS pengiriman_id, @no_pengiriman AS no_pengiriman;
END;
GO

-- >>> extensions/04_extended_seeds.sql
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
