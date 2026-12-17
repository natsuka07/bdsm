import { createHash, randomInt } from 'node:crypto';
import { p, runProc, runQuery, runTransaction } from '../../config/database';
import { env } from '../../config/env';
import { AppError, ERRORS } from '../../constants/error-codes';
import type { Role } from '../../constants/roles';
import { signToken } from '../../utils/jwt';
import { logger } from '../../utils/logger';
import { escapeHtml, isMailConfigured, maskEmail, sendMail } from '../../utils/mailer';
import { compareAgainstDummy, comparePassword, hashPassword } from '../../utils/password';
import type { AuthUser } from '../../types/express';
import { tulisAuditLog } from '../audit-log/audit.service';
import type { ForgotPasswordBody, ResetPasswordBody } from './auth.schema';
import { clearActiveSession, ensureActiveJtiColumn, setActiveSession } from './session-store';

interface LoginRow {
  admin_id: string;
  username: string;
  password_hash: string;
  full_name: string;
  role: Role;
  is_active: boolean;
  is_locked: number;
}

const LOCK_CHECK_SQL = `CASE WHEN locked_until IS NOT NULL AND locked_until > SYSUTCDATETIME() THEN 1 ELSE 0 END`;
const RESET_OTP_TTL_MINUTES = 15;
let resetTableEnsured = false;

async function ensurePasswordResetTable(): Promise<void> {
  if (resetTableEnsured) return;
  await runQuery(`
    IF OBJECT_ID(N'dbo.password_reset_tokens', N'U') IS NULL
    BEGIN
      CREATE TABLE dbo.password_reset_tokens (
        token_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT df_password_reset_tokens_id DEFAULT NEWID() CONSTRAINT pk_password_reset_tokens PRIMARY KEY,
        admin_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT fk_password_reset_tokens_admin REFERENCES dbo.admins(admin_id) ON DELETE CASCADE,
        token_hash NVARCHAR(128)    NOT NULL,
        expires_at DATETIME2        NOT NULL,
        used_at    DATETIME2        NULL,
        created_at DATETIME2        NOT NULL CONSTRAINT df_password_reset_tokens_created_at DEFAULT SYSUTCDATETIME()
      );
    END;
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_password_reset_tokens_admin_id' AND object_id = OBJECT_ID(N'dbo.password_reset_tokens'))
      CREATE INDEX ix_password_reset_tokens_admin_id ON dbo.password_reset_tokens(admin_id);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_password_reset_tokens_expires_at' AND object_id = OBJECT_ID(N'dbo.password_reset_tokens'))
      CREATE INDEX ix_password_reset_tokens_expires_at ON dbo.password_reset_tokens(expires_at);
  `);
  resetTableEnsured = true;
}

function hashResetCode(code: string): string {
  return createHash('sha256').update(code).digest('hex');
}

export interface LoginResult {
  token: string;
  expires_in: number;
  admin: { id: string; full_name: string; username: string; role: Role };
}

async function isLocked(adminId: string): Promise<boolean> {
  const r = await runQuery<{ is_locked: number }>(
    `SELECT ${LOCK_CHECK_SQL} AS is_locked FROM dbo.admins WHERE admin_id = @admin_id`,
    [p.uuid('admin_id', adminId)],
  );
  return r.recordset[0]?.is_locked === 1;
}

/**
 * FSD-2.1 Login.
 * - Verifikasi bcrypt dilakukan di sini; penghitung gagal & lockout 15 menit (3x gagal)
 *   dikelola sp_catat_percobaan_login. Trigger trg_audit_login mencatat hasilnya ke audit log.
 * - Akun yang masih terkunci ditolak SEBELUM memanggil SP agar masa kunci tidak diperpanjang.
 * - Pesan gagal selalu generik (ERR-AUTH-02), tidak membedakan username salah / password salah / akun nonaktif.
 */
