-- Seed 30 akun demo (admindemo1 - admindemo30) dengan role 'Admin'.
-- Password semua akun: SekarMelati#2026 (bcrypt cost 12).
;WITH nums AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM nums WHERE n < 30
)
INSERT INTO dbo.admins (username, password_hash, full_name, role)
SELECT
    N'admindemo' + CAST(n AS NVARCHAR(10)),
    N'$2b$12$grqvW1Xx9/CVXAyQ7VBsdeOEQYXVebRESrVvUQEIL87.ji5kj0nE.',
    N'Admin Demo ' + CAST(n AS NVARCHAR(10)),
    N'Admin'
FROM nums
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.admins a WHERE a.username = N'admindemo' + CAST(nums.n AS NVARCHAR(10))
);
GO
