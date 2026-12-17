import { z } from 'zod';
/** POST /auth/login (TSD 3.3a): username wajib, password wajib min 8. */
export declare const loginBody: z.ZodObject<{
    username: z.ZodString;
    password: z.ZodString;
}, "strip", z.ZodTypeAny, {
    username: string;
    password: string;
}, {
    username: string;
    password: string;
}>;
export type LoginBody = z.infer<typeof loginBody>;
export declare const forgotPasswordBody: z.ZodObject<{
    email: z.ZodString;
    username: z.ZodEffects<z.ZodOptional<z.ZodString>, string | undefined, unknown>;
}, "strip", z.ZodTypeAny, {
    email: string;
    username?: string | undefined;
}, {
    email: string;
    username?: unknown;
}>;
export type ForgotPasswordBody = z.infer<typeof forgotPasswordBody>;
export declare const resetPasswordBody: z.ZodObject<{
    username: z.ZodString;
    code: z.ZodString;
    new_password: z.ZodString;
}, "strip", z.ZodTypeAny, {
    username: string;
    code: string;
    new_password: string;
}, {
    username: string;
    code: string;
    new_password: string;
}>;
export type ResetPasswordBody = z.infer<typeof resetPasswordBody>;
//# sourceMappingURL=auth.schema.d.ts.map