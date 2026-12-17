-- trg_audit_pembayaran (TSD 5.4): PAYMENT_CREATED ke audit_logs.
CREATE OR ALTER TRIGGER dbo.trg_audit_pembayaran
ON dbo.pembayaran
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
        dbo.fn_ctx_uuid(N'admin_id'),
        COALESCE(dbo.fn_ctx(N'admin_username'), N'system'),
        N'PAYMENT_CREATED',
        N'pembayaran',
        i.pembayaran_id,
        NULL,
        (
            SELECT
                i.pesanan_id,
                i.jumlah,
                i.jenis_pembayaran
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
        dbo.fn_ctx(N'user_agent')
    FROM INSERTED i;
END;
GO
