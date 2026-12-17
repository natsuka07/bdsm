"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.listAuditLogs = exports.catatAksesDitolak = exports.tulisAuditLog = exports.AuditLogService = void 0;
const database_1 = require("../../config/database");
const sanitizer_1 = require("../../utils/sanitizer");
const date_1 = require("../../utils/date");
const response_1 = require("../../utils/response");
const logger_1 = require("../../utils/logger");
const user_agent_1 = require("../../utils/user-agent");
const ACTION_PREDICATES = {
    Tambah: `action_type LIKE N'%!_CREATED' ESCAPE '!'`,
    Edit: `(action_type LIKE N'%!_UPDATED' ESCAPE '!' OR action_type = N'ROLE_CHANGED')`,
    Hapus: `(action_type LIKE N'%!_DELETED' ESCAPE '!' OR action_type LIKE N'%!_VOIDED' ESCAPE '!')`,
    Login: `action_type LIKE N'LOGIN%'`,
    Logout: `action_type = N'LOGOUT'`,
    AksesDitolak: `action_type = N'ACCESS_DENIED'`,
};
/** Kolom old_values/new_values di SQL Server berupa NVARCHAR(MAX) JSON string. */
function parseJson(value) {
    if (value === null || value === undefined)
        return null;
    if (typeof value !== 'string')
        return value;
    try {
        return JSON.parse(value);
    }
    catch {
        return value;
    }
}
/**
 * Mencatat kejadian yang tidak dipicu trigger (LOGIN_*, LOGOUT, ACCESS_DENIED, perubahan akun admin)
 * lewat sp_tulis_audit_log. Gagal menulis log TIDAK boleh membatalkan proses utama (BR-29):
 * error dicatat ke log server dan fungsi tetap selesai tanpa melempar.
 */
class AuditLogService {
    async tulisAuditLog(entry) {
        try {
            await (0, database_1.runProc)('sp_tulis_audit_log', [
                database_1.p.uuid('admin_id', entry.adminId),
                database_1.p.varchar('admin_username', entry.adminUsername.slice(0, 50), 50),
                database_1.p.varchar('action_type', entry.actionType, 50),
                database_1.p.varchar('resource_type', entry.resourceType ?? null, 50),
                database_1.p.uuid('resource_id', entry.resourceId ?? null),
                database_1.p.text('new_values', entry.newValues ? JSON.stringify(entry.newValues) : null),
                database_1.p.varchar('ip_address', entry.ipAddress, 45),
                database_1.p.varchar('user_agent', entry.userAgent ?? null, 500),
            ]);
        }
        catch (err) {
            logger_1.logger.error('Gagal menulis audit log', err, { actionType: entry.actionType });
        }
    }
    /** Catat upaya akses ditolak (BR-31, ERR-AUTH-03). */
    async catatAksesDitolak(req, requiredRoles) {
        await this.tulisAuditLog({
            adminId: req.user?.adminId ?? null,
            adminUsername: req.user?.username ?? 'unknown',
            actionType: 'ACCESS_DENIED',
            resourceType: 'Akses',
            newValues: { method: req.method, path: req.originalUrl.split('?')[0], required_roles: requiredRoles },
            ipAddress: req.clientIp,
            userAgent: req.userAgent,
        });
    }
    // ---------------------------------------------------------------------------
    // Daftar audit log (FSD-2.13)
    // ---------------------------------------------------------------------------
    async listAuditLogs(query) {
        const where = [];
        const params = [];
        if (query.rentang_tanggal.awal) {
            where.push('created_at >= @awal');
            params.push(database_1.p.timestamptz('awal', (0, date_1.wibDayStart)(query.rentang_tanggal.awal)));
        }
        if (query.rentang_tanggal.akhir) {
            where.push('created_at < @akhir');
            params.push(database_1.p.timestamptz('akhir', (0, date_1.wibNextDayStart)(query.rentang_tanggal.akhir)));
        }
        if (query.nama_pengguna) {
            where.push(`LOWER(admin_username) LIKE LOWER(@nama) ESCAPE '!'`);
            params.push(database_1.p.varchar('nama', `%${(0, sanitizer_1.escapeLike)(query.nama_pengguna)}%`, 60));
        }
        if (query.jenis_tindakan) {
            where.push(ACTION_PREDICATES[query.jenis_tindakan]);
        }
        const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
        const count = await (0, database_1.runQuery)(`SELECT COUNT(*) AS total FROM dbo.v_audit_detail ${whereSql}`, params);
        const total = count.recordset[0]?.total ?? 0;
        const rows = await (0, database_1.runQuery)(`SELECT log_id, created_at, admin_username, action_type, resource_type, resource_id,
              old_values, new_values, ip_address, user_agent
         FROM dbo.v_audit_detail
         ${whereSql}
        ORDER BY created_at DESC, log_id
       OFFSET @offset ROWS FETCH NEXT @limit ROWS ONLY`, [...params, database_1.p.int('offset', (0, response_1.offsetOf)(query.page, query.per_page)), database_1.p.int('limit', query.per_page)]);
        return {
            data: rows.recordset.map((r) => ({
                log_id: r.log_id,
                nama_pengguna: r.admin_username,
                action_type: r.action_type,
                resource_type: r.resource_type,
                resource_id: r.resource_id,
                old_values: parseJson(r.old_values),
                new_values: parseJson(r.new_values),
                ip_address: r.ip_address,
                user_agent: r.user_agent,
                perangkat: (0, user_agent_1.parseUserAgent)(r.user_agent),
                created_at: r.created_at.toISOString(),
            })),
            meta: (0, response_1.buildMeta)(query.page, query.per_page, total),
        };
    }
}
exports.AuditLogService = AuditLogService;
const auditLogService = new AuditLogService();
exports.tulisAuditLog = auditLogService.tulisAuditLog.bind(auditLogService);
exports.catatAksesDitolak = auditLogService.catatAksesDitolak.bind(auditLogService);
exports.listAuditLogs = auditLogService.listAuditLogs.bind(auditLogService);
//# sourceMappingURL=audit.service.js.map