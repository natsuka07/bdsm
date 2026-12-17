"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.env = void 0;
require("dotenv/config");
const zod_1 = require("zod");
const booleanString = zod_1.z
    .enum(['true', 'false'])
    .transform((v) => v === 'true');
/** String kosong di .env (mis. SMTP_HOST=) dianggap tidak diisi. */
const emptyToUndefined = (v) => (typeof v === 'string' && v.trim() === '' ? undefined : v);
const optionalText = zod_1.z.preprocess(emptyToUndefined, zod_1.z.string().trim().optional());
/** default() dipasang SEBELUM transform agar nilai bawaannya ikut menjadi boolean. */
const flag = (fallback) => zod_1.z.preprocess(emptyToUndefined, zod_1.z.enum(['true', 'false']).default(fallback).transform((v) => v === 'true'));
/** Kosong -> default (z.coerce.number() mengubah '' menjadi 0, yang di sini berarti jam 0 / port 0). */
const intWithDefault = (min, max, fallback) => zod_1.z.preprocess(emptyToUndefined, zod_1.z.coerce.number().int().min(min).max(max).default(fallback));
const EMAIL_PATTERN = /^[^\s@,;<>"']+@[^\s@,;<>"']+\.[^\s@,;<>"']+$/;
/** Satu atau beberapa alamat dipisah koma. */
const emailList = zod_1.z.preprocess(emptyToUndefined, zod_1.z
    .string()
    .optional()
    .transform((v) => (v ? v.split(',').map((s) => s.trim()).filter(Boolean) : []))
    .refine((list) => list.every((e) => EMAIL_PATTERN.test(e)), 'Berisi alamat email yang tidak valid'));
const schema = zod_1.z.object({
    NODE_ENV: zod_1.z.enum(['development', 'test', 'production']).default('development'),
    PORT: zod_1.z.coerce.number().int().min(1).max(65535).default(3000),
    TRUST_PROXY: zod_1.z
        .string()
        .default('false')
        .transform((v) => {
        if (/^\d+$/.test(v))
            return Number(v);
        return v === 'true' ? 1 : false;
    }),
    CORS_ORIGIN: zod_1.z
        .string()
        .default('http://localhost:5173')
        .transform((v) => v.split(',').map((s) => s.trim()).filter(Boolean)),
    ENABLE_SWAGGER: booleanString.default('true'),
    // Koneksi SQL Server lokal: isi DATABASE_URL ATAU DB_HOST/DB_PORT/DB_INSTANCE/DB_NAME/DB_USER/DB_PASSWORD.
    DATABASE_URL: optionalText,
    DB_HOST: zod_1.z.string().default('localhost'),
    DB_PORT: intWithDefault(1, 65535, 1433),
    DB_INSTANCE: optionalText,
    DB_NAME: optionalText,
    DB_USER: optionalText,
    DB_PASSWORD: optionalText,
    DB_ENCRYPT: flag('false'), // false untuk SQL Server lokal tanpa TLS paksa
    DB_TRUST_SERVER_CERTIFICATE: flag('true'), // true untuk sertifikat self-signed di SQL Server lokal
    JWT_SECRET: zod_1.z.string().min(32, 'JWT_SECRET minimal 32 karakter'),
    JWT_EXPIRES_IN_SECONDS: zod_1.z.coerce.number().int().min(60).default(86400),
    // Notifikasi email piutang ke pemilik. Semua opsional: tanpa SMTP_HOST/MAIL_FROM/OWNER_EMAIL
    // fitur kirim email dinonaktifkan (endpoint membalas ERR-MAIL-01), aplikasi tetap berjalan.
    SMTP_HOST: optionalText,
    SMTP_PORT: intWithDefault(1, 65535, 587),
    SMTP_SECURE: flag('false'), // true = TLS langsung (port 465); false = STARTTLS bila server mendukung
    SMTP_USER: optionalText,
    SMTP_PASS: optionalText,
    MAIL_FROM: optionalText, // contoh: "Sekar Melati <no-reply@domain.com>"
    OWNER_EMAIL: emailList,
    PIUTANG_NOTIF_AUTO: flag('false'), // true = kirim otomatis sekali sehari
    PIUTANG_NOTIF_HOUR: intWithDefault(0, 23, 8), // jam WIB
    PIUTANG_NOTIF_DUE_SOON_DAYS: intWithDefault(0, 30, 3),
    BCRYPT_COST: zod_1.z.coerce.number().int().min(12, 'BCRYPT_COST minimal 12 (AC-05)').max(15).default(12),
}).superRefine((cfg, ctx) => {
    if (cfg.DATABASE_URL)
        return;
    for (const key of ['DB_NAME', 'DB_USER', 'DB_PASSWORD']) {
        if (!cfg[key])
            ctx.addIssue({ code: 'custom', path: [key], message: `${key} wajib diisi (atau isi DATABASE_URL)` });
    }
});
function loadEnv() {
    // Alias untuk nama variabel lama di .env.example agar konfigurasi lama tidak diam-diam diabaikan.
    const source = { ...process.env };
    source.JWT_EXPIRES_IN_SECONDS ??= source.JWT_EXPIRES_IN;
    const parsed = schema.safeParse(source);
    if (!parsed.success) {
        // Hanya nama variabel dan alasan yang dicetak, nilai tidak pernah ditampilkan.
        const lines = parsed.error.issues.map((i) => ` - ${i.path.join('.') || '(env)'}: ${i.message}`);
        console.error(`Konfigurasi environment tidak valid:\n${lines.join('\n')}\nPeriksa file .env (lihat .env.example).`);
        process.exit(1);
    }
    return parsed.data;
}
exports.env = loadEnv();
//# sourceMappingURL=env.js.map