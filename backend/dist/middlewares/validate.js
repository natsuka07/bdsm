"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.validate = exports.paginationQuery = exports.paginationShape = exports.MAX_PER_PAGE = exports.DEFAULT_PER_PAGE = exports.MAX_RUPIAH = void 0;
exports.zText = zText;
exports.zOptionalText = zOptionalText;
exports.zPhone = zPhone;
exports.zDate = zDate;
exports.zOptionalDate = zOptionalDate;
exports.zMoney = zMoney;
exports.zUuid = zUuid;
const zod_1 = require("zod");
const error_codes_1 = require("../constants/error-codes");
const date_1 = require("../utils/date");
const sanitizer_1 = require("../utils/sanitizer");
/** Batas nominal: DECIMAL(12,2) menampung maksimal 9.999.999.999,99. */
exports.MAX_RUPIAH = 9_999_999_999;
exports.DEFAULT_PER_PAGE = 15;
exports.MAX_PER_PAGE = 100;
// ---------------------------------------------------------------------------
// Helper skema Zod yang dipakai semua modul
// ---------------------------------------------------------------------------
function addCodedIssue(ctx, message, code) {
    ctx.addIssue({ code: zod_1.z.ZodIssueCode.custom, message, params: { code } });
}
/** Teks wajib: disanitasi, tidak boleh kosong, dibatasi panjang. */
function zText(message, max, options = {}) {
    return zod_1.z
        .string({ required_error: message, invalid_type_error: message })
        .transform((v) => (0, sanitizer_1.sanitizeText)(v, options))
        .pipe(zod_1.z.string().min(1, message).max(max, message));
}
/** Teks opsional: string kosong dianggap tidak diisi. */
function zOptionalText(message, max, options = {}) {
    return zod_1.z.preprocess((v) => (typeof v === 'string' && v.trim() === '' ? undefined : v), zText(message, max, options).optional());
}
/** Nomor telepon disimpan sebagai teks; hanya angka dengan awalan + opsional. */
function zPhone(message) {
    return zod_1.z
        .string({ required_error: message, invalid_type_error: message })
        .transform((v) => (0, sanitizer_1.normalizePhone)(v.trim()))
        .pipe(zod_1.z.string().regex(/^\+?[0-9]{8,15}$/, message));
}
/** Tanggal 'YYYY-MM-DD' yang valid pada kalender. */
function zDate(message) {
    return zod_1.z
        .string({ required_error: message, invalid_type_error: message })
        .refine(date_1.isValidDateString, { message });
}
function zOptionalDate(message) {
    return zod_1.z.preprocess((v) => (v === '' ? undefined : v), zDate(message).optional());
}
/** Nominal Rupiah bilangan bulat dengan batas atas (TSD 6.1). */
function zMoney(o) {
    return zod_1.z
        .number({ required_error: o.required, invalid_type_error: o.required })
        .int({ message: 'Nominal harus berupa bilangan bulat' })
        .superRefine((v, ctx) => {
        if (v < 0)
            addCodedIssue(ctx, o.negative.message, o.negative.code);
        else if (v === 0 && o.min === 'positive') {
            const zero = o.zero ?? o.negative;
            addCodedIssue(ctx, zero.message, zero.code);
        }
        else if (v > exports.MAX_RUPIAH)
            addCodedIssue(ctx, error_codes_1.ERRORS.VAL_TOO_LARGE.message, error_codes_1.ERRORS.VAL_TOO_LARGE.code);
    });
}
function zUuid(message = 'ID tidak valid') {
    return zod_1.z.string({ required_error: message, invalid_type_error: message }).uuid(message);
}
/** ?page=1&per_page=15 (default 15, maksimum 100) - TSD 7.2 / AC-11. */
exports.paginationShape = {
    page: zod_1.z.coerce
        .number({ invalid_type_error: 'Nomor halaman tidak valid' })
        .int('Nomor halaman tidak valid')
        .min(1, 'Nomor halaman tidak valid')
        .default(1),
    per_page: zod_1.z.coerce
        .number({ invalid_type_error: 'Jumlah data per halaman tidak valid' })
        .int('Jumlah data per halaman tidak valid')
        .min(1, 'Jumlah data per halaman tidak valid')
        .max(exports.MAX_PER_PAGE, `Jumlah data per halaman maksimal ${exports.MAX_PER_PAGE}`)
        .default(exports.DEFAULT_PER_PAGE),
};
exports.paginationQuery = zod_1.z.object(exports.paginationShape);
function issueCode(issue) {
    const params = issue.params;
    return params?.code ?? error_codes_1.ERRORS.VAL_REQUIRED.code;
}
/**
 * Validasi params/query/body dengan Zod sebelum controller berjalan.
 * Hasil parse disimpan di req.validated (req.query read-only di Express 5).
 * Gagal -> 422 dengan kode dari issue pertama dan daftar detail per field.
 */
const validate = (schemas) => (req, _res, next) => {
    const failures = [];
    for (const key of ['params', 'query', 'body']) {
        const schema = schemas[key];
        if (!schema)
            continue;
        const result = schema.safeParse(req[key] ?? {});
        if (result.success) {
            req.validated[key] = result.data;
        }
        else {
            for (const issue of result.error.issues) {
                failures.push({ field: issue.path.join('.') || key, message: issue.message, code: issueCode(issue) });
            }
        }
    }
    const first = failures[0];
    if (first) {
        return next(new error_codes_1.AppError({ code: first.code, message: first.message, status: 422 }, first.message, { details: failures }));
    }
    next();
};
exports.validate = validate;
//# sourceMappingURL=validate.js.map