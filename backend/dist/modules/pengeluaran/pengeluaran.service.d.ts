import type { PaginationMeta } from '../../types/api-response';
import type { CreatePengeluaranBody, ListPengeluaranQuery, UpdatePengeluaranBody } from './pengeluaran.schema';
/** SCR-09: daftar pengeluaran, terbaru dulu. */
export declare class PengeluaranService {
    listPengeluaran(query: ListPengeluaranQuery): Promise<{
        data: unknown[];
        meta: PaginationMeta;
    }>;
    private insertSinglePengeluaran;
    /**
     * FSD-2.4: sp_catat_pengeluaran. Mendukung satu item maupun banyak item sekaligus.
     */
    createPengeluaran(body: CreatePengeluaranBody, adminId: string, ip: string, userAgent?: string | null): Promise<{
        pengeluaran_id: string | null;
        pengeluaran_ids: (string | null)[];
        count: number;
    }>;
    getPengeluaranDetail(pengeluaranId: string): Promise<{
        pengeluaran_id: string;
        tanggal_pengeluaran: string | null;
        kategori_pengeluaran: string;
        jumlah: number;
        keterangan: string | null;
    }>;
    updatePengeluaran(pengeluaranId: string, body: UpdatePengeluaranBody, adminId: string, adminUsername: string, ip: string, userAgent?: string | null): Promise<{
        pengeluaran_id: string;
        tanggal_pengeluaran: string;
        kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
        jumlah: number;
        keterangan: string | null;
    }>;
    deletePengeluaran(pengeluaranId: string, adminId: string, adminUsername: string, ip: string, userAgent?: string | null): Promise<{
        pengeluaran_id: string;
    }>;
}
export declare const listPengeluaran: (query: ListPengeluaranQuery) => Promise<{
    data: unknown[];
    meta: PaginationMeta;
}>;
export declare const getPengeluaranDetail: (pengeluaranId: string) => Promise<{
    pengeluaran_id: string;
    tanggal_pengeluaran: string | null;
    kategori_pengeluaran: string;
    jumlah: number;
    keterangan: string | null;
}>;
export declare const createPengeluaran: (body: CreatePengeluaranBody, adminId: string, ip: string, userAgent?: string | null) => Promise<{
    pengeluaran_id: string | null;
    pengeluaran_ids: (string | null)[];
    count: number;
}>;
export declare const updatePengeluaran: (pengeluaranId: string, body: UpdatePengeluaranBody, adminId: string, adminUsername: string, ip: string, userAgent?: string | null) => Promise<{
    pengeluaran_id: string;
    tanggal_pengeluaran: string;
    kategori_pengeluaran: "Bahan Baku" | "Lain-lain" | "Listrik" | "Upah Jahit";
    jumlah: number;
    keterangan: string | null;
}>;
export declare const deletePengeluaran: (pengeluaranId: string, adminId: string, adminUsername: string, ip: string, userAgent?: string | null) => Promise<{
    pengeluaran_id: string;
}>;
//# sourceMappingURL=pengeluaran.service.d.ts.map