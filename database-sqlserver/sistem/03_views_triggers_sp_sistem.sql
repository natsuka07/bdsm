USE SekarMelati_Sistem;
GO

CREATE OR ALTER VIEW dbo.v_audit_detail AS
SELECT
    log_id,
    source_db,
    created_at,
    admin_username,
    action_type,
    resource_type,
    resource_id,
    old_values,
    new_values,
    ip_address,
    user_agent
FROM dbo.audit_logs;
GO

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
            source_db, admin_id, admin_username, action_type, resource_type, resource_id,
            old_values, new_values, ip_address, user_agent
        )
        SELECT
            N'SekarMelati_Sistem',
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
                    CASE WHEN flags.v_success = 1 THEN N'Berhasil'
                         WHEN flags.v_locked  = 1 THEN N'Terkunci'
                         ELSE N'Gagal' END AS hasil,
                    i.failed_login_count AS percobaan_gagal
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            ),
            COALESCE(dbo.fn_ctx(N'ip_address'), N'unknown'),
            dbo.fn_ctx(N'user_agent')
        FROM INSERTED i
        INNER JOIN DELETED d ON d.admin_id = i.admin_id
        CROSS APPLY (
            SELECT
                CASE WHEN i.last_login_at IS NOT NULL AND (d.last_login_at IS NULL OR i.last_login_at > d.last_login_at) THEN 1 ELSE 0 END AS v_success,
                CASE WHEN i.locked_until IS NOT NULL AND (d.locked_until IS NULL OR i.locked_until <> d.locked_until) THEN 1 ELSE 0 END AS v_locked,
                CASE WHEN i.failed_login_count <> d.failed_login_count AND i.failed_login_count > 0 THEN 1 ELSE 0 END AS v_failed
        ) flags
        WHERE flags.v_success = 1 OR flags.v_locked = 1 OR flags.v_failed = 1;
    END TRY
    BEGIN CATCH
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_tulis_audit_log
    @admin_username NVARCHAR(50),
    @action_type    NVARCHAR(50),
    @ip_address     NVARCHAR(45),
    @admin_id       UNIQUEIDENTIFIER = NULL,
    @resource_type  NVARCHAR(50)     = NULL,
    @resource_id    UNIQUEIDENTIFIER = NULL,
    @new_values     NVARCHAR(MAX)    = NULL,
    @user_agent     NVARCHAR(500)    = NULL,
    @source_db      NVARCHAR(50)     = N'SekarMelati_Sistem',
    @old_values     NVARCHAR(MAX)    = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @new_json NVARCHAR(MAX) = NULL;
    IF @new_values IS NOT NULL
    BEGIN
        IF dbo.fn_is_json_container(@new_values) = 1
            SET @new_json = @new_values;
        ELSE
            SET @new_json = (SELECT @new_values AS pesan FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    END;

    DECLARE @old_json NVARCHAR(MAX) = NULL;
    IF @old_values IS NOT NULL AND dbo.fn_is_json_container(@old_values) = 1
        SET @old_json = @old_values;

    INSERT INTO dbo.audit_logs (
        source_db, admin_id, admin_username, action_type, resource_type, resource_id,
        old_values, new_values, ip_address, user_agent
    )
    VALUES (
        COALESCE(@source_db, N'SekarMelati_Sistem'),
        @admin_id,
        COALESCE(@admin_username, N'unknown'),
        @action_type,
        @resource_type,
        @resource_id,
        @old_json,
        @new_json,
        COALESCE(@ip_address, N'unknown'),
        @user_agent
    );
END;
GO

-- Menggunakan MAX_FAILED_LOGIN & LOCKOUT_MINUTES dari pengaturan_sistem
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
    IF @admin_id IS NULL RETURN;

    EXEC dbo.sp_set_audit_ctx NULL, NULL, @ip_address, @user_agent;

    DECLARE @now DATETIME2 = SYSUTCDATETIME();
    DECLARE @max_fail INT = dbo.fn_get_setting_int(N'MAX_FAILED_LOGIN', 3);
    DECLARE @lock_min INT = dbo.fn_get_setting_int(N'LOCKOUT_MINUTES', 15);

    IF @success = 1
    BEGIN
        UPDATE dbo.admins
        SET failed_login_count = 0, locked_until = NULL, last_login_at = @now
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
                           ELSE failed_login_count + 1 END) >= @max_fail
                    THEN DATEADD(MINUTE, @lock_min, @now)
                ELSE NULL
            END
        WHERE admin_id = @admin_id;
    END;
END;
GO

-- Mengubah pengaturan sistem dan otomatis mencatat audit log
CREATE OR ALTER PROCEDURE dbo.sp_ubah_pengaturan
    @kode_pengaturan NVARCHAR(100),
    @nilai_baru      NVARCHAR(500),
    @admin_id        UNIQUEIDENTIFIER,
    @ip_address      NVARCHAR(45),
    @user_agent      NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @nilai_lama NVARCHAR(500);
    DECLARE @admin_username NVARCHAR(50);

    SELECT @nilai_lama = nilai FROM dbo.pengaturan_sistem WHERE kode_pengaturan = @kode_pengaturan;
    IF @nilai_lama IS NULL
    BEGIN
        SELECT N'SETTING_NOT_FOUND' AS result;
        RETURN;
    END;

    SELECT @admin_username = username FROM dbo.admins WHERE admin_id = @admin_id;

    UPDATE dbo.pengaturan_sistem
    SET nilai = @nilai_baru,
        updated_by = @admin_id,
        updated_at = SYSUTCDATETIME()
    WHERE kode_pengaturan = @kode_pengaturan;

    DECLARE @old_j NVARCHAR(MAX) = (SELECT @nilai_lama AS nilai FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @new_j NVARCHAR(MAX) = (SELECT @nilai_baru AS nilai FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);

    EXEC dbo.sp_tulis_audit_log
        @admin_username = @admin_username,
        @action_type    = N'SETTING_UPDATED',
        @ip_address     = @ip_address,
        @admin_id       = @admin_id,
        @resource_type  = N'pengaturan_sistem',
        @resource_id    = NULL,
        @new_values     = @new_j,
        @user_agent     = @user_agent,
        @source_db      = N'SekarMelati_Sistem',
        @old_values     = @old_j;

    SELECT N'SUCCESS' AS result, @kode_pengaturan AS kode_pengaturan, @nilai_baru AS nilai_baru;
END;
GO
