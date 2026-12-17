"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.listAuditLogsQuery = exports.JENIS_TINDAKAN = void 0;
const zod_1 = require("zod");
const error_codes_1 = require("../../constants/error-codes");
const date_1 = require("../../utils/date");
const validate_1 = require("../../middlewares/validate");
exports.JENIS_TINDAKAN = ['Tambah', 'Edit', 'Hapus', 'Login', 'Logout', 'AksesDitolak'];
const RENTANG_MESSAGE = 'Rentang tanggal tidak valid';
/**
 * rentang_tanggal = "YYYY-MM-DD,YYYY-MM-DD" (salah satu sisi boleh kosong).
 * Hasil: { awal?, akhir? } dalam format YYYY-MM-DD.
 */
const rentangTanggal = zod_1.z
    .preprocess((v) => (typeof v === 'string' && v.trim() === '' ? undefined : v), zod_1.z.string().optional())
    .transform((value, ctx) => {
    if (value === undefined)
        return {};
    const parts = value.split(',').map((s) => s.trim());
    if (parts.length > 2) {
        ctx.addIssue({ code: zod_1.z.ZodIssueCode.custom, message: RENTANG_MESSAGE, params: { code: error_codes_1.ERRORS.VAL_DATE_RANGE.code } });
        return zod_1.z.NEVER;
    }
    const [awal, akhir] = [parts[0] || undefined, parts[1] || undefined];
    for (const d of [awal, akhir]) {
        if (d !== undefined && !(0, date_1.isValidDateString)(d)) {
            ctx.addIssue({ code: zod_1.z.ZodIssueCode.custom, message: RENTANG_MESSAGE, params: { code: error_codes_1.ERRORS.VAL_DATE_RANGE.code } });
            return zod_1.z.NEVER;
        }
    }
    if (awal && akhir && awal > akhir) {
        ctx.addIssue({ code: zod_1.z.ZodIssueCode.custom, message: RENTANG_MESSAGE, params: { code: error_codes_1.ERRORS.VAL_DATE_RANGE.code } });
        return zod_1.z.NEVER;
    }
    return { ...(awal !== undefined && { awal }), ...(akhir !== undefined && { akhir }) };
});
exports.listAuditLogsQuery = zod_1.z.object({
    rentang_tanggal: rentangTanggal,
    nama_pengguna: (0, validate_1.zOptionalText)('Pilih pengguna yang valid', 50),
    jenis_tindakan: zod_1.z.preprocess((v) => (v === '' ? undefined : v), zod_1.z.enum(exports.JENIS_TINDAKAN, { errorMap: () => ({ message: 'Pilih jenis tindakan yang tersedia' }) }).optional()),
    ...validate_1.paginationShape,
});
//# sourceMappingURL=audit.schema.js.map