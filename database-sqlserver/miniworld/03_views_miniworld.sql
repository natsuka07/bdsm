USE SekarMelati_Miniworld;
GO

-- 1. Agregasi pembayaran per pesanan
CREATE OR ALTER VIEW dbo.v_total_pembayaran AS
SELECT
    p.pesanan_id,
    SUM(b.jumlah) AS total_paid,
    COUNT(*) AS payment_count,
    SUM(CASE WHEN b.tanggal_bayar > p.tenggat THEN 1 ELSE 0 END) AS late_count
FROM dbo.pembayaran b
INNER JOIN dbo.pesanan p ON p.pesanan_id = b.pesanan_id
GROUP BY p.pesanan_id;
GO

-- 2. Ringkasan pesanan
CREATE OR ALTER VIEW dbo.v_ringkasan_pesanan AS
SELECT
    p.pesanan_id,
    p.no_pesanan,
    p.customer_id,
    c.nama_customer,
    p.tanggal_masuk,
    p.tenggat,
    p.tanggal_lunas,
    p.harga_total,
    COALESCE(t.total_paid, 0) AS total_paid,
    p.harga_total - COALESCE(t.total_paid, 0) AS remaining_debt,
    COALESCE(t.payment_count, 0) AS payment_count,
    COALESCE(t.late_count, 0) AS late_count,
    CASE
        WHEN p.status_pesanan = N'Belum Lunas' AND h.hari_ini > p.tenggat
            THEN DATEDIFF(DAY, p.tenggat, h.hari_ini)
        ELSE 0
    END AS days_late,
    p.status_pesanan
FROM dbo.pesanan p
INNER JOIN dbo.customers c ON c.customer_id = p.customer_id
LEFT JOIN dbo.v_total_pembayaran t ON t.pesanan_id = p.pesanan_id
CROSS APPLY (SELECT dbo.fn_hari_ini() AS hari_ini) h;
GO

-- 3. Daftar piutang
CREATE OR ALTER VIEW dbo.v_daftar_piutang AS
SELECT
    customer_id, nama_customer, pesanan_id, no_pesanan,
    harga_total, remaining_debt, tenggat, status_pesanan
FROM dbo.v_ringkasan_pesanan
WHERE status_pesanan = N'Belum Lunas';
GO

-- 4. Frekuensi utang
CREATE OR ALTER VIEW dbo.v_frekuensi_utang AS
SELECT
    customer_id,
    nama_customer,
    COUNT(*) AS total_pesanan,
    SUM(CASE WHEN status_pesanan = N'Belum Lunas' OR tanggal_lunas > tanggal_masuk THEN 1 ELSE 0 END) AS debt_pesanan,
    SUM(late_count) AS total_late,
    SUM(remaining_debt) AS total_debt,
    MAX(days_late) AS max_days_late
FROM dbo.v_ringkasan_pesanan
GROUP BY customer_id, nama_customer;
GO

-- 5. Laporan level utang
CREATE OR ALTER VIEW dbo.v_laporan_level_utang AS
SELECT
    f.customer_id,
    f.nama_customer,
    f.total_debt,
    fr.freq_category,
    f.total_late,
    f.max_days_late AS days_late,
    lv.debt_level
FROM dbo.v_frekuensi_utang f
CROSS APPLY (
    SELECT dbo.fn_hitung_frekuensi_utang(
        CAST(
            CASE
                WHEN f.total_pesanan = 1
                    THEN CASE WHEN f.total_late > 0 OR f.max_days_late > 0 THEN 100 ELSE 0 END
                ELSE 100.0 * f.debt_pesanan / NULLIF(f.total_pesanan, 0)
            END AS DECIMAL(5, 2)
        ),
        f.total_late
    ) AS freq_category
) fr
CROSS APPLY (
    SELECT dbo.fn_tentukan_level_utang(f.total_debt, f.max_days_late, fr.freq_category) AS debt_level
) lv
WHERE f.total_debt > 0;
GO

-- 6. Riwayat transaksi
CREATE OR ALTER VIEW dbo.v_riwayat_transaksi AS
SELECT
    pesanan_id, no_pesanan, nama_customer, tanggal_masuk,
    harga_total, total_paid, remaining_debt, status_pesanan
FROM dbo.v_ringkasan_pesanan;
GO

