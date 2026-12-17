import { p, runQuery } from '../../config/database';
import { env } from '../../config/env';
import { todayWIB, wibDayStart } from '../../utils/date';
import { logger } from '../../utils/logger';
import { isMailConfigured } from '../../utils/mailer';
import { kirimNotifikasiPiutang } from './piutang-notifikasi.service';

const TICK_MS = 10 * 60 * 1000;

function jamWIB(now: Date = new Date()): number {
  return Number(new Intl.DateTimeFormat('en-GB', { timeZone: 'Asia/Jakarta', hour: '2-digit', hourCycle: 'h23' }).format(now));
}

/** Sudah ada kiriman otomatis hari ini? Dibaca dari audit log supaya tetap benar setelah server restart. */
async function sudahDikirimHariIni(hariIni: string): Promise<boolean> {
  const r = await runQuery<{ ada: number }>(
    `SELECT TOP (1) 1 AS ada FROM dbo.audit_logs
      WHERE action_type = N'PIUTANG_NOTIFIED'
        AND created_at >= @awal
        AND JSON_VALUE(new_values, N'$.mode') = N'otomatis'`,
    [p.timestamptz('awal', wibDayStart(hariIni))],
  );
  return r.recordset.length > 0;
}

/**
 * Pengingat harian otomatis (PIUTANG_NOTIF_AUTO=true). Memeriksa tiap 10 menit; setelah jam
 * PIUTANG_NOTIF_HOUR (WIB) mengirim paling banyak sekali per hari. Gagal kirim dicoba lagi di
 * pemeriksaan berikutnya. Untuk lebih dari satu instance backend, jalankan di satu instance saja.
 * Mengembalikan fungsi untuk menghentikan penjadwal.
 */
export function startPiutangNotifScheduler(): () => void {
  if (!env.PIUTANG_NOTIF_AUTO) return () => {};
  if (!isMailConfigured()) {
    logger.warn('PIUTANG_NOTIF_AUTO aktif tetapi SMTP_HOST / MAIL_FROM / OWNER_EMAIL belum lengkap; pengingat otomatis tidak dijalankan');
    return () => {};
  }

  let selesaiHari: string | null = null; // hari WIB terakhir yang sudah tuntas (terkirim atau memang tidak ada yang perlu dikirim)
  let berjalan = false;

  const tick = async (): Promise<void> => {
    const hariIni = todayWIB();
    if (berjalan || selesaiHari === hariIni || jamWIB() < env.PIUTANG_NOTIF_HOUR) return;
    berjalan = true;
    try {
      if (await sudahDikirimHariIni(hariIni)) {
        selesaiHari = hariIni;
        return;
      }
      const hasil = await kirimNotifikasiPiutang({ mode: 'otomatis' });
      selesaiHari = hariIni;
      logger.info('Pengingat piutang otomatis diproses', { terkirim: hasil.terkirim, jumlah_pesanan: hasil.jumlah_pesanan });
    } catch (err) {
      logger.error('Pengingat piutang otomatis gagal, akan dicoba lagi', err);
    } finally {
      berjalan = false;
    }
  };

  void tick();
  const timer = setInterval(() => void tick(), TICK_MS);
  timer.unref();
  logger.info('Pengingat piutang otomatis aktif', { jam_wib: env.PIUTANG_NOTIF_HOUR, penerima: env.OWNER_EMAIL.length });
  return () => clearInterval(timer);
}
