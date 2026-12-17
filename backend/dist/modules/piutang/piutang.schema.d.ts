import { z } from 'zod';
export declare const listPiutangQuery: z.ZodObject<{
    page: z.ZodDefault<z.ZodNumber>;
    per_page: z.ZodDefault<z.ZodNumber>;
    search: z.ZodEffects<z.ZodOptional<z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>>, string | undefined, unknown>;
    sort: z.ZodEffects<z.ZodDefault<z.ZodEnum<["sisa_terbesar", "tenggat_terdekat"]>>, "sisa_terbesar" | "tenggat_terdekat", unknown>;
}, "strip", z.ZodTypeAny, {
    page: number;
    per_page: number;
    search?: string | undefined;
    sort: "sisa_terbesar" | "tenggat_terdekat";
}, {
    page?: number | undefined;
    per_page?: number | undefined;
    search?: unknown;
    sort?: unknown;
}>;
export type ListPiutangQuery = z.infer<typeof listPiutangQuery>;
//# sourceMappingURL=piutang.schema.d.ts.map