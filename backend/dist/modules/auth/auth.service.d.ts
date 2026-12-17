import type { Role } from '../../constants/roles';
import type { AuthUser } from '../../types/express';
import type { ForgotPasswordBody, ResetPasswordBody } from './auth.schema';
export interface LoginResult {
    token: string;
    expires_in: number;
    admin: {
        id: string;
        full_name: string;
        username: string;
        role: Role;
    };
}
/**
 * FSD-2.1 Login.
 * - Verifikasi bcrypt dilakukan di sini; penghitung gagal & lockout 15 menit (3x gagal)
 *   dikelola sp_catat_percobaan_login. Trigger trg_audit_login mencatat hasilnya ke audit log.
 * - Akun yang masih terkunci ditolak SEBELUM memanggil SP agar masa kunci tidak diperpanjang.
 * - Pesan gagal selalu generik (ERR-AUTH-02), tidak membedakan username salah / password salah / akun nonaktif.
 */
export declare class AuthService {
    login(username: string, password: string, ip: string, userAgent?: string | null): Promise<LoginResult>;
    /**
     * Logout: jti token dicatat ke revoked_tokens (dicek authenticate sampai token kedaluwarsa)
     * dan LOGOUT ditulis ke audit log. Token yang sudah lewat masa berlakunya dibersihkan sekalian.
     */
    logout(user: AuthUser, ip: string, userAgent?: string | null): Promise<void>;
    /**
     * Lupa password: hanya menggunakan email pemilik (OWNER_EMAIL di konfigurasi).
     * Mengirim kode OTP 6 digit ke OWNER_EMAIL untuk mereset password akun target (atau Pemilik jika username dikosongkan).
     */
    forgotPassword(body: ForgotPasswordBody, ip: string, userAgent?: string | null): Promise<{
        username: string;
        masked_email: string;
        expires_in_minutes: number;
    }>;
    /**
     * Verifikasi kode OTP reset password dan perbarui password admin.
     * Sekaligus membuka kunci akun (jika terkunci) dan memutus sesi aktif lama.
     */
    resetPassword(body: ResetPasswordBody, ip: string, userAgent?: string | null): Promise<void>;
}
export declare const login: (username: string, password: string, ip: string, userAgent?: string | null) => Promise<LoginResult>;
export declare const logout: (user: AuthUser, ip: string, userAgent?: string | null) => Promise<void>;
export declare const forgotPassword: (body: ForgotPasswordBody, ip: string, userAgent?: string | null) => Promise<{
    username: string;
    masked_email: string;
    expires_in_minutes: number;
}>;
export declare const resetPassword: (body: ResetPasswordBody, ip: string, userAgent?: string | null) => Promise<void>;
//# sourceMappingURL=auth.service.d.ts.map