"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.deletePesanan = exports.catatPembayaran = exports.updatePesanan = exports.createPesanan = exports.getPesananDetail = exports.listPesanan = exports.PesananService = void 0;
const database_1 = require("../../config/database");
const error_codes_1 = require("../../constants/error-codes");
const sanitizer_1 = require("../../utils/sanitizer");
const date_1 = require("../../utils/date");
const response_1 = require("../../utils/response");
const validate_1 = require("../../middlewares/validate");
const audit_service_1 = require("../audit-log/audit.service");
const pesanan_detail_repository_1 = require("./pesanan-detail.repository");
const pesanan_detail_service_1 = require("./pesanan-detail.service");
const PESANAN_RESULT_MAP = {
    ITEMS_INVALID: error_codes_1.ERRORS.VAL_REQUIRED,
    QTY_INVALID: error_codes_1.ERRORS.VAL_QTY,
    PRICE_INVALID: error_codes_1.ERRORS.VAL_NEGATIVE,
    DP_NEGATIVE: error_codes_1.ERRORS.VAL_NEGATIVE,
    DP_EXCEEDS_TOTAL: error_codes_1.ERRORS.VAL_DP_EXCEEDS,
    DUE_DATE_INVALID: error_codes_1.ERRORS.VAL_DUE_DATE,
    SYSTEM_ERROR: error_codes_1.ERRORS.SYS_DATABASE,
};
class PesananService {
    detailService;
    constructor(detailService = new pesanan_detail_service_1.PesananDetailService(new pesanan_detail_repository_1.SqlPesananDetailRepository())) {
        this.detailService = detailService;
    }
    async listPesanan(query) {
        const where = [];
        const params = [];
        if (query.search) {
            where.push(`(LOWER(nama_customer) LIKE LOWER(@search) ESCAPE '!' OR LOWER(no_pesanan) LIKE LOWER(@search) ESCAPE '!')`);
            params.push(database_1.p.varchar('search', `%${(0, sanitizer_1.escapeLike)(query.search)}%`, 110));
        }
        if (query.status_pesanan) {
            where.push('status_pesanan = @status');
            params.push(database_1.p.varchar('status', query.status_pesanan, 20));
        }
        const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
        const count = await (0, database_1.runQuery)(`SELECT COUNT(*) AS total FROM dbo.v_ringkasan_pesanan ${whereSql}`, params);
        const rows = await (0, database_1.runQuery)(`SELECT pesanan_id, no_pesanan, nama_customer, tanggal_masuk, tenggat,
                harga_total, total_paid, remaining_debt, status_pesanan
           FROM dbo.v_ringkasan_pesanan
           ${whereSql}
          ORDER BY tanggal_masuk DESC, no_pesanan DESC
         OFFSET @offset ROWS FETCH NEXT @limit ROWS ONLY`, [...params, database_1.p.int('offset', (0, response_1.offsetOf)(query.page, query.per_page)), database_1.p.int('limit', query.per_page)]);
        return {
            data: rows.recordset.map((row) => ({
                pesanan_id: row.pesanan_id,
                no_pesanan: row.no_pesanan,
                nama_customer: row.nama_customer,
                tanggal_masuk: (0, date_1.formatSqlDate)(row.tanggal_masuk),
                tenggat: (0, date_1.formatSqlDate)(row.tenggat),
                harga_total: Number(row.harga_total),
                total_dibayar: Number(row.total_paid),
                sisa_piutang: Number(row.remaining_debt),
                status_pesanan: row.status_pesanan,
            })),
            meta: (0, response_1.buildMeta)(query.page, query.per_page, count.recordset[0]?.total ?? 0),
        };
    }
    async getPesananDetail(pesananId) {
        return this.detailService.getPesananDetail(pesananId);
    }
    async createPesanan(body, adminId, ip, userAgent = null) {
        if (!body.items || body.items.length === 0)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_REQUIRED);
        const total = body.items.reduce((sum, item) => sum + item.kuantitas * item.harga_per_item, 0);
        if (total > validate_1.MAX_RUPIAH)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_TOO_LARGE);
        if (body.dp > total)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_DP_EXCEEDS);
        if (body.tenggat < (0, date_1.todayWIB)())
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_DUE_DATE);
        const result = await (0, database_1.runProc)('sp_catat_pesanan_baru', [
            database_1.p.uuid('admin_id', adminId),
            database_1.p.varchar('nama_customer', body.nama_customer, 100),
            database_1.p.varchar('no_kontak', body.no_kontak, 20),
            database_1.p.text('items_json', JSON.stringify(body.items)),
            database_1.p.decimal('dp', body.dp),
            database_1.p.date('tenggat', (0, date_1.toSqlDate)(body.tenggat)),
            database_1.p.varchar('ip_address', ip, 45),
            database_1.p.varchar('user_agent', userAgent, 500),
        ]);
        const row = result.recordset?.[0];
        if (!row)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_DATABASE);
        if (row.result !== 'SUCCESS') {
            throw new error_codes_1.AppError(PESANAN_RESULT_MAP[row.result] ?? error_codes_1.ERRORS.SYS_DATABASE);
        }
        return {
            pesanan_id: row.pesanan_id,
            no_pesanan: row.no_pesanan,
            harga_total: Number(row.harga_total),
            sisa_piutang: Number(row.sisa_piutang),
            status_pesanan: row.status_pesanan,
        };
    }
    async updatePesanan(pesananId, body, dbContext) {
        if (!body.items || body.items.length === 0)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_REQUIRED);
        const total = body.items.reduce((sum, item) => sum + item.kuantitas * item.harga_per_item, 0);
        if (total > validate_1.MAX_RUPIAH)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_TOO_LARGE);
        const existingRes = await (0, database_1.runQuery)(`SELECT p.pesanan_id, p.no_pesanan, p.tanggal_masuk, p.tanggal_lunas,
                COALESCE(SUM(b.jumlah), 0) AS total_dibayar,
                MAX(b.tanggal_bayar) AS max_tanggal_bayar
           FROM dbo.pesanan p
           LEFT JOIN dbo.pembayaran b ON b.pesanan_id = p.pesanan_id
          WHERE p.pesanan_id = @id
          GROUP BY p.pesanan_id, p.no_pesanan, p.tanggal_masuk, p.tanggal_lunas`, [database_1.p.uuid('id', pesananId)]);
        const existing = existingRes.recordset[0];
        if (!existing)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.NOT_FOUND_PESANAN);
        const tanggalMasukStr = (0, date_1.formatSqlDate)(existing.tanggal_masuk);
        if (tanggalMasukStr && body.tenggat < tanggalMasukStr) {
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_DUE_DATE);
        }
        const totalDibayar = Number(existing.total_dibayar);
        if (total < totalDibayar) {
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_DP_EXCEEDS, 'Total harga baru tidak boleh kurang dari jumlah yang sudah dibayar.');
        }
        const isLunas = totalDibayar >= total;
        const newStatus = isLunas ? 'Lunas' : 'Belum Lunas';
        const newTanggalLunas = isLunas
            ? (existing.tanggal_lunas ?? existing.max_tanggal_bayar ?? null)
            : null;
        // Semua langkah dalam satu transaksi; konteks audit (dbContext) berlaku untuk trigger ORDER_UPDATED.
        await (0, database_1.runTransaction)(dbContext, async (tx) => {
            const found = await tx.query(`SELECT TOP (1) customer_id FROM dbo.customers
            WHERE nama_customer = @nama_customer AND no_kontak = @no_kontak
            ORDER BY created_at`, [database_1.p.varchar('nama_customer', body.nama_customer, 100), database_1.p.varchar('no_kontak', body.no_kontak, 20)]);
            let customerId = found.recordset[0]?.customer_id;
            if (!customerId) {
                const created = await tx.query(`DECLARE @new_customer_id UNIQUEIDENTIFIER = NEWID();
             INSERT INTO dbo.customers (customer_id, nama_customer, no_kontak)
             VALUES (@new_customer_id, @nama_customer, @no_kontak);
             SELECT @new_customer_id AS customer_id;`, [database_1.p.varchar('nama_customer', body.nama_customer, 100), database_1.p.varchar('no_kontak', body.no_kontak, 20)]);
                customerId = created.recordset[0]?.customer_id;
            }
            if (!customerId)
                throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_DATABASE);
            await tx.query(`UPDATE dbo.pesanan
              SET customer_id = @customer_id,
                  tenggat = @tenggat,
                  harga_total = @harga_total,
                  status_pesanan = @status_pesanan,
                  tanggal_lunas = @tanggal_lunas
            WHERE pesanan_id = @pesanan_id`, [
                database_1.p.uuid('customer_id', customerId),
                database_1.p.date('tenggat', (0, date_1.toSqlDate)(body.tenggat)),
                database_1.p.decimal('harga_total', total),
                database_1.p.varchar('status_pesanan', newStatus, 20),
                database_1.p.date('tanggal_lunas', newTanggalLunas),
                database_1.p.uuid('pesanan_id', pesananId),
            ]);
            await tx.query('DELETE FROM dbo.item_pesanan WHERE pesanan_id = @pesanan_id', [database_1.p.uuid('pesanan_id', pesananId)]);
            await tx.query(`INSERT INTO dbo.item_pesanan (pesanan_id, rincian_pesanan, jumlah, harga_per_item)
           SELECT @pesanan_id, LEFT(LTRIM(RTRIM(x.rincian_pesanan)), 200), x.kuantitas, x.harga_per_item
             FROM OPENJSON(@items_json) WITH (
               rincian_pesanan NVARCHAR(200) N'$.rincian_pesanan',
               kuantitas       INT           N'$.kuantitas',
               harga_per_item  DECIMAL(12, 2) N'$.harga_per_item'
             ) x`, [database_1.p.uuid('pesanan_id', pesananId), database_1.p.text('items_json', JSON.stringify(body.items))]);
        });
        return {
            pesanan_id: existing.pesanan_id,
            no_pesanan: existing.no_pesanan,
            harga_total: total,
            total_dibayar: totalDibayar,
            sisa_piutang: Math.max(0, total - totalDibayar),
            status_pesanan: newStatus,
        };
    }
    async catatPembayaran(pesananId, body, adminId, ip, userAgent = null) {
        const result = await (0, database_1.runProc)('sp_catat_pembayaran', [
            database_1.p.uuid('pesanan_id', pesananId),
            database_1.p.uuid('admin_id', adminId),
            database_1.p.date('tanggal_bayar', (0, date_1.toSqlDate)(body.tanggal_bayar)),
            database_1.p.decimal('jumlah', body.jumlah),
            database_1.p.varchar('jenis_pembayaran', body.jenis_pembayaran, 20),
            database_1.p.varchar('ip_address', ip, 45),
            database_1.p.varchar('user_agent', userAgent, 500),
        ]);
        const out = result.recordset[0];
        if (!out)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_DATABASE);
        switch (out.result) {
            case 'SUCCESS':
                return {
                    pembayaran_id: out.pembayaran_id,
                    sisa_piutang_baru: Number(out.sisa_piutang_baru),
                    status_pesanan: out.status_pesanan,
                };
            case 'ORDER_NOT_FOUND':
                throw new error_codes_1.AppError(error_codes_1.ERRORS.NOT_FOUND_PESANAN);
            case 'DATE_INVALID':
                throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_DUE_DATE, 'Tanggal bayar tidak boleh sebelum tanggal pesanan.');
            case 'AMOUNT_INVALID':
                throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_NOMINAL, 'Nominal pembayaran harus lebih besar dari Rp 0.');
            case 'OVERPAYMENT':
                throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_OVERPAYMENT);
            default:
                throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_DATABASE);
        }
    }
    async deletePesanan(pesananId, adminId, adminUsername, ip, userAgent = null) {
        const deleted = await (0, database_1.runTransaction)(undefined, async (tx) => {
            const existingRes = await tx.query(`SELECT p.pesanan_id, p.no_pesanan, p.harga_total, p.status_pesanan,
                  c.nama_customer,
                  COALESCE((SELECT SUM(b.jumlah) FROM dbo.pembayaran b WHERE b.pesanan_id = p.pesanan_id), 0) AS total_dibayar
             FROM dbo.pesanan p
             JOIN dbo.customers c ON c.customer_id = p.customer_id
            WHERE p.pesanan_id = @id`, [database_1.p.uuid('id', pesananId)]);
            const existing = existingRes.recordset[0];
            if (!existing)
                throw new error_codes_1.AppError(error_codes_1.ERRORS.NOT_FOUND_PESANAN);
            // pembayaran tidak punya ON DELETE CASCADE, jadi dihapus lebih dulu dalam transaksi yang sama.
            await tx.query('DELETE FROM dbo.pembayaran WHERE pesanan_id = @id', [database_1.p.uuid('id', pesananId)]);
            await tx.query('DELETE FROM dbo.item_pesanan WHERE pesanan_id = @id', [database_1.p.uuid('id', pesananId)]);
            await tx.query('DELETE FROM dbo.pesanan WHERE pesanan_id = @id', [database_1.p.uuid('id', pesananId)]);
            return existing;
        });
        await (0, audit_service_1.tulisAuditLog)({
            adminId,
            adminUsername,
            actionType: 'ORDER_DELETED',
            resourceType: 'pesanan',
            resourceId: deleted.pesanan_id,
            newValues: {
                no_pesanan: deleted.no_pesanan,
                nama_customer: deleted.nama_customer,
                harga_total: Number(deleted.harga_total),
                total_dibayar: Number(deleted.total_dibayar),
                status_pesanan: deleted.status_pesanan,
            },
            ipAddress: ip,
            userAgent,
        });
        return {
            pesanan_id: deleted.pesanan_id,
            no_pesanan: deleted.no_pesanan,
        };
    }
}
exports.PesananService = PesananService;
const pesananService = new PesananService();
exports.listPesanan = pesananService.listPesanan.bind(pesananService);
exports.getPesananDetail = pesananService.getPesananDetail.bind(pesananService);
exports.createPesanan = pesananService.createPesanan.bind(pesananService);
exports.updatePesanan = pesananService.updatePesanan.bind(pesananService);
exports.catatPembayaran = pesananService.catatPembayaran.bind(pesananService);
exports.deletePesanan = pesananService.deletePesanan.bind(pesananService);
//# sourceMappingURL=pesanan.service.js.map