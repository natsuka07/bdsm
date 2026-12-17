"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.getSummary = exports.DashboardService = void 0;
const database_1 = require("../../config/database");
const date_1 = require("../../utils/date");
const laporan_service_1 = require("../laporan/laporan.service");
/** SCR-02: ringkasan bulan berjalan (WIB). */
class DashboardService {
    async getSummary() {
        const { bulan, tahun } = (0, date_1.currentPeriodWIB)();
        const { start, end } = (0, date_1.monthRange)(bulan, tahun);
        const [counts, labaRugi, harian] = await Promise.all([
            (0, database_1.runQuery)(`SELECT
           (SELECT COUNT(*) FROM dbo.pesanan WHERE tanggal_masuk >= @start AND tanggal_masuk < @end) AS total_pesanan_bulan_ini,
           (SELECT COALESCE(SUM(remaining_debt), 0) FROM dbo.v_daftar_piutang)                       AS total_piutang_aktif`, [database_1.p.date('start', start), database_1.p.date('end', end)]),
            (0, laporan_service_1.getLabaRugi)(bulan, tahun),
            (0, database_1.runQuery)(`SELECT DAY(tanggal_bayar) AS hari,
                COALESCE(SUM(jumlah), 0) AS total_pemasukan
           FROM dbo.pembayaran
          WHERE tanggal_bayar >= @start AND tanggal_bayar < @end
          GROUP BY DAY(tanggal_bayar)
          ORDER BY DAY(tanggal_bayar) ASC`, [database_1.p.date('start', start), database_1.p.date('end', end)]),
        ]);
        const harianMap = new Map();
        for (const item of harian.recordset) {
            harianMap.set(Number(item.hari), Number(item.total_pemasukan ?? 0));
        }
        const daysInMonth = new Date(Date.UTC(tahun, bulan, 0)).getUTCDate();
        const ym = `${tahun}-${String(bulan).padStart(2, '0')}`;
        const pemasukan_harian = Array.from({ length: daysInMonth }, (_, idx) => {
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
exports.DashboardService = DashboardService;
const dashboardService = new DashboardService();
exports.getSummary = dashboardService.getSummary.bind(dashboardService);
//# sourceMappingURL=dashboard.service.js.map