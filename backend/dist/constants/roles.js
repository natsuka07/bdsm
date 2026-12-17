"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.ROLE_TIER = exports.ASSIGNABLE_ROLES = exports.ROLES = void 0;
exports.isRole = isRole;
/**
 * Role aplikasi. Nilai string sama persis dengan kolom admins.role dan payload JWT.
 *   Pemilik = tier SuperAdmin, Admin = tier Admin, Kasir = tier Kasir, User = tier User (belum punya akses).
 * CHECK constraint di tabel admins mengizinkan 'Pemilik', 'Admin', dan 'Kasir'.
 */
exports.ROLES = {
    PEMILIK: 'Pemilik',
    ADMIN: 'Admin',
    KASIR: 'Kasir',
    USER: 'User',
};
/** Role yang boleh tersimpan di tabel admins. */
exports.ASSIGNABLE_ROLES = [exports.ROLES.PEMILIK, exports.ROLES.ADMIN, exports.ROLES.KASIR];
exports.ROLE_TIER = {
    Pemilik: 'SuperAdmin',
    Admin: 'Admin',
    Kasir: 'Kasir',
    User: 'User',
};
function isRole(value) {
    return value === exports.ROLES.PEMILIK || value === exports.ROLES.ADMIN || value === exports.ROLES.KASIR || value === exports.ROLES.USER;
}
//# sourceMappingURL=roles.js.map