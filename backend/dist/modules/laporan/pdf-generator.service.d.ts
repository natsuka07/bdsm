import 'pdfkit/standard-fonts/Helvetica';
import 'pdfkit/standard-fonts/HelveticaBold';
import 'pdfkit/standard-fonts/HelveticaOblique';
import 'pdfkit/standard-fonts/TimesBold';
import 'pdfkit/standard-fonts/TimesBoldItalic';
import type { LabaRugi, LevelUtangItem } from './laporan.service';
/** Nominal Rupiah dengan pemisah titik ribuan, contoh: Rp 150.000 (BR-25). */
export declare function formatRupiah(value: number): string;
export interface NotaPesananItem {
    rincian_pesanan: string;
    kuantitas: number;
    harga_per_item: number;
    subtotal: number;
}
export interface NotaPesananData {
    no_pesanan: string;
    tanggal_masuk: string;
    tenggat: string;
    nama_customer: string;
    no_kontak: string;
    dicatat_oleh: string;
    harga_total: number;
    total_dibayar: number;
    sisa_piutang: number;
    status_pesanan: string;
    items: NotaPesananItem[];
}
export declare class PdfGeneratorService {
    generateLabaRugiPdf(data: LabaRugi, printedBy: string): Promise<Buffer>;
    generateLevelUtangPdf(rows: LevelUtangItem[], printedBy: string, filterLevel?: string): Promise<Buffer>;
    /** Cetak Nota Pesanan format nota toko klasik (header monogram, tabel grid, Jumlah Rp.). */
    generateNotaPdf(data: NotaPesananData, printedBy: string): Promise<Buffer>;
}
export declare const generateLabaRugiPdf: (data: LabaRugi, printedBy: string) => Promise<Buffer>;
export declare const generateLevelUtangPdf: (rows: LevelUtangItem[], printedBy: string, filterLevel?: string) => Promise<Buffer>;
export declare const generateNotaPdf: (data: NotaPesananData, printedBy: string) => Promise<Buffer>;
//# sourceMappingURL=pdf-generator.service.d.ts.map