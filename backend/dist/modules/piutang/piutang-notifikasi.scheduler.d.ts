/**
 * Pengingat harian otomatis (PIUTANG_NOTIF_AUTO=true). Memeriksa tiap 10 menit; setelah jam
 * PIUTANG_NOTIF_HOUR (WIB) mengirim paling banyak sekali per hari. Gagal kirim dicoba lagi di
 * pemeriksaan berikutnya. Untuk lebih dari satu instance backend, jalankan di satu instance saja.
 * Mengembalikan fungsi untuk menghentikan penjadwal.
 */
export declare function startPiutangNotifScheduler(): () => void;
//# sourceMappingURL=piutang-notifikasi.scheduler.d.ts.map