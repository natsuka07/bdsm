"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.resetPasswordBody = exports.forgotPasswordBody = exports.loginBody = void 0;
const zod_1 = require("zod");
/** POST /auth/login (TSD 3.3a): username wajib, password wajib min 8. */
exports.loginBody = zod_1.z.object({
    username: zod_1.z
        .string({ required_error: 'Username wajib diisi', invalid_type_error: 'Username wajib diisi' })
        .trim()
        .min(1, 'Username wajib diisi')
        .max(50, 'Username maksimal 50 karakter'),
    password: zod_1.z
        .string({ required_error: 'Password wajib diisi', invalid_type_error: 'Password wajib diisi' })
        .min(8, 'Password minimal 8 karakter')
        .max(128, 'Password terlalu panjang'),
});
exports.forgotPasswordBody = zod_1.z.object({
    email: zod_1.z
        .string({ required_error: 'Email pemilik wajib diisi', invalid_type_error: 'Email pemilik wajib diisi' })
        .trim()
        .min(1, 'Email pemilik wajib diisi')
        .max(254, 'Email terlalu panjang')
        .email('Format email tidak valid'),
    username: zod_1.z.preprocess((v) => (typeof v === 'string' && v.trim() === '' ? undefined : v), zod_1.z.string().trim().max(50, 'Username maksimal 50 karakter').optional()),
});
exports.resetPasswordBody = zod_1.z.object({
    username: zod_1.z
        .string({ required_error: 'Username wajib diisi', invalid_type_error: 'Username wajib diisi' })
        .trim()
        .min(1, 'Username wajib diisi')
        .max(50, 'Username maksimal 50 karakter'),
    code: zod_1.z
        .string({ required_error: 'Kode reset wajib diisi', invalid_type_error: 'Kode reset wajib diisi' })
        .trim()
        .regex(/^\d{6}$/, 'Kode reset harus berupa 6 digit angka'),
    new_password: zod_1.z
        .string({ required_error: 'Password baru wajib diisi', invalid_type_error: 'Password baru wajib diisi' })
        .min(8, 'Password baru minimal 8 karakter')
        .max(128, 'Password terlalu panjang'),
});
//# sourceMappingURL=auth.schema.js.map