USE SekarMelati_Miniworld;
GO

-- 1. Total pembayaran satu pesanan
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

-- 2. Sisa piutang pesanan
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

-- 3. Riwayat pembayaran (inline table-valued)
CREATE OR ALTER FUNCTION dbo.fn_riwayat_pembayaran(@pesanan_id UNIQUEIDENTIFIER)
RETURNS TABLE
AS
RETURN (
    SELECT b.tanggal_bayar, b.jenis_pembayaran, b.jumlah
    FROM dbo.pembayaran b
    WHERE b.pesanan_id = @pesanan_id
);
GO

-- 4. Frekuensi utang (membaca ambang batas dari SekarMelati_Sistem.dbo.pengaturan_sistem)
CREATE OR ALTER FUNCTION dbo.fn_hitung_frekuensi_utang(
    @ratio      DECIMAL(5, 2),
    @late_count INT
)
RETURNS NVARCHAR(20)
AS
BEGIN
    DECLARE @batas_ss_rasio DECIMAL(18, 2) = SekarMelati_Sistem.dbo.fn_get_setting_decimal(N'BATAS_RASIO_FREK_SANGAT_SERING', 70);
    DECLARE @batas_ss_kali  INT            = SekarMelati_Sistem.dbo.fn_get_setting_int(N'BATAS_KALI_TELAT_SANGAT_SERING', 3);
    DECLARE @batas_s_rasio  DECIMAL(18, 2) = SekarMelati_Sistem.dbo.fn_get_setting_decimal(N'BATAS_RASIO_FREK_SERING', 40);

    RETURN CASE
        WHEN COALESCE(@ratio, 0) >= @batas_ss_rasio OR COALESCE(@late_count, 0) >= @batas_ss_kali THEN N'Sangat Sering'
        WHEN COALESCE(@ratio, 0) >= @batas_s_rasio THEN N'Sering'
        ELSE N'Jarang'
    END;
END;
GO

-- 5. Level utang (membaca ambang batas dari SekarMelati_Sistem.dbo.pengaturan_sistem)
CREATE OR ALTER FUNCTION dbo.fn_tentukan_level_utang(
    @remaining DECIMAL(12, 2),
    @days_late INT,
    @freq      NVARCHAR(20)
)
RETURNS NVARCHAR(20)
AS
BEGIN
    IF @remaining IS NULL OR @days_late IS NULL
        RETURN N'Sedang';

    DECLARE @batas_rendah DECIMAL(18, 2) = SekarMelati_Sistem.dbo.fn_get_setting_decimal(N'BATAS_PIUTANG_RENDAH', 500000);
    DECLARE @batas_tinggi DECIMAL(18, 2) = SekarMelati_Sistem.dbo.fn_get_setting_decimal(N'BATAS_PIUTANG_TINGGI', 2000000);
    DECLARE @telat_sedang INT            = SekarMelati_Sistem.dbo.fn_get_setting_int(N'BATAS_TELAT_SEDANG_HARI', 14);
    DECLARE @telat_kritis INT            = SekarMelati_Sistem.dbo.fn_get_setting_int(N'BATAS_TELAT_KRITIS_HARI', 30);

    IF (@remaining > @batas_tinggi AND @days_late > @telat_kritis)
       OR (@freq = N'Sangat Sering' AND @days_late > @telat_kritis)
        RETURN N'Kritis';

    DECLARE @rank_nominal INT = CASE
        WHEN @remaining < @batas_rendah THEN 1
        WHEN @remaining <= @batas_tinggi THEN 2
        ELSE 3
    END;

    DECLARE @rank_waktu INT = CASE
        WHEN @days_late <= 0 THEN 1
        WHEN @days_late <= @telat_sedang THEN 2
        ELSE 3
    END;

    DECLARE @max_rank INT = CASE WHEN @rank_nominal >= @rank_waktu THEN @rank_nominal ELSE @rank_waktu END;

    RETURN CASE @max_rank
        WHEN 1 THEN N'Rendah'
        WHEN 2 THEN N'Sedang'
        ELSE N'Tinggi'
    END;
END;
GO

-- 6. Evaluasi status ketepatan waktu produksi (Tepat Waktu, Dipercepat, Terlambat, Dalam Proses)
CREATE OR ALTER FUNCTION dbo.fn_status_ketepatan_produksi(
    @target_selesai DATE,
    @aktual_selesai DATE,
    @status_tahap   NVARCHAR(20)
)
RETURNS NVARCHAR(25)
AS
BEGIN
    DECLARE @hari_ini DATE = dbo.fn_hari_ini();

    IF @status_tahap = N'Selesai' AND @aktual_selesai IS NOT NULL
    BEGIN
        IF @aktual_selesai < @target_selesai RETURN N'Dipercepat';
        IF @aktual_selesai = @target_selesai RETURN N'Tepat Waktu';
        RETURN N'Terlambat';
    END;

    IF @hari_ini > @target_selesai
        RETURN N'Terlambat';

    IF @status_tahap = N'Menunggu'
        RETURN N'Belum Mulai';

    RETURN N'Dalam Proses (On Track)';
END;
GO
