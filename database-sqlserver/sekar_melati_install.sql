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
