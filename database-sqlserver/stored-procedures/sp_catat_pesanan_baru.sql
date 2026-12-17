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
