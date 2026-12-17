-- SP 2: sp_catat_percobaan_login (TSD 5.1)
-- Audit LOGIN_* dicatat trg_audit_login dari perubahan tabel admins.
CREATE OR ALTER PROCEDURE dbo.sp_catat_percobaan_login
    @username   NVARCHAR(50),
    @success    BIT,
    @ip_address NVARCHAR(45),
    @user_agent NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @admin_id UNIQUEIDENTIFIER;
    SELECT @admin_id = a.admin_id FROM dbo.admins a WHERE a.username = @username;

    IF @admin_id IS NULL
        RETURN;

    EXEC dbo.sp_set_audit_ctx NULL, NULL, @ip_address, @user_agent;

    DECLARE @now DATETIME2 = SYSUTCDATETIME();

    IF @success = 1
    BEGIN
        UPDATE dbo.admins
        SET failed_login_count = 0,
            locked_until       = NULL,
            last_login_at      = @now
        WHERE admin_id = @admin_id;
    END
    ELSE
    BEGIN
        UPDATE dbo.admins
        SET failed_login_count = CASE
                WHEN locked_until IS NOT NULL AND locked_until <= @now THEN 1
                ELSE failed_login_count + 1
            END,
            locked_until = CASE
                WHEN (CASE WHEN locked_until IS NOT NULL AND locked_until <= @now THEN 1
                           ELSE failed_login_count + 1 END) >= 3
                    THEN DATEADD(MINUTE, 15, @now)
                ELSE NULL
            END
        WHERE admin_id = @admin_id;
    END;
END;
GO
