import { z } from 'zod';
export declare const adminIdParams: z.ZodObject<{
    id: z.ZodString;
}, "strip", z.ZodTypeAny, {
    id: string;
}, {
    id: string;
}>;
export declare const listAdminsQuery: z.ZodObject<{
    page: z.ZodDefault<z.ZodNumber>;
    per_page: z.ZodDefault<z.ZodNumber>;
}, "strip", z.ZodTypeAny, {
    page: number;
    per_page: number;
}, {
    page?: number | undefined;
    per_page?: number | undefined;
}>;
export declare const createAdminBody: z.ZodObject<{
    username: z.ZodString;
    password: z.ZodEffects<z.ZodString, string, string>;
    full_name: z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>;
    role: z.ZodEnum<["Pemilik", "Admin", "Kasir"]>;
}, "strip", z.ZodTypeAny, {
    username: string;
    password: string;
    full_name: string;
    role: "Admin" | "Kasir" | "Pemilik";
}, {
    username: string;
    password: string;
    full_name: string;
    role: "Admin" | "Kasir" | "Pemilik";
}>;
export declare const updateRoleBody: z.ZodObject<{
    role: z.ZodEnum<["Pemilik", "Admin", "Kasir"]>;
}, "strip", z.ZodTypeAny, {
    role: "Admin" | "Kasir" | "Pemilik";
}, {
    role: "Admin" | "Kasir" | "Pemilik";
}>;
export type CreateAdminBody = z.infer<typeof createAdminBody>;
export type UpdateRoleBody = z.infer<typeof updateRoleBody>;
export type ListAdminsQuery = z.infer<typeof listAdminsQuery>;
//# sourceMappingURL=admin.schema.d.ts.map