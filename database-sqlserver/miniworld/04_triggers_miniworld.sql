USE SekarMelati_Miniworld;
GO

-- 1. Otomatis update status_pesanan menjadi Lunas saat total pembayaran >= harga_total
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

-- 2. Audit pesanan -> menulis ke database terpisah SekarMelati_Sistem.dbo.audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_pesanan
ON dbo.pesanan
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        CASE WHEN d.pesanan_id IS NULL THEN N'ORDER_CREATED' ELSE N'ORDER_UPDATED' END,
        N'pesanan',
        i.pesanan_id,
        CASE
            WHEN d.pesanan_id IS NULL THEN NULL
            ELSE (SELECT d.no_pesanan, d.harga_total, d.status_pesanan FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
        END,
        (SELECT i.no_pesanan, i.harga_total, i.status_pesanan FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pesanan_id = i.pesanan_id;
END;
GO

-- 3. Audit pembayaran -> SekarMelati_Sistem.dbo.audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_pembayaran
ON dbo.pembayaran
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        N'PAYMENT_CREATED',
        N'pembayaran',
        i.pembayaran_id,
        NULL,
        (SELECT i.pesanan_id, i.jumlah, i.jenis_pembayaran FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i;
END;
GO

-- 4. Audit pengeluaran -> SekarMelati_Sistem.dbo.audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_pengeluaran
ON dbo.pengeluaran
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        N'EXPENSE_CREATED',
        N'pengeluaran',
        i.pengeluaran_id,
        NULL,
        (SELECT i.kategori_pengeluaran, i.jumlah, i.pembelian_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i;
END;
GO

-- 5. Audit perubahan proses produksi -> SekarMelati_Sistem.dbo.audit_logs
CREATE OR ALTER TRIGGER dbo.trg_audit_produksi
ON dbo.proses_produksi
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        CASE
            WHEN d.produksi_id IS NULL THEN N'PRODUCTION_STAGE_CREATED'
            WHEN i.target_selesai <> d.target_selesai THEN N'PRODUCTION_RESCHEDULED'
            ELSE N'PRODUCTION_UPDATED'
        END,
        N'proses_produksi',
        i.produksi_id,
        CASE
            WHEN d.produksi_id IS NULL THEN NULL
            ELSE (SELECT d.nama_tahap, d.status_tahap, d.target_selesai, d.aktual_selesai FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
        END,
        (SELECT i.nama_tahap, i.status_tahap, i.target_selesai, i.aktual_selesai, i.jumlah_reschedule FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.produksi_id = i.produksi_id;
END;
GO

-- 6. Audit & auto-log perubahan status pengiriman
CREATE OR ALTER TRIGGER dbo.trg_audit_pengiriman
ON dbo.pengiriman
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Catat ke log_pengiriman jika baru dibuat atau status berubah
    INSERT INTO dbo.log_pengiriman (pengiriman_id, status_baru, keterangan, admin_id)
    SELECT
        i.pengiriman_id,
        i.status_pengiriman,
        CASE
            WHEN d.pengiriman_id IS NULL THEN N'Pengiriman dibuat (' + i.metode_pengiriman + N')'
            ELSE N'Status berubah dari ' + d.status_pengiriman + N' menjadi ' + i.status_pengiriman
        END,
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pengiriman_id = i.pengiriman_id
    WHERE d.pengiriman_id IS NULL OR i.status_pengiriman <> d.status_pengiriman;

    -- Catat ke SekarMelati_Sistem.dbo.audit_logs
    INSERT INTO SekarMelati_Sistem.dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    SELECT
        N'SekarMelati_Miniworld',
        SekarMelati_Sistem.dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'admin_username'), N'system'),
        CASE WHEN d.pengiriman_id IS NULL THEN N'SHIPMENT_CREATED' ELSE N'SHIPMENT_UPDATED' END,
        N'pengiriman',
        i.pengiriman_id,
        CASE
            WHEN d.pengiriman_id IS NULL THEN NULL
            ELSE (SELECT d.no_pengiriman, d.status_pengiriman, d.no_resi FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
        END,
        (SELECT i.no_pengiriman, i.status_pengiriman, i.no_resi, i.tanggal_kirim, i.tanggal_diterima FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        COALESCE(SekarMelati_Sistem.dbo.fn_ctx(N'ip_address'), N'unknown'),
        SekarMelati_Sistem.dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pengiriman_id = i.pengiriman_id;
END;
GO
