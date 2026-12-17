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
