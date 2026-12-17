-- TSD 6.2: audit_logs append-only. User aplikasi hanya boleh INSERT dan SELECT pada audit_logs.
-- Ganti @app_user sesuai database user yang dipakai aplikasi, lalu jalankan.
DECLARE @app_user SYSNAME = N'sekar_app';

IF DATABASE_PRINCIPAL_ID(@app_user) IS NULL
BEGIN
    PRINT N'Database user ' + @app_user + N' tidak ditemukan; permission tidak diubah.';
END
ELSE
BEGIN
    DECLARE @sql NVARCHAR(MAX) =
        N'GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::dbo TO ' + QUOTENAME(@app_user) + N'; ' +
        N'GRANT EXECUTE ON SCHEMA::dbo TO ' + QUOTENAME(@app_user) + N'; ' +
        N'DENY UPDATE, DELETE ON dbo.audit_logs TO ' + QUOTENAME(@app_user) + N';';
    EXEC sp_executesql @sql;
    PRINT N'Permission untuk ' + @app_user + N' berhasil diterapkan (audit_logs append-only).';
END;
GO
