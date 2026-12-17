-- fn_hitung_total_dibayar (TSD 5.2): total pembayaran satu pesanan, 0 bila belum ada.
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
