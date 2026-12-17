"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.deletePengeluaran = exports.updatePengeluaran = exports.createPengeluaran = exports.getPengeluaranDetail = exports.listPengeluaran = exports.PengeluaranService = void 0;
const database_1 = require("../../config/database");
const error_codes_1 = require("../../constants/error-codes");
const date_1 = require("../../utils/date");
const response_1 = require("../../utils/response");
const audit_service_1 = require("../audit-log/audit.service");
/** SCR-09: daftar pengeluaran, terbaru dulu. */
class PengeluaranService {
    async listPengeluaran(query) {
        const count = await (0, database_1.runQuery)('SELECT COUNT(*) AS total FROM dbo.pengeluaran');
        const rows = await (0, database_1.runQuery)(`SELECT pengeluaran_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan
         FROM dbo.pengeluaran
        ORDER BY tanggal_pengeluaran DESC, created_at DESC
       OFFSET @offset ROWS FETCH NEXT @limit ROWS ONLY`, [database_1.p.int('offset', (0, response_1.offsetOf)(query.page, query.per_page)), database_1.p.int('limit', query.per_page)]);
        return {
            data: rows.recordset.map((r) => ({
                pengeluaran_id: r.pengeluaran_id,
                tanggal_pengeluaran: (0, date_1.formatSqlDate)(r.tanggal_pengeluaran),
                kategori_pengeluaran: r.kategori_pengeluaran,
                jumlah: Number(r.jumlah),
                keterangan: r.keterangan,
            })),
            meta: (0, response_1.buildMeta)(query.page, query.per_page, count.recordset[0]?.total ?? 0),
        };
    }
    async insertSinglePengeluaran(tanggal, item, adminId, ip, userAgent) {
        const result = await (0, database_1.runProc)('sp_catat_pengeluaran', [
            database_1.p.uuid('admin_id', adminId),
            database_1.p.date('tanggal_pengeluaran', (0, date_1.toSqlDate)(tanggal)),
            database_1.p.varchar('kategori_pengeluaran', item.kategori_pengeluaran, 20),
            database_1.p.decimal('jumlah', item.jumlah),
            database_1.p.varchar('keterangan', item.keterangan ?? null, 255),
            database_1.p.varchar('ip_address', ip, 45),
            database_1.p.varchar('user_agent', userAgent, 500),
        ]);
        const row = result.recordset?.[0];
        if (!row)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_DATABASE);
        switch (row.result) {
            case 'SUCCESS':
                break;
            case 'AMOUNT_INVALID':
                throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_NOMINAL, 'Nominal pengeluaran wajib diisi dengan angka lebih dari 0.');
            case 'NOTES_REQUIRED':
                throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_NOTES_REQUIRED);
            default:
                throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_DATABASE);
        }
        if (row.pengeluaran_id)
            return row.pengeluaran_id;
        const latest = await (0, database_1.runQuery)(`SELECT TOP (1) pengeluaran_id
         FROM dbo.pengeluaran
        WHERE admin_id = @admin_id
          AND tanggal_pengeluaran = @tanggal
          AND kategori_pengeluaran = @kategori
          AND jumlah = @jumlah
        ORDER BY created_at DESC`, [
            database_1.p.uuid('admin_id', adminId),
            database_1.p.date('tanggal', (0, date_1.toSqlDate)(tanggal)),
            database_1.p.varchar('kategori', item.kategori_pengeluaran, 20),
            database_1.p.decimal('jumlah', item.jumlah),
        ]);
        return latest.recordset[0]?.pengeluaran_id ?? null;
    }
    /**
     * FSD-2.4: sp_catat_pengeluaran. Mendukung satu item maupun banyak item sekaligus.
     */
    async createPengeluaran(body, adminId, ip, userAgent = null) {
        const items = 'items' in body
            ? body.items
            : [
                {
                    kategori_pengeluaran: body.kategori_pengeluaran,
                    jumlah: body.jumlah,
                    keterangan: body.keterangan,
                },
            ];
        const ids = [];
        for (const item of items) {
            ids.push(await this.insertSinglePengeluaran(body.tanggal_pengeluaran, item, adminId, ip, userAgent));
        }
        return {
            pengeluaran_id: ids[0] ?? null,
            pengeluaran_ids: ids,
            count: ids.length,
        };
    }
    async getPengeluaranDetail(pengeluaranId) {
        const res = await (0, database_1.runQuery)(`SELECT pengeluaran_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan
         FROM dbo.pengeluaran
        WHERE pengeluaran_id = @id`, [database_1.p.uuid('id', pengeluaranId)]);
        const row = res.recordset[0];
        if (!row)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.NOT_FOUND_PENGELUARAN);
        return {
            pengeluaran_id: row.pengeluaran_id,
            tanggal_pengeluaran: (0, date_1.formatSqlDate)(row.tanggal_pengeluaran),
            kategori_pengeluaran: row.kategori_pengeluaran,
            jumlah: Number(row.jumlah),
            keterangan: row.keterangan,
        };
    }
    async updatePengeluaran(pengeluaranId, body, adminId, adminUsername, ip, userAgent = null) {
        const existingRes = await (0, database_1.runQuery)(`SELECT pengeluaran_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan
         FROM dbo.pengeluaran
        WHERE pengeluaran_id = @id`, [database_1.p.uuid('id', pengeluaranId)]);
        const existing = existingRes.recordset[0];
        if (!existing)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.NOT_FOUND_PENGELUARAN);
        const keterangan = body.keterangan ?? null;
        await (0, database_1.runQuery)(`UPDATE dbo.pengeluaran
          SET tanggal_pengeluaran = @tanggal,
              kategori_pengeluaran = @kategori,
              jumlah = @jumlah,
              keterangan = @keterangan
        WHERE pengeluaran_id = @id`, [
            database_1.p.date('tanggal', (0, date_1.toSqlDate)(body.tanggal_pengeluaran)),
            database_1.p.varchar('kategori', body.kategori_pengeluaran, 20),
            database_1.p.decimal('jumlah', body.jumlah),
            database_1.p.varchar('keterangan', keterangan, 255),
            database_1.p.uuid('id', pengeluaranId),
        ]);
        await (0, audit_service_1.tulisAuditLog)({
            adminId,
            adminUsername,
            actionType: 'EXPENSE_UPDATED',
            resourceType: 'pengeluaran',
            resourceId: pengeluaranId,
            newValues: {
                tanggal_pengeluaran: body.tanggal_pengeluaran,
                kategori_pengeluaran: body.kategori_pengeluaran,
                jumlah: body.jumlah,
                keterangan,
            },
            ipAddress: ip,
            userAgent,
        });
        return {
            pengeluaran_id: pengeluaranId,
            tanggal_pengeluaran: body.tanggal_pengeluaran,
            kategori_pengeluaran: body.kategori_pengeluaran,
            jumlah: body.jumlah,
            keterangan,
        };
    }
    async deletePengeluaran(pengeluaranId, adminId, adminUsername, ip, userAgent = null) {
        // Pakai OUTPUT ... INTO @deleted agar aman dengan trigger trg_audit_pengeluaran di SQL Server.
        const res = await (0, database_1.runQuery)(`DECLARE @deleted TABLE (
         pengeluaran_id UNIQUEIDENTIFIER,
         tanggal_pengeluaran DATE,
         kategori_pengeluaran NVARCHAR(20),
         jumlah DECIMAL(12, 2),
         keterangan NVARCHAR(255)
       );
       DELETE FROM dbo.pengeluaran
       OUTPUT DELETED.pengeluaran_id, DELETED.tanggal_pengeluaran, DELETED.kategori_pengeluaran,
              DELETED.jumlah, DELETED.keterangan
         INTO @deleted
        WHERE pengeluaran_id = @id;
       SELECT pengeluaran_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan
         FROM @deleted;`, [database_1.p.uuid('id', pengeluaranId)]);
        const deleted = res.recordset[0];
        if (!deleted)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.NOT_FOUND_PENGELUARAN);
        await (0, audit_service_1.tulisAuditLog)({
            adminId,
            adminUsername,
            actionType: 'EXPENSE_DELETED',
            resourceType: 'pengeluaran',
            resourceId: deleted.pengeluaran_id,
            newValues: {
                tanggal_pengeluaran: (0, date_1.formatSqlDate)(deleted.tanggal_pengeluaran),
                kategori_pengeluaran: deleted.kategori_pengeluaran,
                jumlah: Number(deleted.jumlah),
                keterangan: deleted.keterangan,
            },
            ipAddress: ip,
            userAgent,
        });
        return { pengeluaran_id: deleted.pengeluaran_id };
    }
}
exports.PengeluaranService = PengeluaranService;
const pengeluaranService = new PengeluaranService();
exports.listPengeluaran = pengeluaranService.listPengeluaran.bind(pengeluaranService);
exports.getPengeluaranDetail = pengeluaranService.getPengeluaranDetail.bind(pengeluaranService);
exports.createPengeluaran = pengeluaranService.createPengeluaran.bind(pengeluaranService);
exports.updatePengeluaran = pengeluaranService.updatePengeluaran.bind(pengeluaranService);
exports.deletePengeluaran = pengeluaranService.deletePengeluaran.bind(pengeluaranService);
//# sourceMappingURL=pengeluaran.service.js.map