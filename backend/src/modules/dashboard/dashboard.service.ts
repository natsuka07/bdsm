import { p, runQuery } from '../../config/database';
import { currentPeriodWIB, monthRange } from '../../utils/date';
import { getLabaRugi } from '../laporan/laporan.service';

export interface PemasukanHarianItem {
  hari: number;
  tanggal: string;
  total_pemasukan: number;
}

/** SCR-02: ringkasan bulan berjalan (WIB). */
export class DashboardService {
  async getSummary() {
    const { bulan, tahun } = currentPeriodWIB();
    const { start, end } = monthRange(bulan, tahun);

    const [counts, labaRugi, harian] = await Promise.all([
      runQuery<{ total_pesanan_bulan_ini: number; total_piutang_aktif: number }>(
        `SELECT
           (SELECT COUNT(*) FROM dbo.pesanan WHERE tanggal_masuk >= @start AND tanggal_masuk < @end) AS total_pesanan_bulan_ini,
           (SELECT COALESCE(SUM(remaining_debt), 0) FROM dbo.v_daftar_piutang)                       AS total_piutang_aktif`,
        [p.date('start', start), p.date('end', end)],
      ),
      getLabaRugi(bulan, tahun),
      runQuery<{ hari: number; total_pemasukan: number }>(
        `SELECT DAY(tanggal_bayar) AS hari,
                COALESCE(SUM(jumlah), 0) AS total_pemasukan
           FROM dbo.pembayaran
          WHERE tanggal_bayar >= @start AND tanggal_bayar < @end
          GROUP BY DAY(tanggal_bayar)
          ORDER BY DAY(tanggal_bayar) ASC`,
        [p.date('start', start), p.date('end', end)],
      ),
    ]);

    const harianMap = new Map<number, number>();
    for (const item of harian.recordset) {
      harianMap.set(Number(item.hari), Number(item.total_pemasukan ?? 0));
    }

    const daysInMonth = new Date(Date.UTC(tahun, bulan, 0)).getUTCDate();
    const ym = `${tahun}-${String(bulan).padStart(2, '0')}`;
    const pemasukan_harian: PemasukanHarianItem[] = Array.from({ length: daysInMonth }, (_, idx) => {
      const hari = idx + 1;
      return {
        hari,
        tanggal: `${ym}-${String(hari).padStart(2, '0')}`,
        total_pemasukan: harianMap.get(hari) ?? 0,
      };
    });

    const row = counts.recordset[0];
    return {
      bulan,
      tahun,
      total_pesanan_bulan_ini: Number(row?.total_pesanan_bulan_ini ?? 0),
      total_piutang_aktif: Number(row?.total_piutang_aktif ?? 0),
      total_laba_rugi_bulan_ini: labaRugi.laba_rugi_bersih,
      total_pemasukan_bulan_ini: labaRugi.total_pemasukan,
      pemasukan_harian,
    };
  }
}

const dashboardService = new DashboardService();
export const getSummary = dashboardService.getSummary.bind(dashboardService);
