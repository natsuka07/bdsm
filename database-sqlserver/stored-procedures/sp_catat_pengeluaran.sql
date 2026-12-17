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
