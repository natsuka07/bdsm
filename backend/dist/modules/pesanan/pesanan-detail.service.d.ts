import { type PesananDetailRepository } from './pesanan-detail.repository';
/**
 * =========================================================================
 * [OOP: KOMPOSISI (COMPOSITION)]
 * Class internal helper untuk kalkulasi pesanan.
 * Class ini diinstansiasi langsung di dalam PesananDetailService (lifecycle
 * terikat erat dengan service - hubungan "part-of").
 * =========================================================================
 */
export declare class PesananCalculator {
    private readonly minVal;
    hitungSubtotal(kuantitas: number, hargaPerItem: number): number;
    hitungSubtotal(items: Array<{
        jumlah: number;
        harga_per_item: number | string;
    }>): number;
    hitungSisaPiutang(hargaTotal: number, totalDibayar: number): number;
}
/**
 * =========================================================================
 * [OOP: ASOSIASI (ASSOCIATION)]
 * Class notifier audit independen.
 * Berhubungan dengan PesananDetailService melalui asosiasi "uses-a"
 * tanpa kepemilikan daur hidup (lifecycle).
 * =========================================================================
 */
export declare class PesananAuditNotifier {
    notifyAccess(pesananId: string, action: string): void;
}
export interface PesananDetailOptions {
    includePaymentHistory?: boolean;
}
export declare class PesananDetailService {
    private readonly repository;
    private readonly calculator;
    private readonly notifier;
    /**
     * [OOP: AGREGASI (AGGREGATION)]
     * Repository & Notifier diinjeksi via constructor (Dependency Injection).
     * Objek repository dan notifier dapat eksis secara independen di luar class ini.
     *
     * [OOP: KOMPOSISI (COMPOSITION)]
     * this.calculator diinstansiasi secara internal di dalam constructor.
     */
    constructor(repository?: PesananDetailRepository, notifier?: PesananAuditNotifier);
    private formatItem;
    getPesananDetail(pesananId: string): Promise<Record<string, unknown>>;
    getPesananDetail(pesananId: string, options: PesananDetailOptions): Promise<Record<string, unknown>>;
}
//# sourceMappingURL=pesanan-detail.service.d.ts.map