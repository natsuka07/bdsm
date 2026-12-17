-- ============================================================================
-- SEKAR MELATI - ENTERPRISE INSTALLER (SQL Server 2016+)
-- Arsitektur 2 Database Terpisah: SekarMelati_Sistem & SekarMelati_Miniworld
-- ============================================================================
SET NOCOUNT ON;
GO

-- >>> sistem/01_tables_sistem.sql
-- ============================================================================
-- DATABASE KEAMANAN & KONFIGURASI: SekarMelati_Sistem (SQL Server 2016+)
-- Terpisah dari database bisnis (SekarMelati_Miniworld) untuk isolasi keamanan.
-- ============================================================================

IF DB_ID(N'SekarMelati_Sistem') IS NULL
    CREATE DATABASE SekarMelati_Sistem;
GO

USE SekarMelati_Sistem;
GO

-- 1. Tabel pengaturan_sistem (Pengaturan by database - tanpa hardcode di kode/SP)
IF OBJECT_ID(N'dbo.pengaturan_sistem', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pengaturan_sistem (
        kode_pengaturan NVARCHAR(100) NOT NULL CONSTRAINT pk_pengaturan_sistem PRIMARY KEY,
        nilai           NVARCHAR(500) NOT NULL,
        tipe_data       NVARCHAR(20)  NOT NULL CONSTRAINT ck_pengaturan_tipe CHECK (tipe_data IN (N'INT', N'DECIMAL', N'STRING', N'BOOLEAN')),
        kategori        NVARCHAR(50)  NOT NULL,
        deskripsi       NVARCHAR(255) NULL,
        updated_by      UNIQUEIDENTIFIER NULL,
        updated_at      DATETIME2     NOT NULL CONSTRAINT df_pengaturan_updated_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 2. Tabel admins (Identitas, Kredensial, Lockout)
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

-- 3. Tabel revoked_tokens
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

-- 4. Tabel password_reset_tokens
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

-- 5. Tabel audit_logs (Append-Only, terisolasi di DB Sistem)
IF OBJECT_ID(N'dbo.audit_logs', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.audit_logs (
        log_id         UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_audit_logs_id DEFAULT NEWID() CONSTRAINT pk_audit_logs PRIMARY KEY,
        source_db      NVARCHAR(50)     NOT NULL CONSTRAINT df_audit_logs_source_db DEFAULT N'SekarMelati_Sistem',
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

-- Indexes
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_audit_logs_admin_id' AND object_id = OBJECT_ID(N'dbo.audit_logs'))
    CREATE INDEX ix_audit_logs_admin_id ON dbo.audit_logs(admin_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_audit_logs_created_at' AND object_id = OBJECT_ID(N'dbo.audit_logs'))
    CREATE INDEX ix_audit_logs_created_at ON dbo.audit_logs(created_at DESC);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_audit_logs_resource' AND object_id = OBJECT_ID(N'dbo.audit_logs'))
    CREATE INDEX ix_audit_logs_resource ON dbo.audit_logs(resource_type, resource_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_revoked_tokens_expires_at' AND object_id = OBJECT_ID(N'dbo.revoked_tokens'))
    CREATE INDEX ix_revoked_tokens_expires_at ON dbo.revoked_tokens(expires_at);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_password_reset_tokens_admin_id' AND object_id = OBJECT_ID(N'dbo.password_reset_tokens'))
    CREATE INDEX ix_password_reset_tokens_admin_id ON dbo.password_reset_tokens(admin_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_password_reset_tokens_expires_at' AND object_id = OBJECT_ID(N'dbo.password_reset_tokens'))
    CREATE INDEX ix_password_reset_tokens_expires_at ON dbo.password_reset_tokens(expires_at);
GO

-- >>> sistem/02_helpers_and_functions_sistem.sql
USE SekarMelati_Sistem;
GO

-- Mengambil nilai pengaturan sistem sebagai NVARCHAR
CREATE OR ALTER FUNCTION dbo.fn_get_setting(
    @kode    NVARCHAR(100),
    @default NVARCHAR(500) = NULL
)
RETURNS NVARCHAR(500)
AS
BEGIN
    DECLARE @val NVARCHAR(500);
    SELECT @val = nilai FROM dbo.pengaturan_sistem WHERE kode_pengaturan = @kode;
    RETURN COALESCE(@val, @default);
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_get_setting_int(
    @kode    NVARCHAR(100),
    @default INT = 0
)
RETURNS INT
AS
BEGIN
    DECLARE @val NVARCHAR(500);
    SELECT @val = nilai FROM dbo.pengaturan_sistem WHERE kode_pengaturan = @kode;
    RETURN COALESCE(TRY_CAST(@val AS INT), @default);
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_get_setting_decimal(
    @kode    NVARCHAR(100),
    @default DECIMAL(18, 2) = 0
)
RETURNS DECIMAL(18, 2)
AS
BEGIN
    DECLARE @val NVARCHAR(500);
    SELECT @val = nilai FROM dbo.pengaturan_sistem WHERE kode_pengaturan = @kode;
    RETURN COALESCE(TRY_CAST(@val AS DECIMAL(18, 2)), @default);
END;
GO

-- Tanggal "hari ini" sesuai offset zona waktu dari pengaturan_sistem (default WIB = +7)
CREATE OR ALTER FUNCTION dbo.fn_hari_ini()
RETURNS DATE
AS
BEGIN
    DECLARE @offset INT = dbo.fn_get_setting_int(N'ZONA_WAKTU_OFFSET_JAM', 7);
    RETURN CAST(DATEADD(HOUR, @offset, SYSUTCDATETIME()) AS DATE);
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_is_json_container(@text NVARCHAR(MAX))
RETURNS BIT
AS
BEGIN
    IF @text IS NULL RETURN 0;
    DECLARE @trimmed NVARCHAR(MAX) = LTRIM(@text);
    IF LEFT(@trimmed, 1) NOT IN (N'{', N'[') RETURN 0;
    IF ISJSON(@text) = 1 RETURN 1;
    RETURN 0;
END;
GO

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

CREATE OR ALTER FUNCTION dbo.fn_ctx_uuid(@key NVARCHAR(128))
RETURNS UNIQUEIDENTIFIER
AS
BEGIN
    RETURN TRY_CAST(SESSION_CONTEXT(@key) AS UNIQUEIDENTIFIER);
END;
GO

-- >>> sistem/03_views_triggers_sp_sistem.sql
USE SekarMelati_Sistem;
GO

CREATE OR ALTER VIEW dbo.v_audit_detail AS
SELECT
    log_id,
    source_db,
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
            source_db, admin_id, admin_username, action_type, resource_type, resource_id,
            old_values, new_values, ip_address, user_agent
        )
        SELECT
            N'SekarMelati_Sistem',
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
                    CASE WHEN flags.v_success = 1 THEN N'Berhasil'
                         WHEN flags.v_locked  = 1 THEN N'Terkunci'
                         ELSE N'Gagal' END AS hasil,
                    i.failed_login_count AS percobaan_gagal
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            ),
            COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
            dbo.fn_ctx(N'user_agent')
        FROM INSERTED i
        INNER JOIN DELETED d ON d.admin_id = i.admin_id
        CROSS APPLY (
            SELECT
                CASE WHEN i.last_login_at IS NOT NULL AND (d.last_login_at IS NULL OR i.last_login_at > d.last_login_at) THEN 1 ELSE 0 END AS v_success,
                CASE WHEN i.locked_until IS NOT NULL AND (d.locked_until IS NULL OR i.locked_until <> d.locked_until) THEN 1 ELSE 0 END AS v_locked,
                CASE WHEN i.failed_login_count <> d.failed_login_count AND i.failed_login_count > 0 THEN 1 ELSE 0 END AS v_failed
        ) flags
        WHERE flags.v_success = 1 OR flags.v_locked = 1 OR flags.v_failed = 1;
    END TRY
    BEGIN CATCH
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_tulis_audit_log
    @admin_username NVARCHAR(50),
    @action_type    NVARCHAR(50),
    @ip_address     NVARCHAR(45),
    @admin_id       UNIQUEIDENTIFIER = NULL,
    @resource_type  NVARCHAR(50)     = NULL,
    @resource_id    UNIQUEIDENTIFIER = NULL,
    @new_values     NVARCHAR(MAX)    = NULL,
    @user_agent     NVARCHAR(500)    = NULL,
    @source_db      NVARCHAR(50)     = N'SekarMelati_Sistem',
    @old_values     NVARCHAR(MAX)    = NULL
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

    DECLARE @old_json NVARCHAR(MAX) = NULL;
    IF @old_values IS NOT NULL AND dbo.fn_is_json_container(@old_values) = 1
        SET @old_json = @old_values;

    INSERT INTO dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    VALUES (
        COALESCE(@source_db, N'SekarMelati_Sistem'),
        @admin_id,
        COALESCE(@admin_username, N'unknown'),
        @action_type,
        @resource_type,
        @resource_id,
        @old_json,
        @new_json,
        COALESCE(@ip_address, N'unknown'),
        @user_agent
    );
END;
GO

-- Menggunakan MAX_FAILED_LOGIN & LOCKOUT_MINUTES dari pengaturan_sistem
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
    IF @admin_id IS NULL RETURN;

    EXEC dbo.sp_set_audit_ctx NULL, NULL, @ip_address, @user_agent;

    DECLARE @now DATETIME2 = SYSUTCDATETIME();
    DECLARE @max_fail INT = dbo.fn_get_setting_int(N'MAX_FAILED_LOGIN', 3);
    DECLARE @lock_min INT = dbo.fn_get_setting_int(N'LOCKOUT_MINUTES', 15);

    IF @success = 1
    BEGIN
        UPDATE dbo.admins
        SET failed_login_count = 0, locked_until = NULL, last_login_at = @now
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
                           ELSE failed_login_count + 1 END) >= @max_fail
                    THEN DATEADD(MINUTE, @lock_min, @now)
                ELSE NULL
            END
        WHERE admin_id = @admin_id;
    END;
END;
GO

-- Mengubah pengaturan sistem dan otomatis mencatat audit log
CREATE OR ALTER PROCEDURE dbo.sp_ubah_pengaturan
    @kode_pengaturan NVARCHAR(100),
    @nilai_baru      NVARCHAR(500),
    @admin_id        UNIQUEIDENTIFIER,
    @ip_address      NVARCHAR(45),
    @user_agent      NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @nilai_lama NVARCHAR(500);
    DECLARE @admin_username NVARCHAR(50);

    SELECT @nilai_lama = nilai FROM dbo.pengaturan_sistem WHERE kode_pengaturan = @kode_pengaturan;
    IF @nilai_lama IS NULL
    BEGIN
        SELECT N'SETTING_NOT_FOUND' AS result;
        RETURN;
    END;

    SELECT @admin_username = username FROM dbo.admins WHERE admin_id = @admin_id;

    UPDATE dbo.pengaturan_sistem
    SET nilai = @nilai_baru,
        updated_by = @admin_id,
        updated_at = SYSUTCDATETIME()
    WHERE kode_pengaturan = @kode_pengaturan;

    DECLARE @old_j NVARCHAR(MAX) = (SELECT @nilai_lama AS nilai FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @new_j NVARCHAR(MAX) = (SELECT @nilai_baru AS nilai FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);

    EXEC dbo.sp_tulis_audit_log
        @admin_username = @admin_username,
        @action_type    = N'SETTING_UPDATED',
        @ip_address     = @ip_address,
        @admin_id       = @admin_id,
        @resource_type  = N'pengaturan_sistem',
        @resource_id    = NULL,
        @new_values     = @new_j,
        @user_agent     = @user_agent,
        @source_db      = N'SekarMelati_Sistem',
        @old_values     = @old_j;

    SELECT N'SUCCESS' AS result, @kode_pengaturan AS kode_pengaturan, @nilai_baru AS nilai_baru;
END;
GO

-- >>> sistem/04_seeds_and_security_sistem.sql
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

-- >>> miniworld/01_tables_miniworld.sql
-- ============================================================================
-- DATABASE BISNIS / MINIWORLD: SekarMelati_Miniworld (SQL Server 2016+)
-- Terpisah dari SekarMelati_Sistem untuk isolasi keamanan data kredensial & audit.
-- Mencakup: Pelanggan, Supplier & Bahan Baku, Pesanan, Proses Internal &
--           Reschedule Timeline Produksi, Pengiriman, Pembayaran, Pengeluaran.
-- ============================================================================

IF DB_ID(N'SekarMelati_Miniworld') IS NULL
    CREATE DATABASE SekarMelati_Miniworld;
GO

USE SekarMelati_Miniworld;
GO

-- Helper lokal untuk default kolom tanggal WIB (membaca dari DB Sistem)
CREATE OR ALTER FUNCTION dbo.fn_hari_ini()
RETURNS DATE
AS
BEGIN
    RETURN SekarMelati_Sistem.dbo.fn_hari_ini();
END;
GO

-- ============================================================================
-- A. MASTER PELANGGAN, SUPPLIER & PEGAWAI INTERNAL
-- ============================================================================

-- 1. Tabel customers
IF OBJECT_ID(N'dbo.customers', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.customers (
        customer_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_customers_id DEFAULT NEWID() CONSTRAINT pk_customers PRIMARY KEY,
        nama_customer NVARCHAR(100)    NOT NULL,
        no_kontak     NVARCHAR(20)     NOT NULL,
        alamat        NVARCHAR(255)    NULL,
        created_at    DATETIME2        NOT NULL CONSTRAINT df_customers_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 2. Tabel suppliers (Eksternal - pengadaan bahan baku)
IF OBJECT_ID(N'dbo.suppliers', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.suppliers (
        supplier_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_suppliers_id DEFAULT NEWID() CONSTRAINT pk_suppliers PRIMARY KEY,
        kode_supplier NVARCHAR(20)     NOT NULL CONSTRAINT uq_suppliers_kode UNIQUE,
        nama_supplier NVARCHAR(120)    NOT NULL,
        kontak_person NVARCHAR(100)    NULL,
        no_telepon    NVARCHAR(25)     NOT NULL,
        alamat        NVARCHAR(255)    NULL,
        kategori      NVARCHAR(50)     NOT NULL CONSTRAINT df_suppliers_kategori DEFAULT N'Kain & Aksesoris',
        is_active     BIT              NOT NULL CONSTRAINT df_suppliers_active DEFAULT 1,
        created_at    DATETIME2        NOT NULL CONSTRAINT df_suppliers_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 3. Tabel bahan_baku (Katalog & stok bahan baku)
IF OBJECT_ID(N'dbo.bahan_baku', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.bahan_baku (
        bahan_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_bahan_id DEFAULT NEWID() CONSTRAINT pk_bahan_baku PRIMARY KEY,
        kode_bahan    NVARCHAR(30)     NOT NULL CONSTRAINT uq_bahan_kode UNIQUE,
        nama_bahan    NVARCHAR(120)    NOT NULL,
        satuan        NVARCHAR(20)     NOT NULL, -- Meter, Yard, Roll, Pcs, Lusin
        stok_tersedia DECIMAL(12, 2)   NOT NULL CONSTRAINT df_bahan_stok DEFAULT 0 CONSTRAINT ck_bahan_stok CHECK (stok_tersedia >= 0),
        harga_terakhir DECIMAL(12, 2)  NOT NULL CONSTRAINT df_bahan_harga DEFAULT 0 CONSTRAINT ck_bahan_harga CHECK (harga_terakhir >= 0),
        supplier_utama_id UNIQUEIDENTIFIER NULL CONSTRAINT fk_bahan_supplier REFERENCES dbo.suppliers(supplier_id) ON DELETE SET NULL,
        created_at    DATETIME2        NOT NULL CONSTRAINT df_bahan_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 4. Tabel pegawai_internal (Tenaga produksi internal: Pemotong, Penjahit, Finishing, QC)
IF OBJECT_ID(N'dbo.pegawai_internal', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pegawai_internal (
        pegawai_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pegawai_id DEFAULT NEWID() CONSTRAINT pk_pegawai_internal PRIMARY KEY,
        nama_pegawai NVARCHAR(100)    NOT NULL,
        divisi       NVARCHAR(30)     NOT NULL CONSTRAINT ck_pegawai_divisi CHECK (divisi IN (N'Pemotongan', N'Penjahitan', N'Bordir/Payet', N'Finishing', N'Quality Control')),
        no_telepon   NVARCHAR(20)     NULL,
        is_active    BIT              NOT NULL CONSTRAINT df_pegawai_active DEFAULT 1,
        created_at   DATETIME2        NOT NULL CONSTRAINT df_pegawai_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 5. Tabel ekspedisi (Jasa kurir / pengiriman)
IF OBJECT_ID(N'dbo.ekspedisi', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ekspedisi (
        ekspedisi_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_ekspedisi_id DEFAULT NEWID() CONSTRAINT pk_ekspedisi PRIMARY KEY,
        kode_ekspedisi NVARCHAR(20)     NOT NULL CONSTRAINT uq_ekspedisi_kode UNIQUE,
        nama_ekspedisi NVARCHAR(80)     NOT NULL,
        layanan_default NVARCHAR(50)    NULL,
        is_active      BIT              NOT NULL CONSTRAINT df_ekspedisi_active DEFAULT 1
    );
END;
GO

-- ============================================================================
-- B. PESANAN & ITEM PESANAN
-- ============================================================================

-- 6. Tabel pesanan (admin_id mengacu ke SekarMelati_Sistem.dbo.admins secara logis)
IF OBJECT_ID(N'dbo.pesanan', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pesanan (
        pesanan_id     UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pesanan_id DEFAULT NEWID() CONSTRAINT pk_pesanan PRIMARY KEY,
        no_pesanan     NVARCHAR(20)     NOT NULL CONSTRAINT uq_pesanan_no_pesanan UNIQUE,
        customer_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pesanan_customer REFERENCES dbo.customers(customer_id),
        admin_id       UNIQUEIDENTIFIER NOT NULL,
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

-- 7. Tabel item_pesanan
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

-- ============================================================================
-- C. PROSES INTERNAL & RESCHEDULE TIMELINE PRODUKSI
-- ============================================================================

-- 8. Tabel proses_produksi (Tahapan pengerjaan internal per pesanan)
IF OBJECT_ID(N'dbo.proses_produksi', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.proses_produksi (
        produksi_id         UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_produksi_id DEFAULT NEWID() CONSTRAINT pk_proses_produksi PRIMARY KEY,
        pesanan_id          UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_produksi_pesanan REFERENCES dbo.pesanan(pesanan_id) ON DELETE CASCADE,
        pegawai_id          UNIQUEIDENTIFIER NULL CONSTRAINT fk_produksi_pegawai REFERENCES dbo.pegawai_internal(pegawai_id) ON DELETE SET NULL,
        urutan_tahap        INT              NOT NULL CONSTRAINT ck_produksi_urutan CHECK (urutan_tahap > 0),
        nama_tahap          NVARCHAR(40)     NOT NULL CONSTRAINT ck_produksi_tahap CHECK (nama_tahap IN (N'Pemotongan', N'Penjahitan', N'Bordir/Payet', N'Finishing', N'Quality Control')),
        target_mulai        DATE             NOT NULL,
        target_selesai_awal DATE             NOT NULL, -- Baseline awal sebelum reschedule
        target_selesai      DATE             NOT NULL, -- Target aktif setelah reschedule (jika ada)
        aktual_mulai        DATE             NULL,
        aktual_selesai      DATE             NULL,
        status_tahap        NVARCHAR(20)     NOT NULL CONSTRAINT df_produksi_status DEFAULT N'Menunggu'
            CONSTRAINT ck_produksi_status CHECK (status_tahap IN (N'Menunggu', N'Dikerjakan', N'Selesai', N'Tertunda')),
        jumlah_reschedule   INT              NOT NULL CONSTRAINT df_produksi_reschedule_cnt DEFAULT 0,
        catatan             NVARCHAR(255)    NULL,
        created_at          DATETIME2        NOT NULL CONSTRAINT df_produksi_created_at DEFAULT SYSUTCDATETIME(),
        CONSTRAINT uq_produksi_pesanan_urutan UNIQUE (pesanan_id, urutan_tahap),
        CONSTRAINT ck_produksi_target CHECK (target_selesai >= target_mulai)
    );
END;
GO

-- 9. Tabel riwayat_reschedule_produksi (Log setiap perubahan timeline produksi)
IF OBJECT_ID(N'dbo.riwayat_reschedule_produksi', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.riwayat_reschedule_produksi (
        reschedule_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_reschedule_id DEFAULT NEWID() CONSTRAINT pk_riwayat_reschedule PRIMARY KEY,
        produksi_id          UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_reschedule_produksi REFERENCES dbo.proses_produksi(produksi_id) ON DELETE CASCADE,
        tanggal_selesai_lama DATE             NOT NULL,
        tanggal_selesai_baru DATE             NOT NULL,
        selisih_hari         AS DATEDIFF(DAY, tanggal_selesai_lama, tanggal_selesai_baru) PERSISTED,
        alasan_reschedule    NVARCHAR(255)    NOT NULL,
        diajukan_oleh_admin_id UNIQUEIDENTIFIER NOT NULL,
        disetujui_oleh_admin_id UNIQUEIDENTIFIER NULL,
        created_at           DATETIME2        NOT NULL CONSTRAINT df_reschedule_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- ============================================================================
-- D. PENGIRIMAN & LOG PENGIRIMAN
-- ============================================================================

-- 10. Tabel pengiriman
IF OBJECT_ID(N'dbo.pengiriman', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pengiriman (
        pengiriman_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pengiriman_id DEFAULT NEWID() CONSTRAINT pk_pengiriman PRIMARY KEY,
        no_pengiriman      NVARCHAR(25)     NOT NULL CONSTRAINT uq_pengiriman_no UNIQUE,
        pesanan_id         UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pengiriman_pesanan REFERENCES dbo.pesanan(pesanan_id),
        ekspedisi_id       UNIQUEIDENTIFIER NULL CONSTRAINT fk_pengiriman_ekspedisi REFERENCES dbo.ekspedisi(ekspedisi_id) ON DELETE SET NULL,
        admin_id           UNIQUEIDENTIFIER NOT NULL,
        metode_pengiriman  NVARCHAR(30)     NOT NULL CONSTRAINT ck_pengiriman_metode CHECK (metode_pengiriman IN (N'Ambil di Tempat', N'Kurir Toko', N'Ekspedisi')),
        no_resi            NVARCHAR(60)     NULL,
        nama_penerima      NVARCHAR(100)    NOT NULL,
        no_kontak_penerima NVARCHAR(25)     NOT NULL,
        alamat_tujuan      NVARCHAR(300)    NOT NULL,
        biaya_kirim        DECIMAL(12, 2)   NOT NULL CONSTRAINT df_pengiriman_biaya DEFAULT 0 CONSTRAINT ck_pengiriman_biaya CHECK (biaya_kirim >= 0),
        tanggal_kirim      DATE             NULL,
        estimasi_tiba      DATE             NULL,
        tanggal_diterima   DATE             NULL,
        status_pengiriman  NVARCHAR(30)     NOT NULL CONSTRAINT df_pengiriman_status DEFAULT N'Siap Dikirim'
            CONSTRAINT ck_pengiriman_status CHECK (status_pengiriman IN (N'Siap Dikirim', N'Dalam Pengiriman', N'Terkirim', N'Gagal/Retur')),
        catatan            NVARCHAR(255)    NULL,
        created_at         DATETIME2        NOT NULL CONSTRAINT df_pengiriman_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 11. Tabel log_pengiriman (Tracking riwayat status pengiriman)
IF OBJECT_ID(N'dbo.log_pengiriman', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.log_pengiriman (
        log_kirim_id  UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_log_kirim_id DEFAULT NEWID() CONSTRAINT pk_log_pengiriman PRIMARY KEY,
        pengiriman_id UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_log_pengiriman_kirim REFERENCES dbo.pengiriman(pengiriman_id) ON DELETE CASCADE,
        status_baru   NVARCHAR(30)     NOT NULL,
        lokasi        NVARCHAR(120)    NULL,
        keterangan    NVARCHAR(255)    NULL,
        admin_id      UNIQUEIDENTIFIER NULL,
        created_at    DATETIME2        NOT NULL CONSTRAINT df_log_kirim_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- ============================================================================
-- E. KEUANGAN, PEMBELIAN SUPPLIER & LEVEL UTANG
-- ============================================================================

-- 12. Tabel pembayaran
IF OBJECT_ID(N'dbo.pembayaran', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pembayaran (
        pembayaran_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pembayaran_id DEFAULT NEWID() CONSTRAINT pk_pembayaran PRIMARY KEY,
        pesanan_id       UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pembayaran_pesanan REFERENCES dbo.pesanan(pesanan_id),
        admin_id         UNIQUEIDENTIFIER NOT NULL,
        tanggal_bayar    DATE             NOT NULL CONSTRAINT df_pembayaran_tanggal_bayar DEFAULT dbo.fn_hari_ini(),
        jumlah           DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_pembayaran_jumlah CHECK (jumlah > 0),
        jenis_pembayaran NVARCHAR(20)     NOT NULL CONSTRAINT ck_pembayaran_jenis CHECK (jenis_pembayaran IN (N'DP', N'Cicilan', N'Pelunasan')),
        created_at       DATETIME2        NOT NULL CONSTRAINT df_pembayaran_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 13. Tabel pembelian_bahan (Transaksi pengadaan bahan baku ke Supplier)
IF OBJECT_ID(N'dbo.pembelian_bahan', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pembelian_bahan (
        pembelian_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pembelian_id DEFAULT NEWID() CONSTRAINT pk_pembelian_bahan PRIMARY KEY,
        no_faktur_supplier NVARCHAR(50)    NOT NULL,
        supplier_id       UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_pembelian_supplier REFERENCES dbo.suppliers(supplier_id),
        admin_id          UNIQUEIDENTIFIER NOT NULL,
        tanggal_pembelian DATE             NOT NULL CONSTRAINT df_pembelian_tanggal DEFAULT dbo.fn_hari_ini(),
        total_biaya       DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_pembelian_total CHECK (total_biaya > 0),
        status_pembayaran NVARCHAR(20)     NOT NULL CONSTRAINT df_pembelian_status DEFAULT N'Lunas'
            CONSTRAINT ck_pembelian_status CHECK (status_pembayaran IN (N'Lunas', N'Tempo')),
        catatan           NVARCHAR(255)    NULL,
        created_at        DATETIME2        NOT NULL CONSTRAINT df_pembelian_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 14. Tabel detail_pembelian_bahan
IF OBJECT_ID(N'dbo.detail_pembelian_bahan', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.detail_pembelian_bahan (
        detail_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_detail_beli_id DEFAULT NEWID() CONSTRAINT pk_detail_pembelian_bahan PRIMARY KEY,
        pembelian_id UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_detail_beli_header REFERENCES dbo.pembelian_bahan(pembelian_id) ON DELETE CASCADE,
        bahan_id     UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_detail_beli_bahan REFERENCES dbo.bahan_baku(bahan_id),
        jumlah       DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_detail_beli_jumlah CHECK (jumlah > 0),
        harga_satuan DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_detail_beli_harga CHECK (harga_satuan > 0)
    );
END;
GO

-- 15. Tabel pengeluaran (terhubung opsional ke pembelian_bahan jika berasal dari supplier)
IF OBJECT_ID(N'dbo.pengeluaran', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.pengeluaran (
        pengeluaran_id       UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_pengeluaran_id DEFAULT NEWID() CONSTRAINT pk_pengeluaran PRIMARY KEY,
        admin_id             UNIQUEIDENTIFIER NOT NULL,
        pembelian_id         UNIQUEIDENTIFIER NULL CONSTRAINT fk_pengeluaran_pembelian REFERENCES dbo.pembelian_bahan(pembelian_id) ON DELETE SET NULL,
        tanggal_pengeluaran  DATE             NOT NULL,
        kategori_pengeluaran NVARCHAR(20)     NOT NULL
            CONSTRAINT ck_pengeluaran_kategori CHECK (kategori_pengeluaran IN (N'Bahan Baku', N'Upah Jahit', N'Listrik', N'Pengiriman', N'Lain-lain')),
        jumlah               DECIMAL(12, 2)   NOT NULL CONSTRAINT ck_pengeluaran_jumlah CHECK (jumlah > 0),
        keterangan           NVARCHAR(255)    NULL,
        created_at           DATETIME2        NOT NULL CONSTRAINT df_pengeluaran_created_at DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 16. Tabel level_utang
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

-- ============================================================================
-- F. INDEXES
-- ============================================================================
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pesanan_customer_id' AND object_id = OBJECT_ID(N'dbo.pesanan'))
    CREATE INDEX ix_pesanan_customer_id ON dbo.pesanan(customer_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pesanan_status_pesanan' AND object_id = OBJECT_ID(N'dbo.pesanan'))
    CREATE INDEX ix_pesanan_status_pesanan ON dbo.pesanan(status_pesanan);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pembayaran_pesanan_id' AND object_id = OBJECT_ID(N'dbo.pembayaran'))
    CREATE INDEX ix_pembayaran_pesanan_id ON dbo.pembayaran(pesanan_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_produksi_pesanan_id' AND object_id = OBJECT_ID(N'dbo.proses_produksi'))
    CREATE INDEX ix_produksi_pesanan_id ON dbo.proses_produksi(pesanan_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_produksi_status' AND object_id = OBJECT_ID(N'dbo.proses_produksi'))
    CREATE INDEX ix_produksi_status ON dbo.proses_produksi(status_tahap, target_selesai);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pengiriman_pesanan_id' AND object_id = OBJECT_ID(N'dbo.pengiriman'))
    CREATE INDEX ix_pengiriman_pesanan_id ON dbo.pengiriman(pesanan_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pengiriman_status' AND object_id = OBJECT_ID(N'dbo.pengiriman'))
    CREATE INDEX ix_pengiriman_status ON dbo.pengiriman(status_pengiriman);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_pembelian_supplier_id' AND object_id = OBJECT_ID(N'dbo.pembelian_bahan'))
    CREATE INDEX ix_pembelian_supplier_id ON dbo.pembelian_bahan(supplier_id);
GO

-- >>> miniworld/02_functions_miniworld.sql
USE SekarMelati_Miniworld;
GO

-- 1. Total pembayaran satu pesanan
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

-- 2. Sisa piutang pesanan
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

-- 3. Riwayat pembayaran (inline table-valued)
CREATE OR ALTER FUNCTION dbo.fn_riwayat_pembayaran(@pesanan_id UNIQUEIDENTIFIER)
RETURNS TABLE
AS
RETURN (
    SELECT b.tanggal_bayar, b.jenis_pembayaran, b.jumlah
    FROM dbo.pembayaran b
    WHERE b.pesanan_id = @pesanan_id
);
GO

-- 4. Frekuensi utang (membaca ambang batas dari SekarMelati_Sistem.dbo.pengaturan_sistem)
CREATE OR ALTER FUNCTION dbo.fn_hitung_frekuensi_utang(
    @ratio      DECIMAL(5, 2),
    @late_count INT
)
RETURNS NVARCHAR(20)
AS
BEGIN
    DECLARE @batas_ss_rasio DECIMAL(18, 2) = SekarMelati_Sistem.dbo.fn_get_setting_decimal(N'BATAS_RASIO_FREK_SANGAT_SERING', 70);
    DECLARE @batas_ss_kali  INT            = SekarMelati_Sistem.dbo.fn_get_setting_int(N'BATAS_KALI_TELAT_SANGAT_SERING', 3);
    DECLARE @batas_s_rasio  DECIMAL(18, 2) = SekarMelati_Sistem.dbo.fn_get_setting_decimal(N'BATAS_RASIO_FREK_SERING', 40);

    RETURN CASE
        WHEN COALESCE(@ratio, 0) >= @batas_ss_rasio OR COALESCE(@late_count, 0) >= @batas_ss_kali THEN N'Sangat Sering'
        WHEN COALESCE(@ratio, 0) >= @batas_s_rasio THEN N'Sering'
        ELSE N'Jarang'
    END;
END;
GO

-- 5. Level utang (membaca ambang batas dari SekarMelati_Sistem.dbo.pengaturan_sistem)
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

    DECLARE @batas_rendah DECIMAL(18, 2) = SekarMelati_Sistem.dbo.fn_get_setting_decimal(N'BATAS_PIUTANG_RENDAH', 500000);
    DECLARE @batas_tinggi DECIMAL(18, 2) = SekarMelati_Sistem.dbo.fn_get_setting_decimal(N'BATAS_PIUTANG_TINGGI', 2000000);
    DECLARE @telat_sedang INT            = SekarMelati_Sistem.dbo.fn_get_setting_int(N'BATAS_TELAT_SEDANG_HARI', 14);
    DECLARE @telat_kritis INT            = SekarMelati_Sistem.dbo.fn_get_setting_int(N'BATAS_TELAT_KRITIS_HARI', 30);

    IF (@remaining > @batas_tinggi AND @days_late > @telat_kritis)
       OR (@freq = N'Sangat Sering' AND @days_late > @telat_kritis)
        RETURN N'Kritis';

    DECLARE @rank_nominal INT = CASE
        WHEN @remaining < @batas_rendah THEN 1
        WHEN @remaining <= @batas_tinggi THEN 2
        ELSE 3
    END;

    DECLARE @rank_waktu INT = CASE
        WHEN @days_late <= 0 THEN 1
        WHEN @days_late <= @telat_sedang THEN 2
        ELSE 3
    END;

    DECLARE @max_rank INT = CASE WHEN @rank_nominal >= @rank_waktu THEN @rank_nominal ELSE @rank_waktu END;

    RETURN CASE @max_rank
        WHEN 1 THEN N'Rendah'
        WHEN 2 THEN N'Sedang'
        ELSE N'Tinggi'
    END;
END;
GO

-- 6. Evaluasi status ketepatan waktu produksi (Tepat Waktu, Dipercepat, Terlambat, Dalam Proses)
CREATE OR ALTER FUNCTION dbo.fn_status_ketepatan_produksi(
    @target_selesai DATE,
    @aktual_selesai DATE,
    @status_tahap   NVARCHAR(20)
)
RETURNS NVARCHAR(25)
AS
BEGIN
    DECLARE @hari_ini DATE = dbo.fn_hari_ini();

    IF @status_tahap = N'Selesai' AND @aktual_selesai IS NOT NULL
    BEGIN
        IF @aktual_selesai < @target_selesai RETURN N'Dipercepat';
        IF @aktual_selesai = @target_selesai RETURN N'Tepat Waktu';
        RETURN N'Terlambat';
    END;

    IF @hari_ini > @target_selesai
        RETURN N'Terlambat';

    IF @status_tahap = N'Menunggu'
        RETURN N'Belum Mulai';

    RETURN N'Dalam Proses (On Track)';
END;
GO

-- >>> miniworld/03_views_miniworld.sql
USE SekarMelati_Miniworld;
GO

-- 1. Agregasi pembayaran per pesanan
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

-- 2. Ringkasan pesanan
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

-- 3. Daftar piutang
CREATE OR ALTER VIEW dbo.v_daftar_piutang AS
SELECT
    customer_id, nama_customer, pesanan_id, no_pesanan,
    harga_total, remaining_debt, tenggat, status_pesanan
FROM dbo.v_ringkasan_pesanan
WHERE status_pesanan = N'Belum Lunas';
GO

-- 4. Frekuensi utang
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

-- 5. Laporan level utang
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

-- 6. Riwayat transaksi
CREATE OR ALTER VIEW dbo.v_riwayat_transaksi AS
SELECT
    pesanan_id, no_pesanan, nama_customer, tanggal_masuk,
    harga_total, total_paid, remaining_debt, status_pesanan
FROM dbo.v_ringkasan_pesanan;
GO

-- 7. Tracking Proses Produksi Internal & Ketepatan Waktu (Timeline)
CREATE OR ALTER VIEW dbo.v_tracking_produksi AS
SELECT
    pr.produksi_id,
    ps.pesanan_id,
    ps.no_pesanan,
    c.nama_customer,
    ps.tenggat AS tenggat_pesanan,
    pr.urutan_tahap,
    pr.nama_tahap,
    pg.nama_pegawai,
    pg.divisi,
    pr.target_mulai,
    pr.target_selesai_awal,
    pr.target_selesai,
    pr.aktual_mulai,
    pr.aktual_selesai,
    pr.status_tahap,
    pr.jumlah_reschedule,
    dbo.fn_status_ketepatan_produksi(pr.target_selesai, pr.aktual_selesai, pr.status_tahap) AS status_ketepatan_waktu,
    CASE
        WHEN pr.status_tahap = N'Selesai' AND pr.aktual_selesai IS NOT NULL
            THEN DATEDIFF(DAY, pr.target_selesai, pr.aktual_selesai)
        WHEN dbo.fn_hari_ini() > pr.target_selesai
            THEN DATEDIFF(DAY, pr.target_selesai, dbo.fn_hari_ini())
        ELSE 0
    END AS selisih_hari_keterlambatan,
    DATEDIFF(DAY, pr.target_selesai_awal, pr.target_selesai) AS total_geser_reschedule_hari
FROM dbo.proses_produksi pr
INNER JOIN dbo.pesanan ps ON ps.pesanan_id = pr.pesanan_id
INNER JOIN dbo.customers c ON c.customer_id = ps.customer_id
LEFT JOIN dbo.pegawai_internal pg ON pg.pegawai_id = pr.pegawai_id;
GO

-- 8. Rekap Reschedule Produksi per Pesanan
CREATE OR ALTER VIEW dbo.v_rekap_reschedule AS
SELECT
    ps.pesanan_id,
    ps.no_pesanan,
    c.nama_customer,
    COUNT(r.reschedule_id) AS total_kali_reschedule,
    COALESCE(SUM(r.selisih_hari), 0) AS total_pergeseran_hari,
    MAX(r.created_at) AS reschedule_terakhir_at
FROM dbo.pesanan ps
INNER JOIN dbo.customers c ON c.customer_id = ps.customer_id
INNER JOIN dbo.proses_produksi pr ON pr.pesanan_id = ps.pesanan_id
INNER JOIN dbo.riwayat_reschedule_produksi r ON r.produksi_id = pr.produksi_id
GROUP BY ps.pesanan_id, ps.no_pesanan, c.nama_customer;
GO

-- 9. Status Pengiriman & Ketepatan Tiba
CREATE OR ALTER VIEW dbo.v_status_pengiriman AS
SELECT
    k.pengiriman_id,
    k.no_pengiriman,
    ps.pesanan_id,
    ps.no_pesanan,
    c.nama_customer,
    k.metode_pengiriman,
    e.nama_ekspedisi,
    k.no_resi,
    k.nama_penerima,
    k.alamat_tujuan,
    k.biaya_kirim,
    k.tanggal_kirim,
    k.estimasi_tiba,
    k.tanggal_diterima,
    k.status_pengiriman,
    CASE
        WHEN k.status_pengiriman = N'Terkirim' AND k.estimasi_tiba IS NOT NULL AND k.tanggal_diterima IS NOT NULL
            THEN CASE
                WHEN k.tanggal_diterima <= k.estimasi_tiba THEN N'Tepat Waktu'
                ELSE N'Terlambat (' + CAST(DATEDIFF(DAY, k.estimasi_tiba, k.tanggal_diterima) AS NVARCHAR(10)) + N' hari)'
            END
        WHEN k.status_pengiriman = N'Dalam Pengiriman' AND k.estimasi_tiba IS NOT NULL AND dbo.fn_hari_ini() > k.estimasi_tiba
            THEN N'Melewati Estimasi'
        ELSE N'-'
    END AS status_ketepatan_kirim
FROM dbo.pengiriman k
INNER JOIN dbo.pesanan ps ON ps.pesanan_id = k.pesanan_id
INNER JOIN dbo.customers c ON c.customer_id = ps.customer_id
LEFT JOIN dbo.ekspedisi e ON e.ekspedisi_id = k.ekspedisi_id;
GO

-- 10. Rekap Pembelian per Supplier
CREATE OR ALTER VIEW dbo.v_rekap_pembelian_supplier AS
SELECT
    s.supplier_id,
    s.kode_supplier,
    s.nama_supplier,
    s.kategori,
    COUNT(pb.pembelian_id) AS jumlah_transaksi,
    COALESCE(SUM(pb.total_biaya), 0) AS total_nilai_pembelian,
    MAX(pb.tanggal_pembelian) AS pembelian_terakhir
FROM dbo.suppliers s
LEFT JOIN dbo.pembelian_bahan pb ON pb.supplier_id = s.supplier_id
GROUP BY s.supplier_id, s.kode_supplier, s.nama_supplier, s.kategori;
GO

-- >>> miniworld/04_triggers_miniworld.sql
USE SekarMelati_Miniworld;
GO

-- 1. Otomatis update status_pesanan menjadi Lunas saat total pembayaran >= harga_total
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

-- 2. Audit pesanan -> menulis ke database terpisah SekarMelati_Sistem.dbo.audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_pesanan
ON dbo.pesanan
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        CASE WHEN d.pesanan_id IS NULL THEN N'ORDER_CREATED' ELSE N'ORDER_UPDATED' END,
        N'pesanan',
        i.pesanan_id,
        CASE
            WHEN d.pesanan_id IS NULL THEN NULL
            ELSE (SELECT d.no_pesanan, d.harga_total, d.status_pesanan FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
        END,
        (SELECT i.no_pesanan, i.harga_total, i.status_pesanan FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pesanan_id = i.pesanan_id;
END;
GO

-- 3. Audit pembayaran -> SekarMelati_Sistem.dbo.audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_pembayaran
ON dbo.pembayaran
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        N'PAYMENT_CREATED',
        N'pembayaran',
        i.pembayaran_id,
        NULL,
        (SELECT i.pesanan_id, i.jumlah, i.jenis_pembayaran FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i;
END;
GO

-- 4. Audit pengeluaran -> SekarMelati_Sistem.dbo.audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_pengeluaran
ON dbo.pengeluaran
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        N'EXPENSE_CREATED',
        N'pengeluaran',
        i.pengeluaran_id,
        NULL,
        (SELECT i.kategori_pengeluaran, i.jumlah, i.pembelian_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i;
END;
GO

-- 5. Audit perubahan proses produksi -> SekarMelati_Sistem.dbo.audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_produksi
ON dbo.proses_produksi
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        CASE
            WHEN d.produksi_id IS NULL THEN N'PRODUCTION_STAGE_CREATED'
            WHEN i.target_selesai <> d.target_selesai THEN N'PRODUCTION_RESCHEDULED'
            ELSE N'PRODUCTION_UPDATED'
        END,
        N'proses_produksi',
        i.produksi_id,
        CASE
            WHEN d.produksi_id IS NULL THEN NULL
            ELSE (SELECT d.nama_tahap, d.status_tahap, d.target_selesai, d.aktual_selesai FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
        END,
        (SELECT i.nama_tahap, i.status_tahap, i.target_selesai, i.aktual_selesai, i.jumlah_reschedule FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.produksi_id = i.produksi_id;
END;
GO

-- 6. Audit & auto-log perubahan status pengiriman
CREATE OR ALTER TRIGGER dbo.trg_audit_pengiriman
ON dbo.pengiriman
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Catat ke log_pengiriman jika baru dibuat atau status berubah
    INSERT INTO dbo.log_pengiriman (pengiriman_id, status_baru, keterangan, admin_id)
    SELECT
        i.pengiriman_id,
        i.status_pengiriman,
        CASE
            WHEN d.pengiriman_id IS NULL THEN N'Pengiriman dibuat (' + i.metode_pengiriman + N')'
            ELSE N'Status berubah dari ' + d.status_pengiriman + N' menjadi ' + i.status_pengiriman
        END,
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pengiriman_id = i.pengiriman_id
    WHERE d.pengiriman_id IS NULL OR i.status_pengiriman <> d.status_pengiriman;

    -- Catat ke SekarMelati_Sistem.dbo.audit_logs
    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        CASE WHEN d.pengiriman_id IS NULL THEN N'SHIPMENT_CREATED' ELSE N'SHIPMENT_UPDATED' END,
        N'pengiriman',
        i.pengiriman_id,
        CASE
            WHEN d.pengiriman_id IS NULL THEN NULL
            ELSE (SELECT d.no_pengiriman, d.status_pengiriman, d.no_resi FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
        END,
        (SELECT i.no_pengiriman, i.status_pengiriman, i.no_resi, i.tanggal_kirim, i.tanggal_diterima FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pengiriman_id = i.pengiriman_id;
END;
GO

-- >>> miniworld/05_stored_procedures_miniworld.sql
USE SekarMelati_Miniworld;
GO

-- ============================================================================
-- 1. sp_catat_pesanan_baru (prefix nomor nota diambil dari pengaturan_sistem)
-- ============================================================================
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

    IF SekarMelati_Sistem.dbo.fn_is_json_container(@items_json) = 0 OR LEFT(LTRIM(@items_json), 1) <> N'['
    BEGIN
        SELECT N'ITEMS_INVALID' AS result, NULL AS pesanan_id, NULL AS no_pesanan, NULL AS harga_total, NULL AS sisa_piutang, NULL AS status_pesanan;
        RETURN;
    END;

    DECLARE @items TABLE (rincian NVARCHAR(200), qty INT, harga DECIMAL(12, 2));
    BEGIN TRY
        INSERT INTO @items (rincian, qty, harga)
        SELECT LEFT(LTRIM(RTRIM(x.rincian_pesanan)), 200), x.kuantitas, ROUND(x.harga_per_item, 2)
        FROM OPENJSON(@items_json) WITH (
            rincian_pesanan NVARCHAR(200) N'$.rincian_pesanan',
            kuantitas       INT           N'$.kuantitas',
            harga_per_item  DECIMAL(12, 2) N'$.harga_per_item'
        ) x;
    END TRY
    BEGIN CATCH
        DELETE FROM @items;
    END CATCH;

    IF NOT EXISTS (SELECT 1 FROM @items) OR EXISTS (SELECT 1 FROM @items WHERE rincian IS NULL OR rincian = N'')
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
    IF EXISTS (SELECT 1 FROM @items WHERE harga IS NULL OR harga <= 0) OR @total <= 0 OR @total > 9999999999.99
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
    SELECT @admin_username = a.username FROM SekarMelati_Sistem.dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC SekarMelati_Sistem.dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @base_prefix NVARCHAR(10) = SekarMelati_Sistem.dbo.fn_get_setting(N'PREFIX_NO_PESANAN', N'SM-');
    DECLARE @prefix NVARCHAR(20) = @base_prefix + CONVERT(CHAR(6), @hari_ini, 12) + N'-';
    DECLARE @customer_id UNIQUEIDENTIFIER;
    DECLARE @last_seq INT;
    DECLARE @no_pesanan NVARCHAR(20);
    DECLARE @pesanan_id UNIQUEIDENTIFIER = NEWID();
    DECLARE @sisa DECIMAL(12, 2);
    DECLARE @status NVARCHAR(20);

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
            VALUES (@pesanan_id, @admin_id, @hari_ini, @dp_clean, CASE WHEN @dp_clean = @total THEN N'Pelunasan' ELSE N'DP' END);
        END;

        SET @sisa = dbo.fn_hitung_sisa_piutang(@pesanan_id);
        SELECT @status = ps.status_pesanan FROM dbo.pesanan ps WHERE ps.pesanan_id = @pesanan_id;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT N'SYSTEM_ERROR' AS result, NULL AS pesanan_id, NULL AS no_pesanan, NULL AS harga_total, NULL AS sisa_piutang, NULL AS status_pesanan;
        RETURN;
    END CATCH;

    SELECT N'SUCCESS' AS result, @pesanan_id AS pesanan_id, @no_pesanan AS no_pesanan,
           CAST(@total AS DECIMAL(12, 2)) AS harga_total, @sisa AS sisa_piutang, @status AS status_pesanan;
END;
GO

-- ============================================================================
-- 2. sp_catat_pembayaran
-- ============================================================================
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
        SELECT N'AMOUNT_INVALID' AS result, NULL AS pembayaran_id, NULL AS sisa_piutang_baru, NULL AS status_pesanan;
        RETURN;
    END;

    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM SekarMelati_Sistem.dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC SekarMelati_Sistem.dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @harga_total DECIMAL(12, 2), @tanggal_masuk DATE, @sisa DECIMAL(12, 2);
    DECLARE @sudah_ada BIT = 0, @jenis NVARCHAR(20);
    DECLARE @new_id UNIQUEIDENTIFIER = NULL, @sisa_baru DECIMAL(12, 2) = NULL, @status NVARCHAR(20) = NULL, @result NVARCHAR(30);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @harga_total = ps.harga_total, @tanggal_masuk = ps.tanggal_masuk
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

                SET @jenis = CASE
                    WHEN @jumlah_clean = @sisa THEN N'Pelunasan'
                    WHEN @jenis_pembayaran = N'Pelunasan' THEN N'Cicilan'
                    WHEN @jenis_pembayaran = N'DP' AND @sudah_ada = 0 THEN N'DP'
                    ELSE N'Cicilan'
                END;

                SET @new_id = NEWID();
                INSERT INTO dbo.pembayaran (pembayaran_id, pesanan_id, admin_id, tanggal_bayar, jumlah, jenis_pembayaran)
                VALUES (@new_id, @pesanan_id, @admin_id, @tanggal_bayar, @jumlah_clean, @jenis);

                SET @sisa_baru = dbo.fn_hitung_sisa_piutang(@pesanan_id);
                SELECT @status = ps.status_pesanan FROM dbo.pesanan ps WHERE ps.pesanan_id = @pesanan_id;
                SET @result = N'SUCCESS';
                COMMIT TRANSACTION;
            END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @result = N'SYSTEM_ERROR';
        SET @new_id = NULL; SET @sisa_baru = NULL; SET @status = NULL;
    END CATCH;

    SELECT @result AS result, @new_id AS pembayaran_id, @sisa_baru AS sisa_piutang_baru, @status AS status_pesanan;
END;
GO

-- ============================================================================
-- 3. sp_catat_pengeluaran
-- ============================================================================
CREATE OR ALTER PROCEDURE dbo.sp_catat_pengeluaran
    @admin_id             UNIQUEIDENTIFIER,
    @tanggal_pengeluaran  DATE,
    @kategori_pengeluaran NVARCHAR(20),
    @jumlah               DECIMAL(12, 2),
    @ip_address           NVARCHAR(45),
    @keterangan           NVARCHAR(255)    = NULL,
    @user_agent           NVARCHAR(500)    = NULL,
    @pembelian_id         UNIQUEIDENTIFIER = NULL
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
    SELECT @admin_username = a.username FROM SekarMelati_Sistem.dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC SekarMelati_Sistem.dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @new_id UNIQUEIDENTIFIER = NEWID(), @result NVARCHAR(30);
    BEGIN TRY
        INSERT INTO dbo.pengeluaran (pengeluaran_id, admin_id, pembelian_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan)
        VALUES (@new_id, @admin_id, @pembelian_id, @tanggal_pengeluaran, @kategori_pengeluaran, @jumlah_clean, @ket_clean);
        SET @result = N'SUCCESS';
    END TRY
    BEGIN CATCH
        SET @result = N'SYSTEM_ERROR';
        SET @new_id = NULL;
    END CATCH;

    SELECT @result AS result, @new_id AS pengeluaran_id;
END;
GO

-- ============================================================================
-- 4. sp_update_tahap_produksi (Proses Internal)
-- ============================================================================
CREATE OR ALTER PROCEDURE dbo.sp_update_tahap_produksi
    @produksi_id  UNIQUEIDENTIFIER,
    @status_baru  NVARCHAR(20),
    @admin_id     UNIQUEIDENTIFIER,
    @ip_address   NVARCHAR(45),
    @catatan      NVARCHAR(255) = NULL,
    @user_agent   NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.proses_produksi WHERE produksi_id = @produksi_id)
    BEGIN
        SELECT N'PRODUCTION_NOT_FOUND' AS result;
        RETURN;
    END;

    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM SekarMelati_Sistem.dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC SekarMelati_Sistem.dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @hari_ini DATE = dbo.fn_hari_ini();

    UPDATE dbo.proses_produksi
    SET status_tahap   = @status_baru,
        aktual_mulai   = CASE WHEN @status_baru = N'Dikerjakan' AND aktual_mulai IS NULL THEN @hari_ini ELSE aktual_mulai END,
        aktual_selesai = CASE WHEN @status_baru = N'Selesai' THEN @hari_ini ELSE aktual_selesai END,
        catatan        = COALESCE(@catatan, catatan)
    WHERE produksi_id = @produksi_id;

    SELECT
        N'SUCCESS' AS result,
        produksi_id,
        status_tahap,
        dbo.fn_status_ketepatan_produksi(target_selesai, aktual_selesai, status_tahap) AS status_ketepatan_waktu
    FROM dbo.proses_produksi
    WHERE produksi_id = @produksi_id;
END;
GO

-- ============================================================================
-- 5. sp_reschedule_produksi (Reschedule Timeline dengan aturan dari DB Sistem)
-- ============================================================================
CREATE OR ALTER PROCEDURE dbo.sp_reschedule_produksi
    @produksi_id       UNIQUEIDENTIFIER,
    @tanggal_baru      DATE,
    @alasan_reschedule NVARCHAR(255),
    @admin_id          UNIQUEIDENTIFIER,
    @ip_address        NVARCHAR(45),
    @disetujui_oleh_id UNIQUEIDENTIFIER = NULL,
    @user_agent        NVARCHAR(500)    = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NULLIF(LTRIM(RTRIM(@alasan_reschedule)), N'') IS NULL
    BEGIN
        SELECT N'REASON_REQUIRED' AS result;
        RETURN;
    END;

    DECLARE @tanggal_lama DATE, @target_mulai DATE, @jml_reschedule INT, @status_tahap NVARCHAR(20);
    SELECT
        @tanggal_lama   = target_selesai,
        @target_mulai   = target_mulai,
        @jml_reschedule = jumlah_reschedule,
        @status_tahap   = status_tahap
    FROM dbo.proses_produksi
    WHERE produksi_id = @produksi_id;

    IF @tanggal_lama IS NULL
    BEGIN
        SELECT N'PRODUCTION_NOT_FOUND' AS result;
        RETURN;
    END;
    IF @status_tahap = N'Selesai'
    BEGIN
        SELECT N'ALREADY_COMPLETED' AS result;
        RETURN;
    END;
    IF @tanggal_baru IS NULL OR @tanggal_baru < @target_mulai
    BEGIN
        SELECT N'DATE_INVALID' AS result;
        RETURN;
    END;

    -- Cek batas reschedule dari pengaturan_sistem
    DECLARE @maks_tanpa_pemilik INT = SekarMelati_Sistem.dbo.fn_get_setting_int(N'MAKS_RESCHEDULE_TANPA_PEMILIK', 2);
    IF (@jml_reschedule + 1) > @maks_tanpa_pemilik
    BEGIN
        DECLARE @approver_role NVARCHAR(20);
        SELECT @approver_role = role FROM SekarMelati_Sistem.dbo.admins WHERE admin_id = COALESCE(@disetujui_oleh_id, @admin_id);
        IF COALESCE(@approver_role, N'') <> N'Pemilik'
        BEGIN
            SELECT N'OWNER_APPROVAL_REQUIRED' AS result;
            RETURN;
        END;
    END;

    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM SekarMelati_Sistem.dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC SekarMelati_Sistem.dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.riwayat_reschedule_produksi (
            produksi_id, tanggal_selesai_lama, tanggal_selesai_baru,
            alasan_reschedule, diajukan_oleh_admin_id, disetujui_oleh_admin_id
        )
        VALUES (
            @produksi_id, @tanggal_lama, @tanggal_baru,
            LTRIM(RTRIM(@alasan_reschedule)), @admin_id, @disetujui_oleh_id
        );

        UPDATE dbo.proses_produksi
        SET target_selesai    = @tanggal_baru,
            jumlah_reschedule = jumlah_reschedule + 1
        WHERE produksi_id = @produksi_id;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT N'SYSTEM_ERROR' AS result;
        RETURN;
    END CATCH;

    SELECT N'SUCCESS' AS result, @produksi_id AS produksi_id, @tanggal_lama AS tanggal_lama,
           @tanggal_baru AS tanggal_baru, DATEDIFF(DAY, @tanggal_lama, @tanggal_baru) AS selisih_hari;
END;
GO

-- ============================================================================
-- 6. sp_buat_pengiriman (Modul Pengiriman)
-- ============================================================================
CREATE OR ALTER PROCEDURE dbo.sp_buat_pengiriman
    @pesanan_id         UNIQUEIDENTIFIER,
    @admin_id           UNIQUEIDENTIFIER,
    @metode_pengiriman  NVARCHAR(30),
    @nama_penerima      NVARCHAR(100),
    @no_kontak_penerima NVARCHAR(25),
    @alamat_tujuan      NVARCHAR(300),
    @ip_address         NVARCHAR(45),
    @ekspedisi_id       UNIQUEIDENTIFIER = NULL,
    @no_resi            NVARCHAR(60)     = NULL,
    @biaya_kirim        DECIMAL(12, 2)   = 0,
    @estimasi_tiba      DATE             = NULL,
    @user_agent         NVARCHAR(500)    = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.pesanan WHERE pesanan_id = @pesanan_id)
    BEGIN
        SELECT N'ORDER_NOT_FOUND' AS result, NULL AS pengiriman_id, NULL AS no_pengiriman;
        RETURN;
    END;

    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM SekarMelati_Sistem.dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC SekarMelati_Sistem.dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @hari_ini DATE = dbo.fn_hari_ini();
    DECLARE @base_prefix NVARCHAR(10) = SekarMelati_Sistem.dbo.fn_get_setting(N'PREFIX_NO_PENGIRIMAN', N'KRM-');
    DECLARE @prefix NVARCHAR(20) = @base_prefix + CONVERT(CHAR(6), @hari_ini, 12) + N'-';
    DECLARE @last_seq INT, @no_pengiriman NVARCHAR(25), @pengiriman_id UNIQUEIDENTIFIER = NEWID();

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @last_seq = COALESCE(MAX(TRY_CAST(RIGHT(k.no_pengiriman, 3) AS INT)), 0)
        FROM dbo.pengiriman k WITH (UPDLOCK, HOLDLOCK)
        WHERE k.no_pengiriman LIKE @prefix + N'%';

        SET @no_pengiriman = @prefix + RIGHT(N'000' + CAST(@last_seq + 1 AS NVARCHAR(10)), 3);

        INSERT INTO dbo.pengiriman (
            pengiriman_id, no_pengiriman, pesanan_id, ekspedisi_id, admin_id,
            metode_pengiriman, no_resi, nama_penerima, no_kontak_penerima,
            alamat_tujuan, biaya_kirim, estimasi_tiba, status_pengiriman
        )
        VALUES (
            @pengiriman_id, @no_pengiriman, @pesanan_id, @ekspedisi_id, @admin_id,
            @metode_pengiriman, @no_resi, @nama_penerima, @no_kontak_penerima,
            @alamat_tujuan, COALESCE(@biaya_kirim, 0), @estimasi_tiba, N'Siap Dikirim'
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT N'SYSTEM_ERROR' AS result, NULL AS pengiriman_id, NULL AS no_pengiriman;
        RETURN;
    END CATCH;

    SELECT N'SUCCESS' AS result, @pengiriman_id AS pengiriman_id, @no_pengiriman AS no_pengiriman;
END;
GO

-- ============================================================================
-- 7. sp_catat_pembelian_supplier (Supplier + Stok Bahan + Pengeluaran)
-- Format @items_json: [{"bahan_id": "<uuid>", "jumlah": 10, "harga_satuan": 45000}, ...]
-- ============================================================================
CREATE OR ALTER PROCEDURE dbo.sp_catat_pembelian_supplier
    @supplier_id        UNIQUEIDENTIFIER,
    @admin_id           UNIQUEIDENTIFIER,
    @no_faktur_supplier NVARCHAR(50),
    @tanggal_pembelian  DATE,
    @status_pembayaran  NVARCHAR(20), -- 'Lunas' | 'Tempo'
    @items_json         NVARCHAR(MAX),
    @ip_address         NVARCHAR(45),
    @catatan            NVARCHAR(255) = NULL,
    @user_agent         NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.suppliers WHERE supplier_id = @supplier_id AND is_active = 1)
    BEGIN
        SELECT N'SUPPLIER_NOT_FOUND' AS result, NULL AS pembelian_id, NULL AS total_biaya;
        RETURN;
    END;

    IF SekarMelati_Sistem.dbo.fn_is_json_container(@items_json) = 0
    BEGIN
        SELECT N'ITEMS_INVALID' AS result, NULL AS pembelian_id, NULL AS total_biaya;
        RETURN;
    END;

    DECLARE @items TABLE (bahan_id UNIQUEIDENTIFIER, jumlah DECIMAL(12, 2), harga_satuan DECIMAL(12, 2));
    INSERT INTO @items (bahan_id, jumlah, harga_satuan)
    SELECT x.bahan_id, x.jumlah, ROUND(x.harga_satuan, 2)
    FROM OPENJSON(@items_json) WITH (
        bahan_id     UNIQUEIDENTIFIER N'$.bahan_id',
        jumlah       DECIMAL(12, 2)   N'$.jumlah',
        harga_satuan DECIMAL(12, 2)   N'$.harga_satuan'
    ) x;

    IF NOT EXISTS (SELECT 1 FROM @items) OR EXISTS (SELECT 1 FROM @items WHERE bahan_id IS NULL OR jumlah <= 0 OR harga_satuan <= 0)
    BEGIN
        SELECT N'ITEMS_INVALID' AS result, NULL AS pembelian_id, NULL AS total_biaya;
        RETURN;
    END;

    DECLARE @total DECIMAL(12, 2) = (SELECT SUM(jumlah * harga_satuan) FROM @items);
    DECLARE @admin_username NVARCHAR(50);
    SELECT @admin_username = a.username FROM SekarMelati_Sistem.dbo.admins a WHERE a.admin_id = @admin_id;
    EXEC SekarMelati_Sistem.dbo.sp_set_audit_ctx @admin_id, @admin_username, @ip_address, @user_agent;

    DECLARE @pembelian_id UNIQUEIDENTIFIER = NEWID();

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.pembelian_bahan (pembelian_id, no_faktur_supplier, supplier_id, admin_id, tanggal_pembelian, total_biaya, status_pembayaran, catatan)
        VALUES (@pembelian_id, @no_faktur_supplier, @supplier_id, @admin_id, @tanggal_pembelian, @total, @status_pembayaran, @catatan);

        INSERT INTO dbo.detail_pembelian_bahan (pembelian_id, bahan_id, jumlah, harga_satuan)
        SELECT @pembelian_id, bahan_id, jumlah, harga_satuan FROM @items;

        -- Tambah stok bahan baku & update harga terakhir
        UPDATE bb
        SET bb.stok_tersedia  = bb.stok_tersedia + it.jumlah,
            bb.harga_terakhir = it.harga_satuan
        FROM dbo.bahan_baku bb
        INNER JOIN @items it ON it.bahan_id = bb.bahan_id;

        -- Jika langsung Lunas, otomatis catat sebagai pengeluaran kategori 'Bahan Baku'
        IF @status_pembayaran = N'Lunas'
        BEGIN
            INSERT INTO dbo.pengeluaran (admin_id, pembelian_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan)
            VALUES (@admin_id, @pembelian_id, @tanggal_pembelian, N'Bahan Baku', @total,
                    N'Pembelian supplier faktur ' + @no_faktur_supplier);
        END;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT N'SYSTEM_ERROR' AS result, NULL AS pembelian_id, NULL AS total_biaya;
        RETURN;
    END CATCH;

    SELECT N'SUCCESS' AS result, @pembelian_id AS pembelian_id, @total AS total_biaya;
END;
GO

-- >>> miniworld/06_seeds_miniworld.sql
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
