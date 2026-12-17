import { z } from 'zod';
export declare const JENIS_TINDAKAN: readonly ['Tambah', 'Edit', 'Hapus', 'Login', 'Logout', 'AksesDitolak'];
export type JenisTindakan = (typeof JENIS_TINDAKAN)[number];
export declare const listAuditLogsQuery: z.ZodObject<{
    page: z.ZodDefault<z.ZodNumber>;
    per_page: z.ZodDefault<z.ZodNumber>;
    rentang_tanggal: z.ZodEffects<z.ZodEffects<z.ZodOptional<z.ZodString>, string | undefined, unknown>, {
        awal?: string;
        akhir?: string;
    }, unknown>;
    nama_pengguna: z.ZodEffects<z.ZodOptional<z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>>, string | undefined, unknown>;
    jenis_tindakan: z.ZodEffects<z.ZodOptional<z.ZodEnum<["Tambah", "Edit", "Hapus", "Login", "Logout", "AksesDitolak"]>>, "AksesDitolak" | "Edit" | "Hapus" | "Login" | "Logout" | "Tambah" | undefined, unknown>;
}, "strip", z.ZodTypeAny, {
    page: number;
    per_page: number;
    rentang_tanggal: {
        awal?: string;
        akhir?: string;
    };
    nama_pengguna?: string | undefined;
    jenis_tindakan?: "AksesDitolak" | "Edit" | "Hapus" | "Login" | "Logout" | "Tambah" | undefined;
}, {
    page?: number | undefined;
    per_page?: number | undefined;
    rentang_tanggal?: unknown;
    nama_pengguna?: unknown;
    jenis_tindakan?: unknown;
}>;
export type ListAuditLogsQuery = z.infer<typeof listAuditLogsQuery>;
//# sourceMappingURL=audit.schema.d.ts.map