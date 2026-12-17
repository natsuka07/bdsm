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
