import { type DbContext } from '../../config/database';
import type { PaginationMeta } from '../../types/api-response';
import type { CatatPembayaranBody, CreatePesananBody, ListPesananQuery, UpdatePesananBody } from './pesanan.schema';
import { PesananDetailService } from './pesanan-detail.service';
export declare class PesananService {
    private readonly detailService;
    constructor(detailService?: PesananDetailService);
    listPesanan(query: ListPesananQuery): Promise<{
        data: unknown[];
        meta: PaginationMeta;
    }>;
    getPesananDetail(pesananId: string): Promise<Record<string, unknown>>;
    createPesanan(body: CreatePesananBody, adminId: string, ip: string, userAgent?: string | null): Promise<{
        pesanan_id: string | null;
        no_pesanan: string | null;
        harga_total: number;
        sisa_piutang: number;
        status_pesanan: string | null;
    }>;
    updatePesanan(pesananId: string, body: UpdatePesananBody, dbContext: DbContext): Promise<{
        pesanan_id: string;
        no_pesanan: string;
        harga_total: number;
        total_dibayar: number;
        sisa_piutang: number;
        status_pesanan: string;
    }>;
    catatPembayaran(pesananId: string, body: CatatPembayaranBody, adminId: string, ip: string, userAgent?: string | null): Promise<{
        pembayaran_id: string | null;
        sisa_piutang_baru: number;
        status_pesanan: string | null;
    }>;
    deletePesanan(pesananId: string, adminId: string, adminUsername: string, ip: string, userAgent?: string | null): Promise<{
        pesanan_id: string;
        no_pesanan: string;
    }>;
}
export declare const listPesanan: (query: ListPesananQuery) => Promise<{
    data: unknown[];
    meta: PaginationMeta;
}>;
export declare const getPesananDetail: (pesananId: string) => Promise<Record<string, unknown>>;
export declare const createPesanan: (body: CreatePesananBody, adminId: string, ip: string, userAgent?: string | null) => Promise<{
    pesanan_id: string | null;
    no_pesanan: string | null;
    harga_total: number;
    sisa_piutang: number;
    status_pesanan: string | null;
}>;
export declare const updatePesanan: (pesananId: string, body: UpdatePesananBody, dbContext: DbContext) => Promise<{
    pesanan_id: string;
    no_pesanan: string;
    harga_total: number;
    total_dibayar: number;
    sisa_piutang: number;
    status_pesanan: string;
}>;
export declare const catatPembayaran: (pesananId: string, body: CatatPembayaranBody, adminId: string, ip: string, userAgent?: string | null) => Promise<{
    pembayaran_id: string | null;
    sisa_piutang_baru: number;
    status_pesanan: string | null;
}>;
export declare const deletePesanan: (pesananId: string, adminId: string, adminUsername: string, ip: string, userAgent?: string | null) => Promise<{
    pesanan_id: string;
    no_pesanan: string;
}>;
//# sourceMappingURL=pesanan.service.d.ts.map