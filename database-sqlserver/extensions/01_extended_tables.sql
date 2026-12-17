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
