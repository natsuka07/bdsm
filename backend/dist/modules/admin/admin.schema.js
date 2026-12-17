"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.updateRoleBody = exports.createAdminBody = exports.listAdminsQuery = exports.adminIdParams = void 0;
const zod_1 = require("zod");
const roles_1 = require("../../constants/roles");
const validate_1 = require("../../middlewares/validate");
const roleEnum = zod_1.z.enum(roles_1.ASSIGNABLE_ROLES, {
    errorMap: () => ({ message: 'Role harus Pemilik, Admin, atau Kasir' }),
});
exports.adminIdParams = zod_1.z.object({ id: (0, validate_1.zUuid)('ID admin tidak valid') });
exports.listAdminsQuery = zod_1.z.object(validate_1.paginationShape);
exports.createAdminBody = zod_1.z.object({
    username: zod_1.z
        .string({ required_error: 'Username wajib diisi', invalid_type_error: 'Username wajib diisi' })
        .trim()
        .min(3, 'Username minimal 3 karakter')
        .max(50, 'Username maksimal 50 karakter')
        .regex(/^[A-Za-z0-9._-]+$/, 'Username hanya boleh huruf, angka, titik, garis bawah, dan tanda hubung'),
    password: zod_1.z
        .string({ required_error: 'Password wajib diisi', invalid_type_error: 'Password wajib diisi' })
        .min(8, 'Password minimal 8 karakter')
        // bcrypt hanya memakai 72 byte pertama
        .refine((v) => Buffer.byteLength(v, 'utf8') <= 72, { message: 'Password maksimal 72 byte' }),
    full_name: (0, validate_1.zText)('Nama lengkap wajib diisi (maks. 100 karakter)', 100),
    role: roleEnum,
});
exports.updateRoleBody = zod_1.z.object({ role: roleEnum });
//# sourceMappingURL=admin.schema.js.map