export interface PemasukanHarianItem {
    hari: number;
    tanggal: string;
    total_pemasukan: number;
}
/** SCR-02: ringkasan bulan berjalan (WIB). */
export declare class DashboardService {
    getSummary(): Promise<{
        bulan: number;
        tahun: number;
        total_pesanan_bulan_ini: number;
        total_piutang_aktif: number;
        total_laba_rugi_bulan_ini: number;
        total_pemasukan_bulan_ini: number;
        pemasukan_harian: PemasukanHarianItem[];
    }>;
}
export declare const getSummary: () => Promise<{
    bulan: number;
    tahun: number;
    total_pesanan_bulan_ini: number;
    total_piutang_aktif: number;
    total_laba_rugi_bulan_ini: number;
    total_pemasukan_bulan_ini: number;
    pemasukan_harian: PemasukanHarianItem[];
}>;
//# sourceMappingURL=dashboard.service.d.ts.map