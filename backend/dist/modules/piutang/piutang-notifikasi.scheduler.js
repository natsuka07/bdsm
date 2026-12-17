"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.startPiutangNotifScheduler = startPiutangNotifScheduler;
const database_1 = require("../../config/database");
const env_1 = require("../../config/env");
const date_1 = require("../../utils/date");
const logger_1 = require("../../utils/logger");
const mailer_1 = require("../../utils/mailer");
const piutang_notifikasi_service_1 = require("./piutang-notifikasi.service");
const TICK_MS = 10 * 60 * 1000;
function jamWIB(now = new Date()) {
    return Number(new Intl.DateTimeFormat('en-GB', { timeZone: 'Asia/Jakarta', hour: '2-digit', hourCycle: 'h23' }).format(now));
}
/** Sudah ada kiriman otomatis hari ini? Dibaca dari audit log supaya tetap benar setelah server restart. */
async function sudahDikirimHariIni(hariIni) {
    const r = await (0, database_1.runQuery)(`SELECT TOP (1) 1 AS ada FROM dbo.audit_logs
      WHERE action_type = N'PIUTANG_NOTIFIED'
        AND created_at >= @awal
        AND JSON_VALUE(new_values, N'$.mode') = N'otomatis'`, [database_1.p.timestamptz('awal', (0, date_1.wibDayStart)(hariIni))]);
    return r.recordset.length > 0;
}
/**
 * Pengingat harian otomatis (PIUTANG_NOTIF_AUTO=true). Memeriksa tiap 10 menit; setelah jam
 * PIUTANG_NOTIF_HOUR (WIB) mengirim paling banyak sekali per hari. Gagal kirim dicoba lagi di
 * pemeriksaan berikutnya. Untuk lebih dari satu instance backend, jalankan di satu instance saja.
 * Mengembalikan fungsi untuk menghentikan penjadwal.
 */
function startPiutangNotifScheduler() {
    if (!env_1.env.PIUTANG_NOTIF_AUTO)
        return () => { };
    if (!(0, mailer_1.isMailConfigured)()) {
        logger_1.logger.warn('PIUTANG_NOTIF_AUTO aktif tetapi SMTP_HOST / MAIL_FROM / OWNER_EMAIL belum lengkap; pengingat otomatis tidak dijalankan');
        return () => { };
    }
    let selesaiHari = null; // hari WIB terakhir yang sudah tuntas (terkirim atau memang tidak ada yang perlu dikirim)
    let berjalan = false;
    const tick = async () => {
        const hariIni = (0, date_1.todayWIB)();
        if (berjalan || selesaiHari === hariIni || jamWIB() < env_1.env.PIUTANG_NOTIF_HOUR)
            return;
        berjalan = true;
        try {
            if (await sudahDikirimHariIni(hariIni)) {
                selesaiHari = hariIni;
                return;
            }
            const hasil = await (0, piutang_notifikasi_service_1.kirimNotifikasiPiutang)({ mode: 'otomatis' });
            selesaiHari = hariIni;
            logger_1.logger.info('Pengingat piutang otomatis diproses', { terkirim: hasil.terkirim, jumlah_pesanan: hasil.jumlah_pesanan });
        }
        catch (err) {
            logger_1.logger.error('Pengingat piutang otomatis gagal, akan dicoba lagi', err);
        }
        finally {
            berjalan = false;
        }
    };
    void tick();
    const timer = setInterval(() => void tick(), TICK_MS);
    timer.unref();
    logger_1.logger.info('Pengingat piutang otomatis aktif', { jam_wib: env_1.env.PIUTANG_NOTIF_HOUR, penerima: env_1.env.OWNER_EMAIL.length });
    return () => clearInterval(timer);
}
//# sourceMappingURL=piutang-notifikasi.scheduler.js.map