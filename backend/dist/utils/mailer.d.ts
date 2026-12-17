export interface MailMessage {
    to: string[];
    subject: string;
    html: string;
    text: string;
}
/** Email hanya bisa dikirim bila SMTP, pengirim, dan minimal satu penerima pemilik sudah diatur. */
export declare function isMailConfigured(): boolean;
export declare function sendMail(message: MailMessage): Promise<void>;
/** s***o@gmail.com: cukup untuk memastikan tujuan tanpa membuka alamat lengkap ke semua pengguna. */
export declare function maskEmail(email: string): string;
export declare function escapeHtml(input: string): string;
//# sourceMappingURL=mailer.d.ts.map