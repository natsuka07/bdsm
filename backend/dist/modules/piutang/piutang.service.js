"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.listPiutang = exports.PiutangService = void 0;
const database_1 = require("../../config/database");
const error_codes_1 = require("../../constants/error-codes");
const sanitizer_1 = require("../../utils/sanitizer");
const date_1 = require("../../utils/date");
const response_1 = require("../../utils/response");
// Whitelist pengurutan (BR-15) - tidak ada input user yang digabung ke SQL.
const ORDER_BY = {
    sisa_terbesar: 'remaining_debt DESC, tenggat ASC',
    tenggat_terdekat: 'tenggat ASC, remaining_debt DESC',
};
/** FSD-2.5: pesanan Belum Lunas dari view v_daftar_piutang. */
class PiutangService {
    async listPiutang(query) {
        const where = [];
        const params = [];
        if (query.search) {
            where.push(`(LOWER(nama_customer) LIKE LOWER(@search) ESCAPE '!' OR LOWER(no_pesanan) LIKE LOWER(@search) ESCAPE '!')`);
            params.push(database_1.p.varchar('search', `%${(0, sanitizer_1.escapeLike)(query.search)}%`, 110));
        }
        const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
        try {
            const count = await (0, database_1.runQuery)(`SELECT COUNT(*) AS total FROM dbo.v_daftar_piutang ${whereSql}`, params);
            const rows = await (0, database_1.runQuery)(`SELECT customer_id, nama_customer, pesanan_id, no_pesanan, harga_total, remaining_debt,
                tenggat, status_pesanan,
                SUM(remaining_debt) OVER (PARTITION BY customer_id) AS total_piutang_pelanggan
           FROM dbo.v_daftar_piutang
           ${whereSql}
          ORDER BY ${ORDER_BY[query.sort]}, no_pesanan
         OFFSET @offset ROWS FETCH NEXT @limit ROWS ONLY`, [...params, database_1.p.int('offset', (0, response_1.offsetOf)(query.page, query.per_page)), database_1.p.int('limit', query.per_page)]);
            return {
                data: rows.recordset.map((r) => ({
                    customer_id: r.customer_id,
                    nama_customer: r.nama_customer,
                    pesanan_id: r.pesanan_id,
                    no_pesanan: r.no_pesanan,
                    total_tagihan: Number(r.harga_total),
                    sisa_piutang: Number(r.remaining_debt),
                    total_piutang_pelanggan: Number(r.total_piutang_pelanggan),
                    tenggat: (0, date_1.formatSqlDate)(r.tenggat),
                    status_pesanan: r.status_pesanan,
                })),
                meta: (0, response_1.buildMeta)(query.page, query.per_page, count.recordset[0]?.total ?? 0),
            };
        }
        catch (err) {
            // FSD-2.5 EF-1 / SCR-07: pesan khusus bila data piutang gagal dimuat
            if ((0, error_codes_1.isDatabaseError)(err)) {
                throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_DATABASE, 'Gagal memuat data piutang. Silakan coba beberapa saat lagi.', {
                    cause: err,
                });
            }
            throw err;
        }
    }
}
exports.PiutangService = PiutangService;
const piutangService = new PiutangService();
exports.listPiutang = piutangService.listPiutang.bind(piutangService);
//# sourceMappingURL=piutang.service.js.map