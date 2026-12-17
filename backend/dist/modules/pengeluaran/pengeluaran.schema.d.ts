import { z } from 'zod';
export declare const pengeluaranIdParams: z.ZodObject<{
    id: z.ZodString;
}, "strip", z.ZodTypeAny, {
    id: string;
}, {
    id: string;
}>;
export declare const KATEGORI_PENGELUARAN: readonly ['Bahan Baku', 'Upah Jahit', 'Listrik', 'Lain-lain'];
export declare const listPengeluaranQuery: z.ZodObject<{
    page: z.ZodDefault<z.ZodNumber>;
    per_page: z.ZodDefault<z.ZodNumber>;
}, "strip", z.ZodTypeAny, {
    page: number;
    per_page: number;
}, {
    page?: number | undefined;
    per_page?: number | undefined;
}>;
export type ListPengeluaranQuery = z.infer<typeof listPengeluaranQuery>;
declare const pengeluaranItemSchema: z.ZodEffects<z.ZodObject<{
    kategori_pengeluaran: z.ZodEnum<["Bahan Baku", "Upah Jahit", "Listrik", "Lain-lain"]>;
    jumlah: z.ZodEffects<z.ZodNumber, number, number>;
    keterangan: z.ZodEffects<z.ZodOptional<z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>>, string | undefined, unknown>;
}, "strip", z.ZodTypeAny, {
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: string | undefined;
}, {
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: unknown;
}>, {
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: string | undefined;
}, {
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: unknown;
}>;
/** POST /pengeluaran (TSD 3.3k, FSD-2.4, BR-11 s.d. BR-13) - mendukung single maupun multi-item. */
export declare const createPengeluaranBody: z.ZodUnion<[z.ZodObject<{
    tanggal_pengeluaran: z.ZodEffects<z.ZodString, string, string>;
    items: z.ZodArray<z.ZodEffects<z.ZodObject<{
        kategori_pengeluaran: z.ZodEnum<["Bahan Baku", "Upah Jahit", "Listrik", "Lain-lain"]>;
        jumlah: z.ZodEffects<z.ZodNumber, number, number>;
        keterangan: z.ZodEffects<z.ZodOptional<z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>>, string | undefined, unknown>;
    }, "strip", z.ZodTypeAny, {
        kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
        jumlah: number;
        keterangan?: string | undefined;
    }, {
        kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
        jumlah: number;
        keterangan?: unknown;
    }>, {
        kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
        jumlah: number;
        keterangan?: string | undefined;
    }, {
        kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
        jumlah: number;
        keterangan?: unknown;
    }>, "many">;
}, "strip", z.ZodTypeAny, {
    tanggal_pengeluaran: string;
    items: {
        kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
        jumlah: number;
        keterangan?: string | undefined;
    }[];
}, {
    tanggal_pengeluaran: string;
    items: {
        kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
        jumlah: number;
        keterangan?: unknown;
    }[];
}>, z.ZodEffects<z.ZodObject<{
    tanggal_pengeluaran: z.ZodEffects<z.ZodString, string, string>;
    kategori_pengeluaran: z.ZodEnum<["Bahan Baku", "Upah Jahit", "Listrik", "Lain-lain"]>;
    jumlah: z.ZodEffects<z.ZodNumber, number, number>;
    keterangan: z.ZodEffects<z.ZodOptional<z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>>, string | undefined, unknown>;
}, "strip", z.ZodTypeAny, {
    tanggal_pengeluaran: string;
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: string | undefined;
}, {
    tanggal_pengeluaran: string;
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: unknown;
}>, {
    tanggal_pengeluaran: string;
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: string | undefined;
}, {
    tanggal_pengeluaran: string;
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: unknown;
}>]>;
export type CreatePengeluaranBody = z.infer<typeof createPengeluaranBody>;
export declare const updatePengeluaranBody: z.ZodEffects<z.ZodObject<{
    tanggal_pengeluaran: z.ZodEffects<z.ZodString, string, string>;
    kategori_pengeluaran: z.ZodEnum<["Bahan Baku", "Upah Jahit", "Listrik", "Lain-lain"]>;
    jumlah: z.ZodEffects<z.ZodNumber, number, number>;
    keterangan: z.ZodEffects<z.ZodOptional<z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>>, string | undefined, unknown>;
}, "strip", z.ZodTypeAny, {
    tanggal_pengeluaran: string;
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: string | undefined;
}, {
    tanggal_pengeluaran: string;
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: unknown;
}>, {
    tanggal_pengeluaran: string;
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: string | undefined;
}, {
    tanggal_pengeluaran: string;
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan?: unknown;
}>;
export type UpdatePengeluaranBody = z.infer<typeof updatePengeluaranBody>;
export type PengeluaranItemInput = z.infer<typeof pengeluaranItemSchema>;
export {};
//# sourceMappingURL=pengeluaran.schema.d.ts.map