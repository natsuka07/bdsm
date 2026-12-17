-- ============================================================================
-- EKSTENSI VIEWS & TRIGGERS SQL SERVER
-- ============================================================================

-- 1. View stok menipis (alert restock)
CREATE OR ALTER VIEW dbo.v_stok_menipis AS
SELECT
    sb.barang_id,
    sb.kode_barang,
    sb.nama_barang,
    kb.nama_kategori,
    sb.jenis_barang,
    sb.satuan,
    sb.stok_tersedia,
    sb.stok_minimum,
    (sb.stok_minimum - sb.stok_tersedia) AS kekurangan_stok,
    sb.harga_beli_terakhir,
    sb.lokasi_rak,
    pe.nama_pihak AS supplier_utama,
    pe.no_kontak  AS kontak_supplier
FROM dbo.stok_barang sb
LEFT JOIN dbo.kategori_barang kb ON kb.kategori_id = sb.kategori_id
LEFT JOIN dbo.pihak_eksternal pe ON pe.eksternal_id = sb.eksternal_id_utama
WHERE sb.is_active = 1
  AND sb.stok_tersedia <= sb.stok_minimum;
GO

-- 2. View progres produksi pesanan (gabungan pesanan + penugasan pekerja/mitra)
CREATE OR ALTER VIEW dbo.v_progres_produksi_pesanan AS
SELECT
    p.pesanan_id,
    p.no_pesanan,
    c.nama_customer,
    p.tanggal_masuk,
    p.tenggat,
    p.status_pesanan,
    COUNT(t.tugas_id) AS total_tugas,
    SUM(CASE WHEN t.status_tugas = N'Selesai' THEN 1 ELSE 0 END) AS tugas_selesai,
    SUM(CASE WHEN t.status_tugas = N'Dikerjakan' THEN 1 ELSE 0 END) AS tugas_berjalan,
    COALESCE(SUM(t.upah_borongan), 0) AS estimasi_total_upah
FROM dbo.pesanan p
INNER JOIN dbo.customers c ON c.customer_id = p.customer_id
LEFT JOIN dbo.penugasan_pesanan t ON t.pesanan_id = p.pesanan_id
GROUP BY
    p.pesanan_id,
    p.no_pesanan,
    c.nama_customer,
    p.tanggal_masuk,
    p.tenggat,
    p.status_pesanan;
GO

-- 3. View monitoring pengiriman pesanan
CREATE OR ALTER VIEW dbo.v_monitoring_pengiriman AS
SELECT
    pg.pengiriman_id,
    pg.no_pengiriman,
    ps.pesanan_id,
    ps.no_pesanan,
    c.nama_customer,
    ps.status_pesanan,
    k.kode_kurir,
    k.nama_kurir,
    k.tipe_kurir,
    pg.alamat_tujuan,
    pg.no_resi,
    pg.ongkos_kirim,
    pg.ditanggung_oleh,
    pg.status_pengiriman,
    pg.tanggal_kirim,
    pg.tanggal_diterima,
    pg.nama_penerima
FROM dbo.pengiriman_pesanan pg
INNER JOIN dbo.pesanan ps ON ps.pesanan_id = pg.pesanan_id
INNER JOIN dbo.customers c ON c.customer_id = ps.customer_id
INNER JOIN dbo.kurir k ON k.kurir_id = pg.kurir_id;
GO

-- 4. View rekap upah borongan per pekerja
CREATE OR ALTER VIEW dbo.v_rekap_upah_pekerja AS
SELECT
    pk.pekerja_id,
    pk.kode_pekerja,
    pk.nama_pekerja,
    pk.jabatan,
    pk.tipe_upah,
    COUNT(t.tugas_id) AS jumlah_tugas,
    SUM(CASE WHEN t.status_tugas = N'Selesai' THEN 1 ELSE 0 END) AS tugas_selesai,
    COALESCE(SUM(CASE WHEN t.status_tugas = N'Selesai' THEN t.upah_borongan ELSE 0 END), 0) AS total_upah_selesai,
    COALESCE(SUM(CASE WHEN t.status_tugas <> N'Selesai' THEN t.upah_borongan ELSE 0 END), 0) AS total_upah_berjalan
FROM dbo.pekerja pk
LEFT JOIN dbo.penugasan_pesanan t ON t.pekerja_id = pk.pekerja_id
GROUP BY
    pk.pekerja_id,
    pk.kode_pekerja,
    pk.nama_pekerja,
    pk.jabatan,
    pk.tipe_upah;
GO

-- 5. Trigger audit mutasi stok -> audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_mutasi_stok
ON dbo.mutasi_stok
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.audit_logs (
        admin_id,
        admin_username,
        action_type,
        resource_type,
        resource_id,
        old_values,
        new_values,
        ip_address,
        user_agent
    )
    SELECT
        COALESCE(i.created_by_admin_id, dbo.fn_ctx_uuid(N'admin_id')),
        COALESCE(dbo.fn_ctx(N'admin_username'), N'system'),
        N'STOCK_MUTATION',
        N'mutasi_stok',
        i.mutasi_id,
        NULL,
        (
            SELECT
                i.barang_id,
                i.tipe_mutasi,
                i.jumlah,
                i.stok_sebelum,
                i.stok_sesudah,
                i.referensi_tipe
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
        dbo.fn_ctx(N'user_agent')
    FROM INSERTED i;
END;
GO

-- 6. Trigger audit pengiriman pesanan -> audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_pengiriman
ON dbo.pengiriman_pesanan
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.audit_logs (
        admin_id,
        admin_username,
        action_type,
        resource_type,
        resource_id,
        old_values,
        new_values,
        ip_address,
        user_agent
    )
    SELECT
        dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(dbo.fn_ctx(N'admin_username'), N'system'),
        CASE WHEN d.pengiriman_id IS NULL THEN N'SHIPMENT_CREATED' ELSE N'SHIPMENT_UPDATED' END,
        N'pengiriman_pesanan',
        i.pengiriman_id,
        CASE
            WHEN d.pengiriman_id IS NULL THEN NULL
            ELSE (
                SELECT
                    d.no_pengiriman,
                    d.status_pengiriman,
                    d.no_resi
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            )
        END,
        (
            SELECT
                i.no_pengiriman,
                i.status_pengiriman,
                i.no_resi,
                i.kurir_id
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
        dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pengiriman_id = i.pengiriman_id;
END;
GO
