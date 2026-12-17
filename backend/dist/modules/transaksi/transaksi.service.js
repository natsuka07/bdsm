"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.listRiwayatTransaksi = exports.TransaksiService = void 0;
const database_1 = require("../../config/database");
const sanitizer_1 = require("../../utils/sanitizer");
const date_1 = require("../../utils/date");
const response_1 = require("../../utils/response");
/** FSD-2.6: pencarian riwayat transaksi lewat view v_riwayat_transaksi (read-only, BR-17). */
class TransaksiService {
    async listRiwayatTransaksi(query) {
        const where = [];
        const params = [];
        if (query.keyword) {
            where.push(`(LOWER(nama_customer) LIKE LOWER(@keyword) ESCAPE '!' OR LOWER(no_pesanan) LIKE LOWER(@keyword) ESCAPE '!')`);
            params.push(database_1.p.varchar('keyword', `%${(0, sanitizer_1.escapeLike)(query.keyword)}%`, 110));
        }
        if (query.tanggal_awal) {
            where.push('tanggal_masuk >= @awal');
            params.push(database_1.p.date('awal', (0, date_1.toSqlDate)(query.tanggal_awal)));
        }
        if (query.tanggal_akhir) {
            where.push('tanggal_masuk <= @akhir');
            params.push(database_1.p.date('akhir', (0, date_1.toSqlDate)(query.tanggal_akhir)));
        }
        const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
        const count = await (0, database_1.runQuery)(`SELECT COUNT(*) AS total FROM dbo.v_riwayat_transaksi ${whereSql}`, params);
        const rows = await (0, database_1.runQuery)(`SELECT pesanan_id, no_pesanan, nama_customer, tanggal_masuk, harga_total,
              total_paid, remaining_debt, status_pesanan
         FROM dbo.v_riwayat_transaksi
         ${whereSql}
        ORDER BY tanggal_masuk DESC, no_pesanan DESC
       OFFSET @offset ROWS FETCH NEXT @limit ROWS ONLY`, [...params, database_1.p.int('offset', (0, response_1.offsetOf)(query.page, query.per_page)), database_1.p.int('limit', query.per_page)]);
        return {
            data: rows.recordset.map((r) => ({
                pesanan_id: r.pesanan_id,
                no_pesanan: r.no_pesanan,
                nama_customer: r.nama_customer,
                tanggal: (0, date_1.formatSqlDate)(r.tanggal_masuk),
                total_harga: Number(r.harga_total),
                total_dibayar: Number(r.total_paid),
                sisa_piutang: Number(r.remaining_debt),
                status_pesanan: r.status_pesanan,
            })),
            meta: (0, response_1.buildMeta)(query.page, query.per_page, count.recordset[0]?.total ?? 0),
        };
    }
}
exports.TransaksiService = TransaksiService;
const transaksiService = new TransaksiService();
exports.listRiwayatTransaksi = transaksiService.listRiwayatTransaksi.bind(transaksiService);
//# sourceMappingURL=transaksi.service.js.map