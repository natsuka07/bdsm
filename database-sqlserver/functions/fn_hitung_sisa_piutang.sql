-- fn_hitung_sisa_piutang (TSD 5.2): harga_total - total dibayar.
-- Bernilai 0 bila pesanan lunas atau tidak ditemukan.
CREATE OR ALTER FUNCTION dbo.fn_hitung_sisa_piutang(@pesanan_id UNIQUEIDENTIFIER)
RETURNS DECIMAL(12, 2)
AS
BEGIN
    DECLARE @sisa DECIMAL(12, 2);
    SELECT @sisa = CASE
        WHEN ps.harga_total - dbo.fn_hitung_total_dibayar(ps.pesanan_id) > 0
            THEN ps.harga_total - dbo.fn_hitung_total_dibayar(ps.pesanan_id)
        ELSE 0
    END
    FROM dbo.pesanan ps
    WHERE ps.pesanan_id = @pesanan_id;

    RETURN COALESCE(@sisa, 0);
END;
GO
