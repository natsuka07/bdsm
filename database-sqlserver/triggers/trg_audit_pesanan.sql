-- trg_audit_pesanan (TSD 5.4): ORDER_CREATED / ORDER_UPDATED ke audit_logs.
-- Identitas pelaku dibaca dari SESSION_CONTEXT (diisi sp_set_audit_ctx oleh SP).
CREATE OR ALTER TRIGGER dbo.trg_audit_pesanan
ON dbo.pesanan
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
        CASE WHEN d.pesanan_id IS NULL THEN N'ORDER_CREATED' ELSE N'ORDER_UPDATED' END,
        N'pesanan',
        i.pesanan_id,
        CASE
            WHEN d.pesanan_id IS NULL THEN NULL
            ELSE (
                SELECT
                    d.no_pesanan,
                    d.harga_total,
                    d.status_pesanan
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            )
        END,
        (
            SELECT
                i.no_pesanan,
                i.harga_total,
                i.status_pesanan
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
        dbo.fn_ctx(N'user_agent')
    FROM INSERTED i
    LEFT JOIN DELETED d ON d.pesanan_id = i.pesanan_id;
END;
GO