export class AuthService {
  async login(username: string, password: string, ip: string, userAgent: string | null = null): Promise<LoginResult> {
    const found = await runQuery<LoginRow>(
      `SELECT admin_id, username, password_hash, full_name, role, is_active, ${LOCK_CHECK_SQL} AS is_locked
         FROM dbo.admins
        WHERE username = @username`,
      [p.varchar('username', username, 50)],
    );
    const admin = found.recordset[0];

    if (!admin) {
      // Username tidak dikenal: tidak ada baris admins untuk di-UPDATE, jadi dicatat langsung.
      await compareAgainstDummy(password);
      await tulisAuditLog({
        adminId: null,
        adminUsername: username,
        actionType: 'LOGIN_FAILED',
        resourceType: 'Autentikasi',
        newValues: { reason: 'username_tidak_dikenal' },
        ipAddress: ip,
        userAgent,
      });
      throw new AppError(ERRORS.AUTH_INVALID);
    }

    if (admin.is_locked === 1) {
      await tulisAuditLog({
        adminId: admin.admin_id,
        adminUsername: admin.username,
        actionType: 'LOGIN_FAILED',
        resourceType: 'Autentikasi',
        newValues: { reason: 'akun_terkunci' },
        ipAddress: ip,
        userAgent,
      });
      throw new AppError(ERRORS.LOCKED);
    }

    const passwordMatches = await comparePassword(password, admin.password_hash);

    if (!passwordMatches || !admin.is_active) {
      if (admin.is_active) {
        await runProc('sp_catat_percobaan_login', [
          p.varchar('username', admin.username, 50),
          p.bit('success', false),
          p.varchar('ip_address', ip, 45),
          p.varchar('user_agent', userAgent, 500),
        ]);
        if (await isLocked(admin.admin_id)) throw new AppError(ERRORS.LOCKED);
      } else {
        await tulisAuditLog({
          adminId: admin.admin_id,
          adminUsername: admin.username,
          actionType: 'LOGIN_FAILED',
          resourceType: 'Autentikasi',
          newValues: { reason: 'akun_nonaktif' },
          ipAddress: ip,
          userAgent,
        });
      }
      throw new AppError(ERRORS.AUTH_INVALID);
    }

    await runProc('sp_catat_percobaan_login', [
      p.varchar('username', admin.username, 50),
      p.bit('success', true),
      p.varchar('ip_address', ip, 45),
      p.varchar('user_agent', userAgent, 500),
    ]);

    const { token, jti, expiresIn } = signToken({ adminId: admin.admin_id, role: admin.role, username: admin.username });
    await setActiveSession(admin.admin_id, jti);
    return {
      token,
      expires_in: expiresIn,
      admin: { id: admin.admin_id, full_name: admin.full_name, username: admin.username, role: admin.role },
    };
  }

  /**
   * Logout: jti token dicatat ke revoked_tokens (dicek authenticate sampai token kedaluwarsa)
   * dan LOGOUT ditulis ke audit log. Token yang sudah lewat masa berlakunya dibersihkan sekalian.
   */
  async logout(user: AuthUser, ip: string, userAgent: string | null = null): Promise<void> {
    // Logout ganda bersamaan: abaikan duplikat jti.
    await runQuery(
      `IF NOT EXISTS (SELECT 1 FROM dbo.revoked_tokens WHERE jti = @jti)
         INSERT INTO dbo.revoked_tokens (jti, admin_id, expires_at)
         VALUES (@jti, @admin_id, @expires_at)`,
      [
        p.varchar('jti', user.jti, 64),
        p.uuid('admin_id', user.adminId),
        p.timestamptz('expires_at', new Date(user.exp * 1000)),
      ],
    );
    await runQuery('DELETE FROM dbo.revoked_tokens WHERE expires_at < SYSUTCDATETIME()');

    await clearActiveSession(user.adminId, user.jti);

    await tulisAuditLog({
      adminId: user.adminId,
      adminUsername: user.username,
      actionType: 'LOGOUT',
      resourceType: 'Autentikasi',
      ipAddress: ip,
      userAgent,
    });
  }

