-- Seed referensi level_utang (TSD 4.3g).
-- Kritis tidak punya batas atas (batas_max_piutang NULL).
MERGE dbo.level_utang AS target
USING (
    VALUES
        (N'Rendah', 0,       500000),
        (N'Sedang', 500000,  2000000),
        (N'Tinggi', 2000000, NULL),
        (N'Kritis', 2000000, NULL)
) AS src (nama_level, batas_min_piutang, batas_max_piutang)
ON target.nama_level = src.nama_level
WHEN MATCHED THEN
    UPDATE SET
        batas_min_piutang = src.batas_min_piutang,
        batas_max_piutang = src.batas_max_piutang
WHEN NOT MATCHED THEN
    INSERT (nama_level, batas_min_piutang, batas_max_piutang)
    VALUES (src.nama_level, src.batas_min_piutang, src.batas_max_piutang);
GO
