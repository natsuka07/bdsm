"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.authenticate = void 0;
const database_1 = require("../config/database");
const error_codes_1 = require("../constants/error-codes");
const roles_1 = require("../constants/roles");
const session_store_1 = require("../modules/auth/session-store");
const jwt_1 = require("../utils/jwt");
const session_context_1 = require("./session-context");
/**
 * Verifikasi JWT Bearer (HS256) + cek tabel revoked_tokens + akun masih aktif.
 * Semua kegagalan -> 401 ERR-AUTH-01 tanpa membocorkan penyebabnya (AC-04).
 */
const authenticate = async (req, _res, next) => {
    const header = req.headers.authorization;
    if (!header || !header.startsWith('Bearer '))
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    let payload;
    try {
        payload = (0, jwt_1.verifyToken)(header.slice(7).trim());
    }
    catch {
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    }
    const result = await (0, database_1.runQuery)(`SELECT a.admin_id, a.username, a.full_name, a.role, a.is_active,
            CASE WHEN EXISTS (SELECT 1 FROM dbo.revoked_tokens rt WHERE rt.jti = @jti) THEN 1 ELSE 0 END AS is_revoked
       FROM dbo.admins a
      WHERE a.admin_id = @admin_id`, [database_1.p.varchar('jti', payload.jti, 64), database_1.p.uuid('admin_id', payload.admin_id)]);
    const row = result.recordset[0];
    if (!row || !row.is_active || row.is_revoked === 1 || !(0, roles_1.isRole)(row.role)) {
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    }
    if (!(await (0, session_store_1.isSessionActive)(row.admin_id, payload.jti))) {
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_SESSION_REPLACED);
    }
    req.user = {
        adminId: row.admin_id,
        username: row.username,
        fullName: row.full_name,
        role: row.role,
        jti: payload.jti,
        exp: payload.exp,
    };
    req.dbContext = (0, session_context_1.buildDbContext)(req);
    next();
};
exports.authenticate = authenticate;
//# sourceMappingURL=authenticate.js.map