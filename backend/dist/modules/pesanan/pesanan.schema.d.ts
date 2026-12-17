import { z } from 'zod';
/**
 * POST /pesanan (TSD 3.3e). Body memakai array `items` (1 atau lebih item berbeda
 * dalam satu pesanan) yang diteruskan ke sp_catat_pesanan_baru sebagai JSON.
 */
export declare const createPesananBody: z.ZodObject<{
    nama_customer: z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>;
    no_kontak: z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>;
    items: z.ZodArray<z.ZodObject<{
        rincian_pesanan: z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>;
        kuantitas: z.ZodEffects<z.ZodNumber, number, number>;
        harga_per_item: z.ZodEffects<z.ZodNumber, number, number>;
    }, "strip", z.ZodTypeAny, {
        rincian_pesanan: string;
        kuantitas: number;
        harga_per_item: number;
    }, {
        rincian_pesanan: string;
        kuantitas: number;
        harga_per_item: number;
    }>, "many">;
    dp: z.ZodDefault<z.ZodEffects<z.ZodNumber, number, number>>;
    tenggat: z.ZodEffects<z.ZodString, string, string>;
}, "strip", z.ZodTypeAny, {
    nama_customer: string;
    no_kontak: string;
    items: {
        rincian_pesanan: string;
        kuantitas: number;
        harga_per_item: number;
    }[];
    dp: number;
    tenggat: string;
}, {
    nama_customer: string;
    no_kontak: string;
    items: {
        rincian_pesanan: string;
        kuantitas: number;
        harga_per_item: number;
    }[];
    dp?: number | undefined;
    tenggat: string;
}>;
export type CreatePesananBody = z.infer<typeof createPesananBody>;
export declare const updatePesananBody: z.ZodObject<{
    nama_customer: z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>;
    no_kontak: z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>;
    items: z.ZodArray<z.ZodObject<{
        rincian_pesanan: z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>;
        kuantitas: z.ZodEffects<z.ZodNumber, number, number>;
        harga_per_item: z.ZodEffects<z.ZodNumber, number, number>;
    }, "strip", z.ZodTypeAny, {
        rincian_pesanan: string;
        kuantitas: number;
        harga_per_item: number;
    }, {
        rincian_pesanan: string;
        kuantitas: number;
        harga_per_item: number;
    }>, "many">;
    tenggat: z.ZodEffects<z.ZodString, string, string>;
}, "strip", z.ZodTypeAny, {
    nama_customer: string;
    no_kontak: string;
    items: {
        rincian_pesanan: string;
        kuantitas: number;
        harga_per_item: number;
    }[];
    tenggat: string;
}, {
    nama_customer: string;
    no_kontak: string;
    items: {
        rincian_pesanan: string;
        kuantitas: number;
        harga_per_item: number;
    }[];
    tenggat: string;
}>;
export type UpdatePesananBody = z.infer<typeof updatePesananBody>;
export declare const pesananIdParams: z.ZodObject<{
    id: z.ZodString;
}, "strip", z.ZodTypeAny, {
    id: string;
}, {
    id: string;
}>;
export declare const listPesananQuery: z.ZodObject<{
    page: z.ZodDefault<z.ZodNumber>;
    per_page: z.ZodDefault<z.ZodNumber>;
    search: z.ZodEffects<z.ZodOptional<z.ZodPipeline<z.ZodEffects<z.ZodString, string, string>, z.ZodString>>, string | undefined, unknown>;
    status_pesanan: z.ZodEffects<z.ZodOptional<z.ZodEnum<["Belum Lunas", "Lunas"]>>, "Belum Lunas" | "Lunas" | undefined, unknown>;
}, "strip", z.ZodTypeAny, {
    page: number;
    per_page: number;
    search?: string | undefined;
    status_pesanan?: "Belum Lunas" | "Lunas" | undefined;
}, {
    page?: number | undefined;
    per_page?: number | undefined;
    search?: unknown;
    status_pesanan?: unknown;
}>;
export type ListPesananQuery = z.infer<typeof listPesananQuery>;
export declare const catatPembayaranBody: z.ZodObject<{
    tanggal_bayar: z.ZodEffects<z.ZodString, string, string>;
    jumlah: z.ZodEffects<z.ZodNumber, number, number>;
    jenis_pembayaran: z.ZodEnum<["DP", "Cicilan", "Pelunasan"]>;
}, "strip", z.ZodTypeAny, {
    tanggal_bayar: string;
    jumlah: number;
    jenis_pembayaran: "Cicilan" | "DP" | "Pelunasan";
}, {
    tanggal_bayar: string;
    jumlah: number;
    jenis_pembayaran: "Cicilan" | "DP" | "Pelunasan";
}>;
export type CatatPembayaranBody = z.infer<typeof catatPembayaranBody>;
//# sourceMappingURL=pesanan.schema.d.ts.map