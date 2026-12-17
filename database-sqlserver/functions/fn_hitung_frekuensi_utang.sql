-- fn_hitung_frekuensi_utang (TSD 5.2 / FSD-2.9)
-- Rasio >= 70 ATAU keterlambatan >= 3 kali -> 'Sangat Sering'; 40-69 -> 'Sering'; < 40 -> 'Jarang'.
CREATE OR ALTER FUNCTION dbo.fn_hitung_frekuensi_utang(
    @ratio      DECIMAL(5, 2),
    @late_count INT
)
RETURNS NVARCHAR(20)
AS
BEGIN
    RETURN CASE
        WHEN COALESCE(@ratio, 0) >= 70 OR COALESCE(@late_count, 0) >= 3 THEN N'Sangat Sering'
        WHEN COALESCE(@ratio, 0) >= 40 THEN N'Sering'
        ELSE N'Jarang'
    END;
END;
GO
