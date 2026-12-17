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
