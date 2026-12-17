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
