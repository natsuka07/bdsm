/**
 * Ringkasan perangkat/browser dari header User-Agent untuk audit log.
 * Header ini dikirim klien sehingga bisa dipalsukan: hanya informasi pendukung, bukan bukti identitas.
 */
export interface Perangkat {
    browser: string;
    os: string;
    device: string;
}
/** Bersihkan & potong nilai header mentah sebelum disimpan. Kosong -> null. */
export declare function normalizeUserAgent(raw: string | string[] | undefined): string | null;
/** null bila User-Agent tidak tercatat (mis. baris audit lama). */
export declare function parseUserAgent(ua: string | null | undefined): Perangkat | null;
//# sourceMappingURL=user-agent.d.ts.map