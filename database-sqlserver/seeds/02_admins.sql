-- Seed akun awal (HANYA UNTUK DEVELOPMENT / DEMO).
-- Password awal semua akun: SekarMelati#2026 (bcrypt cost 12). GANTI sebelum production.
-- Pemilik = Sukamto, Admin = Emy (FSD 1.1), Kasir = Kasir.
INSERT INTO dbo.admins (username, password_hash, full_name, role)
SELECT src.username, src.password_hash, src.full_name, src.role
FROM (
    VALUES
        (N'sukamto', N'$2b$12$s1BQEHcYrG5MtpzLFRfXreTY7n3n3SvTNMbdWw3EVjV2a7muyLa/2', N'Sukamto', N'Pemilik'),
        (N'emy',     N'$2b$12$grqvW1Xx9/CVXAyQ7VBsdeOEQYXVebRESrVvUQEIL87.ji5kj0nE.', N'Emy',     N'Admin'),
        (N'kasir',   N'$2b$12$grqvW1Xx9/CVXAyQ7VBsdeOEQYXVebRESrVvUQEIL87.ji5kj0nE.', N'Kasir',   N'Kasir')
) AS src (username, password_hash, full_name, role)
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.admins a WHERE a.username = src.username
);
GO
