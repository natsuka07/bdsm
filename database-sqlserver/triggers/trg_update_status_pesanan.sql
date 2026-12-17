-- trg_update_status_pesanan (TSD 5.4): status Lunas ditentukan di database.
-- Bila akumulasi pembayaran >= harga_total dan status masih Belum Lunas ->
-- status_pesanan = 'Lunas', tanggal_lunas = tanggal bayar terakhir.
CREATE OR ALTER TRIGGER dbo.trg_update_status_pesanan
ON dbo.pembayaran
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE ps
    SET ps.status_pesanan = N'Lunas',
        ps.tanggal_lunas  = x.tanggal_terakhir
    FROM dbo.pesanan ps
    INNER JOIN (
        SELECT
            b.pesanan_id,
            SUM(b.jumlah)        AS total_bayar,
            MAX(b.tanggal_bayar) AS tanggal_terakhir
        FROM dbo.pembayaran b
        INNER JOIN (SELECT DISTINCT pesanan_id FROM INSERTED) ins
            ON ins.pesanan_id = b.pesanan_id
        GROUP BY b.pesanan_id
    ) x ON ps.pesanan_id = x.pesanan_id
    WHERE ps.status_pesanan = N'Belum Lunas'
      AND x.total_bayar >= ps.harga_total;
END;
GO