  /**
   * Lupa password: hanya menggunakan email pemilik (OWNER_EMAIL di konfigurasi).
   * Mengirim kode OTP 6 digit ke OWNER_EMAIL untuk mereset password akun target (atau Pemilik jika username dikosongkan).
   */
  async forgotPassword(
    body: ForgotPasswordBody,
    ip: string,
    userAgent: string | null = null,
  ): Promise<{ username: string; masked_email: string; expires_in_minutes: number }> {
    if (!isMailConfigured()) {
      throw new AppError(ERRORS.MAIL_NOT_CONFIGURED);
    }

    const inputEmail = body.email.trim().toLowerCase();
    const isOwnerEmail = env.OWNER_EMAIL.some((e) => e.toLowerCase() === inputEmail);
    if (!isOwnerEmail) {
      await tulisAuditLog({
        adminId: null,
        adminUsername: body.username ?? 'unknown',
        actionType: 'PASSWORD_RESET_FAILED',
        resourceType: 'Autentikasi',
        newValues: { reason: 'email_bukan_pemilik' },
        ipAddress: ip,
        userAgent,
      });
      throw new AppError(ERRORS.AUTH_RESET_EMAIL_INVALID);
    }

    const adminRes = body.username
      ? await runQuery<{ admin_id: string; username: string; full_name: string; role: Role; is_active: boolean }>(
          `SELECT admin_id, username, full_name, role, is_active
             FROM dbo.admins
            WHERE username = @username`,
          [p.varchar('username', body.username, 50)],
        )
      : await runQuery<{ admin_id: string; username: string; full_name: string; role: Role; is_active: boolean }>(
          `SELECT TOP (1) admin_id, username, full_name, role, is_active
             FROM dbo.admins
            WHERE role = N'Pemilik' AND is_active = 1
            ORDER BY created_at ASC`,
        );

    const admin = adminRes.recordset[0];
    if (!admin || !admin.is_active) {
      throw new AppError(ERRORS.NOT_FOUND_ADMIN, 'Akun admin aktif tidak ditemukan.');
    }

    await ensurePasswordResetTable();

    const recentRes = await runQuery<{ ada: number }>(
      `SELECT TOP (1) 1 AS ada
         FROM dbo.password_reset_tokens
        WHERE admin_id = @admin_id
          AND created_at > DATEADD(SECOND, -60, SYSUTCDATETIME())`,
      [p.uuid('admin_id', admin.admin_id)],
    );
    if (recentRes.recordset.length > 0) {
      throw new AppError(ERRORS.AUTH_RESET_COOLDOWN);
    }

    const code = String(randomInt(100000, 1000000));
    const tokenHash = hashResetCode(code);

    await runTransaction(undefined, async (tx) => {
      await tx.query(
        `UPDATE dbo.password_reset_tokens
            SET used_at = SYSUTCDATETIME()
          WHERE admin_id = @admin_id AND used_at IS NULL`,
        [p.uuid('admin_id', admin.admin_id)],
      );
      await tx.query(
        `INSERT INTO dbo.password_reset_tokens (admin_id, token_hash, expires_at)
         VALUES (@admin_id, @token_hash, DATEADD(MINUTE, 15, SYSUTCDATETIME()))`,
        [p.uuid('admin_id', admin.admin_id), p.varchar('token_hash', tokenHash, 128)],
      );
    });

    const subject = `[Sekar Melati] Kode Reset Password - ${admin.username}`;
    const text = [
      'Permintaan Reset Password - CV Sekar Melati',
      '',
      `Akun target : ${admin.full_name} (${admin.username} - ${admin.role})`,
      `Kode reset  : ${code}`,
      `Masa berlaku: ${RESET_OTP_TTL_MINUTES} menit`,
      '',
      'Masukkan kode di atas pada halaman Reset Password untuk membuat password baru.',
      'Jika Anda tidak meminta reset password, abaikan email ini.',
    ].join('\n');

    const html = [
      '<div style="font-family:Arial,sans-serif;max-width:520px;margin:0 auto;padding:20px;border:1px solid #e2e8f0;border-radius:8px;">',
      '<h2 style="margin:0 0 8px;color:#0f766e;">Reset Password - CV Sekar Melati</h2>',
      '<p style="color:#475569;margin:0 0 16px;">Berikut kode verifikasi untuk mereset password akun:</p>',
      `<p style="margin:0 0 8px;"><strong>Akun:</strong> ${escapeHtml(admin.full_name)} (${escapeHtml(admin.username)} - ${escapeHtml(admin.role)})</p>`,
      `<div style="background:#f1f5f9;padding:14px;border-radius:6px;text-align:center;font-size:28px;font-weight:700;letter-spacing:6px;color:#0f172a;margin:16px 0;">${escapeHtml(code)}</div>`,
      `<p style="color:#475569;font-size:13px;margin:0;">Kode ini berlaku selama <strong>${RESET_OTP_TTL_MINUTES} menit</strong> dan hanya dapat digunakan satu kali.</p>`,
      '<p style="color:#94a3b8;font-size:12px;margin:16px 0 0;">Jika Anda tidak meminta reset password, abaikan email ini.</p>',
      '</div>',
    ].join('');

    try {
      await sendMail({
        to: env.OWNER_EMAIL,
        subject,
        text,
        html,
      });
    } catch (err) {
      logger.error('Gagal mengirim email reset password', err, { username: admin.username });
      throw new AppError(ERRORS.MAIL_SEND_FAILED, undefined, { cause: err });
    }

    const maskedEmails = env.OWNER_EMAIL.map(maskEmail);
    await tulisAuditLog({
      adminId: admin.admin_id,
      adminUsername: admin.username,
      actionType: 'PASSWORD_RESET_REQUESTED',
      resourceType: 'Autentikasi',
      resourceId: admin.admin_id,
      newValues: { username: admin.username, sent_to: maskedEmails },
      ipAddress: ip,
      userAgent,
    });

    return {
      username: admin.username,
      masked_email: maskedEmails.join(', '),
      expires_in_minutes: RESET_OTP_TTL_MINUTES,
    };
  }

