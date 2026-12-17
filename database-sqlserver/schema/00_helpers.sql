-- Helper umum (dipakai default kolom, view, SP, dan trigger) - SQL Server 2016+.
-- Zona waktu bisnis = WIB (UTC+7); semua timestamp disimpan sebagai DATETIME2 (UTC).

-- Tanggal "hari ini" menurut WIB (UTC+7).
CREATE OR ALTER FUNCTION dbo.fn_hari_ini()
RETURNS DATE
AS
BEGIN
    RETURN CAST(DATEADD(HOUR, 7, SYSUTCDATETIME()) AS DATE);
END;
GO

-- True bila teks adalah JSON object / array yang valid.
CREATE OR ALTER FUNCTION dbo.fn_is_json_container(@text NVARCHAR(MAX))
RETURNS BIT
AS
BEGIN
    IF @text IS NULL
        RETURN 0;

    DECLARE @trimmed NVARCHAR(MAX) = LTRIM(@text);
    IF LEFT(@trimmed, 1) NOT IN (N'{', N'[')
        RETURN 0;

    IF ISJSON(@text) = 1
        RETURN 1;

    RETURN 0;
END;
GO

-- Menyimpan konteks audit ke SESSION_CONTEXT (berlaku pada koneksi/sesi aktif).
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

-- Membaca nilai UUID dari SESSION_CONTEXT; NULL bila kosong / bukan UUID valid.
CREATE OR ALTER FUNCTION dbo.fn_ctx_uuid(@key NVARCHAR(128))
RETURNS UNIQUEIDENTIFIER
AS
BEGIN
    RETURN TRY_CAST(SESSION_CONTEXT(@key) AS UNIQUEIDENTIFIER);
END;
GO
