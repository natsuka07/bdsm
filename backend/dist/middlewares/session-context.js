"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.sessionContext = void 0;
exports.buildDbContext = buildDbContext;
const user_agent_1 = require("../utils/user-agent");
function normalizeIp(raw) {
    if (!raw)
        return 'unknown';
    const ip = raw.startsWith('::ffff:') ? raw.slice(7) : raw;
    return ip.slice(0, 45);
}
/** Susun konteks DB dari request saat ini (dipanggil ulang setelah authenticate). */
function buildDbContext(req) {
    return {
        adminId: req.user?.adminId ?? null,
        adminUsername: req.user?.username ?? null,
        ipAddress: req.clientIp,
        userAgent: req.userAgent,
    };
}
/**
 * Menetapkan req.clientIp dan req.dbContext. Dipasang global; authenticate
 * memperbarui dbContext setelah identitas pengguna diketahui. Nilainya dikirim
 * ke konteks audit lewat runQuery(..., req.dbContext).
 */
const sessionContext = (req, _res, next) => {
    req.clientIp = normalizeIp(req.ip);
    req.userAgent = (0, user_agent_1.normalizeUserAgent)(req.headers['user-agent']);
    req.dbContext = buildDbContext(req);
    req.validated = {};
    next();
};
exports.sessionContext = sessionContext;
//# sourceMappingURL=session-context.js.map