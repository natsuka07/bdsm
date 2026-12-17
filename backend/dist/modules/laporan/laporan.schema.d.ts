import { z } from 'zod';
export declare const LEVEL_UTANG: readonly ['Rendah', 'Sedang', 'Tinggi', 'Kritis'];
export type LevelUtang = (typeof LEVEL_UTANG)[number];
export declare const labaRugiQuery: z.ZodObject<{
    bulan: z.ZodNumber;
    tahun: z.ZodNumber;
}, "strip", z.ZodTypeAny, {
    bulan: number;
    tahun: number;
}, {
    bulan: number;
    tahun: number;
}>;
export type LabaRugiQuery = z.infer<typeof labaRugiQuery>;
export declare const levelUtangQuery: z.ZodObject<{
    page: z.ZodDefault<z.ZodNumber>;
    per_page: z.ZodDefault<z.ZodNumber>;
    level: z.ZodEffects<z.ZodOptional<z.ZodEnum<["Rendah", "Sedang", "Tinggi", "Kritis"]>>, "Kritis" | "Rendah" | "Sedang" | "Tinggi" | undefined, unknown>;
}, "strip", z.ZodTypeAny, {
    page: number;
    per_page: number;
    level?: "Kritis" | "Rendah" | "Sedang" | "Tinggi" | undefined;
}, {
    page?: number | undefined;
    per_page?: number | undefined;
    level?: unknown;
}>;
export type LevelUtangQuery = z.infer<typeof levelUtangQuery>;
export declare const exportParams: z.ZodObject<{
    jenis: z.ZodEnum<["laba-rugi", "level-utang"]>;
}, "strip", z.ZodTypeAny, {
    jenis: "laba-rugi" | "level-utang";
}, {
    jenis: "laba-rugi" | "level-utang";
}>;
/** bulan/tahun hanya wajib untuk laba-rugi; dicek di controller. level dipakai untuk level-utang. */
export declare const exportQuery: z.ZodObject<{
    bulan: z.ZodEffects<z.ZodOptional<z.ZodNumber>, number | undefined, unknown>;
    tahun: z.ZodEffects<z.ZodOptional<z.ZodNumber>, number | undefined, unknown>;
    level: z.ZodEffects<z.ZodOptional<z.ZodEnum<["Rendah", "Sedang", "Tinggi", "Kritis"]>>, "Kritis" | "Rendah" | "Sedang" | "Tinggi" | undefined, unknown>;
}, "strip", z.ZodTypeAny, {
    bulan?: number | undefined;
    tahun?: number | undefined;
    level?: "Kritis" | "Rendah" | "Sedang" | "Tinggi" | undefined;
}, {
    bulan?: unknown;
    tahun?: unknown;
    level?: unknown;
}>;
export type ExportQuery = z.infer<typeof exportQuery>;
//# sourceMappingURL=laporan.schema.d.ts.map