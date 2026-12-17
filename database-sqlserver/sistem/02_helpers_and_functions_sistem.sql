USE SekarMelati_Sistem;
GO

-- Mengambil nilai pengaturan sistem sebagai NVARCHAR
CREATE OR ALTER FUNCTION dbo.fn_get_setting(
    @kode    NVARCHAR(100),
    @default NVARCHAR(500) = NULL
)
RETURNS NVARCHAR(500)
AS
BEGIN
    DECLARE @val NVARCHAR(500);
    SELECT @val = nilai FROM dbo.pengaturan_sistem WHERE kode_pengaturan = @kode;
    RETURN COALESCE(@val, @default);
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_get_setting_int(
    @kode    NVARCHAR(100),
    @default INT = 0
)
RETURNS INT
AS
BEGIN
    DECLARE @val NVARCHAR(500);
    SELECT @val = nilai FROM dbo.pengaturan_sistem WHERE kode_pengaturan = @kode;
    RETURN COALESCE(TRY_CAST(@val AS INT), @default);
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_get_setting_decimal(
    @kode    NVARCHAR(100),
    @default DECIMAL(18, 2) = 0
)
RETURNS DECIMAL(18, 2)
AS
BEGIN
    DECLARE @val NVARCHAR(500);
    SELECT @val = nilai FROM dbo.pengaturan_sistem WHERE kode_pengaturan = @kode;
    RETURN COALESCE(TRY_CAST(@val AS DECIMAL(18, 2)), @default);
END;
GO

-- Tanggal "hari ini" sesuai offset zona waktu dari pengaturan_sistem (default WIB = +7)
CREATE OR ALTER FUNCTION dbo.fn_hari_ini()
RETURNS DATE
AS
BEGIN
    DECLARE @offset INT = dbo.fn_get_setting_int(N'ZONA_WAKTU_OFFSET_JAM', 7);
    RETURN CAST(DATEADD(HOUR, @offset, SYSUTCDATETIME()) AS DATE);
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_is_json_container(@text NVARCHAR(MAX))
RETURNS BIT
AS
BEGIN
    IF @text IS NULL RETURN 0;
    DECLARE @trimmed NVARCHAR(MAX) = LTRIM(@text);
    IF LEFT(@trimmed, 1) NOT IN (N'{', N'[') RETURN 0;
    IF ISJSON(@text) = 1 RETURN 1;
    RETURN 0;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_set_audit_ctx
    @admin_id       UNIQUEIDENTIFIER = NULL,
    @admin_username NVARCHAR(50)     = NULL,
    @ip_address     NVARCHAR(45)     = NULL,
    @user_agent     NVARCHAR(500)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC sp_set_session_context @key = N'admin_id',       @value = @admin_id,       @read_only = 0;
    EXEC sp_set_session_context @key = N'admin_username', @value = @admin_username, @read_only = 0;
    EXEC sp_set_session_context @key = N'ip_address',     @value = @ip_address,     @read_only = 0;
    EXEC sp_set_session_context @key = N'user_agent',     @value = @user_agent,     @read_only = 0;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_ctx(@key NVARCHAR(128))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    RETURN NULLIF(CAST(SESSION_CONTEXT(@key) AS NVARCHAR(MAX)), N'');
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_ctx_uuid(@key NVARCHAR(128))
RETURNS UNIQUEIDENTIFIER
AS
BEGIN
    RETURN TRY_CAST(SESSION_CONTEXT(@key) AS UNIQUEIDENTIFIER);
END;
GO
