import { z } from 'zod';

/** POST /auth/login (TSD 3.3a): username wajib, password wajib min 8. */
export const loginBody = z.object({
  username: z
    .string({ required_error: 'Username wajib diisi', invalid_type_error: 'Username wajib diisi' })
    .trim()
    .min(1, 'Username wajib diisi')
    .max(50, 'Username maksimal 50 karakter'),
  password: z
    .string({ required_error: 'Password wajib diisi', invalid_type_error: 'Password wajib diisi' })
    .min(8, 'Password minimal 8 karakter')
    .max(128, 'Password terlalu panjang'),
});

export type LoginBody = z.infer<typeof loginBody>;

export const forgotPasswordBody = z.object({
  email: z
    .string({ required_error: 'Email pemilik wajib diisi', invalid_type_error: 'Email pemilik wajib diisi' })
    .trim()
    .min(1, 'Email pemilik wajib diisi')
    .max(254, 'Email terlalu panjang')
    .email('Format email tidak valid'),
  username: z.preprocess(
    (v) => (typeof v === 'string' && v.trim() === '' ? undefined : v),
    z.string().trim().max(50, 'Username maksimal 50 karakter').optional(),
  ),
});

export type ForgotPasswordBody = z.infer<typeof forgotPasswordBody>;

export const resetPasswordBody = z.object({
  username: z
    .string({ required_error: 'Username wajib diisi', invalid_type_error: 'Username wajib diisi' })
    .trim()
    .min(1, 'Username wajib diisi')
    .max(50, 'Username maksimal 50 karakter'),
  code: z
    .string({ required_error: 'Kode reset wajib diisi', invalid_type_error: 'Kode reset wajib diisi' })
    .trim()
    .regex(/^\d{6}$/, 'Kode reset harus berupa 6 digit angka'),
  new_password: z
    .string({ required_error: 'Password baru wajib diisi', invalid_type_error: 'Password baru wajib diisi' })
    .min(8, 'Password baru minimal 8 karakter')
    .max(128, 'Password terlalu panjang'),
});

export type ResetPasswordBody = z.infer<typeof resetPasswordBody>;
