import { z } from 'zod';
/** FSD-2.6 / BR-16: kata kunci, tanggal awal, tanggal akhir; awal tidak boleh melebihi akhir. */
export declare const listTransaksiQuery: z.ZodEffects<z.ZodObject<{
    page: z.ZodDefault<z.ZodNumber>;
    per_page: z.ZodDefault<z.ZodNumber>;
    keyword: z.ZodEffects<z.ZodOptional<z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>>, string | undefined, unknown>;
    tanggal_awal: z.ZodEffects<z.ZodOptional<z.ZodEffects<z.ZodString, string, string>>, string | undefined, unknown>;
    tanggal_akhir: z.ZodEffects<z.ZodOptional<z.ZodEffects<z.ZodString, string, string>>, string | undefined, unknown>;
}, "strip", z.ZodTypeAny, {
    page: number;
    per_page: number;
    keyword?: string | undefined;
    tanggal_awal?: string | undefined;
    tanggal_akhir?: string | undefined;
}, {
    page?: number | undefined;
    per_page?: number | undefined;
    keyword?: unknown;
    tanggal_awal?: unknown;
    tanggal_akhir?: unknown;
}>, {
    page: number;
    per_page: number;
    keyword?: string | undefined;
    tanggal_awal?: string | undefined;
    tanggal_akhir?: string | undefined;
}, {
    page?: number | undefined;
    per_page?: number | undefined;
    keyword?: unknown;
    tanggal_awal?: unknown;
    tanggal_akhir?: unknown;
}>;
export type ListTransaksiQuery = z.infer<typeof listTransaksiQuery>;
//# sourceMappingURL=transaksi.schema.d.ts.map