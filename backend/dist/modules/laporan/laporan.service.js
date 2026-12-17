"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.listAllLevelUtang = exports.listLevelUtang = exports.getLabaRugi = exports.LaporanService = void 0;
const database_1 = require("../../config/database");
const date_1 = require("../../utils/date");
const response_1 = require("../../utils/response");
const PRIORITAS = {
    Kritis: 'Prioritas 1 - tagih segera',
    Tinggi: 'Prioritas 2',
    Sedang: 'Prioritas 3',
    Rendah: 'Prioritas 4',
};
function toLevelItem(row) {
    return {
        customer_id: row.customer_id,
        nama_customer: row.nama_customer,
        total_piutang: Number(row.total_debt),
        frekuensi_utang_kategori: row.freq_category,
        total_keterlambatan: row.total_late,
        hari_keterlambatan: row.days_late,
        level_utang: row.debt_level,
        prioritas_penagihan: PRIORITAS[row.debt_level] ?? '-',
    };
}
const LEVEL_ORDER = `CASE debt_level WHEN N'Kritis' THEN 1 WHEN N'Tinggi' THEN 2 WHEN N'Sedang' THEN 3 ELSE 4 END, total_debt DESC, nama_customer`;
function levelWhere(level) {
    if (!level)
        return { whereSql: '', params: [] };
    return { whereSql: 'WHERE debt_level = @level', params: [database_1.p.varchar('level', level, 10)] };
}
class LaporanService {
    async getLabaRugi(bulan, tahun) {
        const { start, end } = (0, date_1.monthRange)(bulan, tahun);
        const r = await (0, database_1.runQuery)(`SELECT
         COALESCE((SELECT SUM(jumlah) FROM dbo.pembayaran
                  WHERE tanggal_bayar >= @start AND tanggal_bayar < @end), 0)           AS total_pemasukan,
         COALESCE((SELECT SUM(jumlah) FROM dbo.pengeluaran
                  WHERE tanggal_pengeluaran >= @start AND tanggal_pengeluaran < @end), 0) AS total_pengeluaran,
         (SELECT COUNT(*) FROM dbo.pembayaran
           WHERE tanggal_bayar >= @start AND tanggal_bayar < @end)
       + (SELECT COUNT(*) FROM dbo.pengeluaran
           WHERE tanggal_pengeluaran >= @start AND tanggal_pengeluaran < @end)          AS jumlah_transaksi`, [database_1.p.date('start', start), database_1.p.date('end', end)]);
        const row = r.recordset[0];
        const pemasukan = Number(row?.total_pemasukan ?? 0);
        const pengeluaran = Number(row?.total_pengeluaran ?? 0);
        return {
            bulan,
            tahun,
            total_pemasukan: pemasukan,
            total_pengeluaran: pengeluaran,
            laba_rugi_bersih: pemasukan - pengeluaran,
            ada_transaksi: Number(row?.jumlah_transaksi ?? 0) > 0,
        };
    }
    // ---------------------------------------------------------------------------
    // Laporan Level Utang (FSD-2.8 s.d. 2.10) - sumber: v_laporan_level_utang
    // ---------------------------------------------------------------------------
    async listLevelUtang(level, page, perPage) {
        const { whereSql, params } = levelWhere(level);
        const count = await (0, database_1.runQuery)(`SELECT COUNT(*) AS total FROM dbo.v_laporan_level_utang ${whereSql}`, params);
        const rows = await (0, database_1.runQuery)(`SELECT customer_id, nama_customer, total_debt, freq_category, total_late, days_late, debt_level
         FROM dbo.v_laporan_level_utang
         ${whereSql}
        ORDER BY ${LEVEL_ORDER}
       OFFSET @offset ROWS FETCH NEXT @limit ROWS ONLY`, [...params, database_1.p.int('offset', (0, response_1.offsetOf)(page, perPage)), database_1.p.int('limit', perPage)]);
        return {
            data: rows.recordset.map(toLevelItem),
            meta: (0, response_1.buildMeta)(page, perPage, count.recordset[0]?.total ?? 0),
        };
    }
    /** Semua baris (tanpa pagination) untuk ekspor PDF. */
    async listAllLevelUtang(level) {
        const { whereSql, params } = levelWhere(level);
        const rows = await (0, database_1.runQuery)(`SELECT customer_id, nama_customer, total_debt, freq_category, total_late, days_late, debt_level
         FROM dbo.v_laporan_level_utang
         ${whereSql}
        ORDER BY ${LEVEL_ORDER}`, params);
        return rows.recordset.map(toLevelItem);
    }
}
exports.LaporanService = LaporanService;
const laporanService = new LaporanService();
exports.getLabaRugi = laporanService.getLabaRugi.bind(laporanService);
exports.listLevelUtang = laporanService.listLevelUtang.bind(laporanService);
exports.listAllLevelUtang = laporanService.listAllLevelUtang.bind(laporanService);
//# sourceMappingURL=laporan.service.js.map