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
