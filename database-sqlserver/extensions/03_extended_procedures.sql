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
