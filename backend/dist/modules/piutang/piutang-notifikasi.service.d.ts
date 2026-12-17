import type { Request } from 'express';
export type ModeNotifikasi = 'manual' | 'otomatis';
export interface HasilNotifikasi {
    terkirim: boolean;
    jumlah_pesanan: number;
    total_sisa_piutang: number;
    /** Alamat penerima (belum disamarkan); controller menyamarkannya sebelum dikirim ke klien. */
    penerima: string[];
}
interface BarisEmail {
    pelanggan: string;
    noPesanan: string;
    sisa: number;
    tenggat: string;
    status: string;
    lewat: boolean;
}
/** Isi email. Nama pelanggan berasal dari input pengguna, jadi selalu di-escape di versi HTML. */
export declare function susunEmail(rows: BarisEmail[], pengirim: string, waktu?: Date): {
    subject: string;
    html: string;
    text: string;
    total: number;
};
/**
 * Kirim ringkasan piutang yang lewat tenggat / mendekati tenggat ke email pemilik (OWNER_EMAIL).
 * Tidak mengirim email kosong: bila tidak ada pesanan yang perlu perhatian, hasilnya terkirim=false.
 * Setiap pengiriman yang berhasil dicatat ke audit log (PIUTANG_NOTIFIED).
 */
export declare function kirimNotifikasiPiutang(opts: {
    mode: ModeNotifikasi;
    req?: Request;
}): Promise<HasilNotifikasi>;
/** Untuk pengujian: setel ulang penjaga kirim ganda. */
export declare function resetNotifikasiState(): void;
export {};
//# sourceMappingURL=piutang-notifikasi.service.d.ts.map