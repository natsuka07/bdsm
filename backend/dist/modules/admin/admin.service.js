"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.updateRole = exports.createAdmin = exports.getAdmin = exports.listAdmins = exports.AdminService = void 0;
const database_1 = require("../../config/database");
const error_codes_1 = require("../../constants/error-codes");
const roles_1 = require("../../constants/roles");
const password_1 = require("../../utils/password");
const response_1 = require("../../utils/response");
const audit_service_1 = require("../audit-log/audit.service");
// password_hash TIDAK pernah ikut dipilih untuk respons.
const ADMIN_COLUMNS = 'admin_id, username, full_name, role, is_active, last_login_at, created_at';
function toDto(row) {
    return {
        admin_id: row.admin_id,
        username: row.username,
        full_name: row.full_name,
        role: row.role,
        is_active: Boolean(row.is_active),
        last_login_at: row.last_login_at ? row.last_login_at.toISOString() : null,
        created_at: row.created_at.toISOString(),
    };
}
class AdminService {
    async listAdmins(query) {
        const count = await (0, database_1.runQuery)('SELECT COUNT(*) AS total FROM dbo.admins');
        const rows = await (0, database_1.runQuery)(`SELECT ${ADMIN_COLUMNS} FROM dbo.admins
        ORDER BY created_at ASC, admin_id
       OFFSET @offset ROWS FETCH NEXT @limit ROWS ONLY`, [database_1.p.int('offset', (0, response_1.offsetOf)(query.page, query.per_page)), database_1.p.int('limit', query.per_page)]);
        return {
            data: rows.recordset.map(toDto),
            meta: (0, response_1.buildMeta)(query.page, query.per_page, count.recordset[0]?.total ?? 0),
        };
    }
    /** Pemilik boleh melihat semua admin; Admin hanya dirinya sendiri (prinsip least privilege). */
    async getAdmin(req, id) {
        const user = req.user;
        if (!user)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
        if (user.role !== roles_1.ROLES.PEMILIK && user.adminId.toLowerCase() !== id.toLowerCase()) {
            await (0, audit_service_1.catatAksesDitolak)(req, [roles_1.ROLES.PEMILIK]);
            throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_FORBIDDEN);
        }
        const r = await (0, database_1.runQuery)(`SELECT ${ADMIN_COLUMNS} FROM dbo.admins WHERE admin_id = @id`, [
            database_1.p.uuid('id', id),
        ]);
        const row = r.recordset[0];
        if (!row)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.NOT_FOUND_ADMIN);
        return toDto(row);
    }
    async createAdmin(req, body) {
        const passwordHash = await (0, password_1.hashPassword)(body.password);
        try {
            // Pakai variabel @new_id (bukan OUTPUT INSERTED tanpa INTO) karena dbo.admins memiliki trigger.
            const r = await (0, database_1.runQuery)(`DECLARE @new_id UNIQUEIDENTIFIER = NEWID();
         INSERT INTO dbo.admins (admin_id, username, password_hash, full_name, role)
         VALUES (@new_id, @username, @password_hash, @full_name, @role);
         SELECT @new_id AS admin_id;`, [
                database_1.p.varchar('username', body.username, 50),
                database_1.p.varchar('password_hash', passwordHash, 255),
                database_1.p.varchar('full_name', body.full_name, 100),
                database_1.p.varchar('role', body.role, 20),
            ], req.dbContext);
            const adminId = r.recordset[0]?.admin_id;
            if (!adminId)
                throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_DATABASE);
            await (0, audit_service_1.tulisAuditLog)({
                adminId: req.user?.adminId ?? null,
                adminUsername: req.user?.username ?? 'unknown',
                actionType: 'ADMIN_CREATED',
                resourceType: 'admins',
                resourceId: adminId,
                newValues: { username: body.username, full_name: body.full_name, role: body.role },
                ipAddress: req.clientIp,
                userAgent: req.userAgent,
            });
            return { admin_id: adminId, username: body.username, full_name: body.full_name, role: body.role };
        }
        catch (err) {
            if ((0, error_codes_1.isUniqueViolation)(err))
                throw new error_codes_1.AppError(error_codes_1.ERRORS.CONFLICT_USERNAME);
            throw err;
        }
    }
    async updateRole(req, id, role) {
        const current = await (0, database_1.runQuery)(`SELECT ${ADMIN_COLUMNS} FROM dbo.admins WHERE admin_id = @id`, [
            database_1.p.uuid('id', id),
        ]);
        const target = current.recordset[0];
        if (!target)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.NOT_FOUND_ADMIN);
        if (target.role === role)
            return toDto(target); // tidak ada perubahan
        // Guard di dalam UPDATE: Pemilik aktif terakhir tidak boleh diturunkan menjadi role lain.
        const upd = await (0, database_1.runQuery)(`UPDATE dbo.admins SET role = @role
        WHERE admin_id = @id
          AND NOT (role = N'Pemilik' AND @role <> N'Pemilik' AND is_active = 1
                   AND (SELECT COUNT(*) FROM dbo.admins WHERE role = N'Pemilik' AND is_active = 1) <= 1)`, [database_1.p.uuid('id', id), database_1.p.varchar('role', role, 20)], req.dbContext);
        if (upd.rowCount === 0)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.CONFLICT_LAST_OWNER);
        await (0, audit_service_1.tulisAuditLog)({
            adminId: req.user?.adminId ?? null,
            adminUsername: req.user?.username ?? 'unknown',
            actionType: 'ROLE_CHANGED',
            resourceType: 'admins',
            resourceId: id,
            newValues: { username: target.username, previous_role: target.role, role },
            ipAddress: req.clientIp,
            userAgent: req.userAgent,
        });
        return toDto({ ...target, role });
    }
}
exports.AdminService = AdminService;
const adminService = new AdminService();
exports.listAdmins = adminService.listAdmins.bind(adminService);
exports.getAdmin = adminService.getAdmin.bind(adminService);
exports.createAdmin = adminService.createAdmin.bind(adminService);
exports.updateRole = adminService.updateRole.bind(adminService);
//# sourceMappingURL=admin.service.js.map