-- 7. Tracking Proses Produksi Internal & Ketepatan Waktu (Timeline)
CREATE OR ALTER VIEW dbo.v_tracking_produksi AS
SELECT
    pr.produksi_id,
    ps.pesanan_id,
    ps.no_pesanan,
    c.nama_customer,
    ps.tenggat AS tenggat_pesanan,
    pr.urutan_tahap,
    pr.nama_tahap,
    pg.nama_pegawai,
    pg.divisi,
    pr.target_mulai,
    pr.target_selesai_awal,
    pr.target_selesai,
    pr.aktual_mulai,
    pr.aktual_selesai,
    pr.status_tahap,
    pr.jumlah_reschedule,
    dbo.fn_status_ketepatan_produksi(pr.target_selesai, pr.aktual_selesai, pr.status_tahap) AS status_ketepatan_waktu,
    CASE
        WHEN pr.status_tahap = N'Selesai' AND pr.aktual_selesai IS NOT NULL
            THEN DATEDIFF(DAY, pr.target_selesai, pr.aktual_selesai)
        WHEN dbo.fn_hari_ini() > pr.target_selesai
            THEN DATEDIFF(DAY, pr.target_selesai, dbo.fn_hari_ini())
        ELSE 0
    END AS selisih_hari_keterlambatan,
    DATEDIFF(DAY, pr.target_selesai_awal, pr.target_selesai) AS total_geser_reschedule_hari
FROM dbo.proses_produksi pr
INNER JOIN dbo.pesanan ps ON ps.pesanan_id = pr.pesanan_id
INNER JOIN dbo.customers c ON c.customer_id = ps.customer_id
LEFT JOIN dbo.pegawai_internal pg ON pg.pegawai_id = pr.pegawai_id;
GO

-- 8. Rekap Reschedule Produksi per Pesanan
CREATE OR ALTER VIEW dbo.v_rekap_reschedule AS
SELECT
    ps.pesanan_id,
    ps.no_pesanan,
    c.nama_customer,
    COUNT(r.reschedule_id) AS total_kali_reschedule,
    COALESCE(SUM(r.selisih_hari), 0) AS total_pergeseran_hari,
    MAX(r.created_at) AS reschedule_terakhir_at
FROM dbo.pesanan ps
INNER JOIN dbo.customers c ON c.customer_id = ps.customer_id
INNER JOIN dbo.proses_produksi pr ON pr.pesanan_id = ps.pesanan_id
INNER JOIN dbo.riwayat_reschedule_produksi r ON r.produksi_id = pr.produksi_id
GROUP BY ps.pesanan_id, ps.no_pesanan, c.nama_customer;
GO

-- 9. Status Pengiriman & Ketepatan Tiba
CREATE OR ALTER VIEW dbo.v_status_pengiriman AS
SELECT
    k.pengiriman_id,
    k.no_pengiriman,
    ps.pesanan_id,
    ps.no_pesanan,
    c.nama_customer,
    k.metode_pengiriman,
    e.nama_ekspedisi,
    k.no_resi,
    k.nama_penerima,
    k.alamat_tujuan,
    k.biaya_kirim,
    k.tanggal_kirim,
    k.estimasi_tiba,
    k.tanggal_diterima,
    k.status_pengiriman,
    CASE
        WHEN k.status_pengiriman = N'Terkirim' AND k.estimasi_tiba IS NOT NULL AND k.tanggal_diterima IS NOT NULL
            THEN CASE
                WHEN k.tanggal_diterima <= k.estimasi_tiba THEN N'Tepat Waktu'
                ELSE N'Terlambat (' + CAST(DATEDIFF(DAY, k.estimasi_tiba, k.tanggal_diterima) AS NVARCHAR(10)) + N' hari)'
            END
        WHEN k.status_pengiriman = N'Dalam Pengiriman' AND k.estimasi_tiba IS NOT NULL AND dbo.fn_hari_ini() > k.estimasi_tiba
            THEN N'Melewati Estimasi'
        ELSE N'-'
    END AS status_ketepatan_kirim
FROM dbo.pengiriman k
INNER JOIN dbo.pesanan ps ON ps.pesanan_id = k.pesanan_id
INNER JOIN dbo.customers c ON c.customer_id = ps.customer_id
LEFT JOIN dbo.ekspedisi e ON e.ekspedisi_id = k.ekspedisi_id;
GO

-- 10. Rekap Pembelian per Supplier
CREATE OR ALTER VIEW dbo.v_rekap_pembelian_supplier AS
SELECT
    s.supplier_id,
    s.kode_supplier,
    s.nama_supplier,
    s.kategori,
    COUNT(pb.pembelian_id) AS jumlah_transaksi,
    COALESCE(SUM(pb.total_biaya), 0) AS total_nilai_pembelian,
    MAX(pb.tanggal_pembelian) AS pembelian_terakhir
FROM dbo.suppliers s
LEFT JOIN dbo.pembelian_bahan pb ON pb.supplier_id = s.supplier_id
GROUP BY s.supplier_id, s.kode_supplier, s.nama_supplier, s.kategori;
GO
