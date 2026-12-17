"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.checkRole = void 0;
const error_codes_1 = require("../constants/error-codes");
const audit_service_1 = require("../modules/audit-log/audit.service");
/**
 * RBAC (AC-07): dipasang SETELAH authenticate. Role di req.user berasal dari database,
 * bukan dari token, sehingga perubahan role langsung berlaku.
 * Akses ditolak -> 403 ERR-AUTH-03 dan dicatat ke audit log.
 */
const checkRole = (...allowed) => async (req, _res, next) => {
    if (!req.user)
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    if (!allowed.includes(req.user.role)) {
        await (0, audit_service_1.catatAksesDitolak)(req, allowed);
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_FORBIDDEN);
    }
    next();
};
exports.checkRole = checkRole;
//# sourceMappingURL=authorize.js.map