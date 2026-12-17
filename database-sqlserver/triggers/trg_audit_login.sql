-- trg_audit_login (TSD 5.4): login berhasil, gagal, dan lockout dicatat dari perubahan tabel admins
-- yang dilakukan sp_catat_percobaan_login. IP dari SESSION_CONTEXT('ip_address').
-- action_type: LOGIN_SUCCESS | LOGIN_FAILED | LOGIN_LOCKED.
-- Kegagalan menulis log tidak boleh membatalkan login (TRY/CATCH).
CREATE OR ALTER TRIGGER dbo.trg_audit_login
ON dbo.admins
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT (UPDATE(last_login_at) OR UPDATE(failed_login_count) OR UPDATE(locked_until))
        RETURN;

    BEGIN TRY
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
            i.admin_id,
            i.username,
            CASE
                WHEN flags.v_success = 1 THEN N'LOGIN_SUCCESS'
                WHEN flags.v_locked  = 1 THEN N'LOGIN_LOCKED'
                ELSE N'LOGIN_FAILED'
            END,
            N'Autentikasi',
            i.admin_id,
            NULL,
            (
                SELECT
                    CASE
                        WHEN flags.v_success = 1 THEN N'Berhasil'
                        WHEN flags.v_locked  = 1 THEN N'Terkunci'
                        ELSE N'Gagal'
                    END AS hasil,
                    i.failed_login_count AS percobaan_gagal
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            ),
            COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
            dbo.fn_ctx(N'user_agent')
        FROM INSERTED i
        INNER JOIN DELETED d ON d.admin_id = i.admin_id
        CROSS APPLY (
            SELECT
                CASE
                    WHEN i.last_login_at IS NOT NULL
                     AND (d.last_login_at IS NULL OR i.last_login_at > d.last_login_at)
                        THEN 1 ELSE 0
                END AS v_success,
                CASE
                    WHEN i.locked_until IS NOT NULL
                     AND (d.locked_until IS NULL OR i.locked_until <> d.locked_until)
                        THEN 1 ELSE 0
                END AS v_locked,
                CASE
                    WHEN i.failed_login_count <> d.failed_login_count AND i.failed_login_count > 0
                        THEN 1 ELSE 0
                END AS v_failed
        ) flags
        WHERE flags.v_success = 1 OR flags.v_locked = 1 OR flags.v_failed = 1;
    END TRY
    BEGIN CATCH
        -- Sengaja ditelan: proses login tetap berjalan.
    END CATCH;
END;
GO