  /**
   * Verifikasi kode OTP reset password dan perbarui password admin.
   * Sekaligus membuka kunci akun (jika terkunci) dan memutus sesi aktif lama.
   */
  async resetPassword(
    body: ResetPasswordBody,
    ip: string,
    userAgent: string | null = null,
  ): Promise<void> {
    await ensurePasswordResetTable();

    const adminRes = await runQuery<{ admin_id: string; username: string; is_active: boolean }>(
      `SELECT admin_id, username, is_active
         FROM dbo.admins
        WHERE username = @username`,
      [p.varchar('username', body.username, 50)],
    );
    const admin = adminRes.recordset[0];
    if (!admin || !admin.is_active) {
      throw new AppError(ERRORS.AUTH_RESET_TOKEN_INVALID);
    }

    const tokenHash = hashResetCode(body.code.trim());
    const tokenRes = await runQuery<{ token_id: string }>(
      `SELECT TOP (1) token_id
         FROM dbo.password_reset_tokens
        WHERE admin_id = @admin_id
          AND token_hash = @token_hash
          AND used_at IS NULL
          AND expires_at > SYSUTCDATETIME()
        ORDER BY created_at DESC`,
      [p.uuid('admin_id', admin.admin_id), p.varchar('token_hash', tokenHash, 128)],
    );
    const tokenRow = tokenRes.recordset[0];
    if (!tokenRow) {
      await tulisAuditLog({
        adminId: admin.admin_id,
        adminUsername: admin.username,
        actionType: 'PASSWORD_RESET_FAILED',
        resourceType: 'Autentikasi',
        resourceId: admin.admin_id,
        newValues: { reason: 'kode_tidak_valid_atau_kedaluwarsa' },
        ipAddress: ip,
        userAgent,
      });
      throw new AppError(ERRORS.AUTH_RESET_TOKEN_INVALID);
    }

    const passwordHash = await hashPassword(body.new_password);
    const hasActiveJti = await ensureActiveJtiColumn();

    await runTransaction(undefined, async (tx) => {
      await tx.query(
        `UPDATE dbo.password_reset_tokens SET used_at = SYSUTCDATETIME() WHERE token_id = @token_id`,
        [p.uuid('token_id', tokenRow.token_id)],
      );
      await tx.query(
        hasActiveJti
          ? `UPDATE dbo.admins
                SET password_hash = @password_hash,
                    failed_login_count = 0,
                    locked_until = NULL,
                    active_jti = NULL
              WHERE admin_id = @admin_id`
          : `UPDATE dbo.admins
                SET password_hash = @password_hash,
                    failed_login_count = 0,
                    locked_until = NULL
              WHERE admin_id = @admin_id`,
        [p.varchar('password_hash', passwordHash, 255), p.uuid('admin_id', admin.admin_id)],
      );
    });

    await tulisAuditLog({
      adminId: admin.admin_id,
      adminUsername: admin.username,
      actionType: 'PASSWORD_RESET_COMPLETED',
      resourceType: 'Autentikasi',
      resourceId: admin.admin_id,
      newValues: { username: admin.username },
      ipAddress: ip,
      userAgent,
    });
  }
}

const authService = new AuthService();
export const login = authService.login.bind(authService);
export const logout = authService.logout.bind(authService);
export const forgotPassword = authService.forgotPassword.bind(authService);
export const resetPassword = authService.resetPassword.bind(authService);
