-- sp_tulis_audit_log (TSD 5.1): kejadian yang tidak dicatat trigger
-- (LOGIN_FAILED tanpa baris admin, LOGOUT, ACCESS_DENIED, ROLE_CHANGED, dst.). Append-only.
CREATE OR ALTER PROCEDURE dbo.sp_tulis_audit_log
    @admin_username NVARCHAR(50),
    @action_type    NVARCHAR(50),
    @ip_address     NVARCHAR(45),
    @admin_id       UNIQUEIDENTIFIER = NULL,
    @resource_type  NVARCHAR(50)     = NULL,
    @resource_id    UNIQUEIDENTIFIER = NULL,
    @new_values     NVARCHAR(MAX)    = NULL,
    @user_agent     NVARCHAR(500)    = NULL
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
    VALUES (
        @admin_id,
        COALESCE(@admin_username, N'unknown'),
        @action_type,
        @resource_type,
        @resource_id,
        NULL,
        @new_json,
        COALESCE(@ip_address, N'unknown'),
        @user_agent
    );
END;
GO
