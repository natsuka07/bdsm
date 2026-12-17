"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.updatePengeluaranBody = exports.createPengeluaranBody = exports.listPengeluaranQuery = exports.KATEGORI_PENGELUARAN = exports.pengeluaranIdParams = void 0;
const zod_1 = require("zod");
const error_codes_1 = require("../../constants/error-codes");
const validate_1 = require("../../middlewares/validate");
exports.pengeluaranIdParams = zod_1.z.object({ id: (0, validate_1.zUuid)('ID pengeluaran tidak valid') });
exports.KATEGORI_PENGELUARAN = ['Bahan Baku', 'Upah Jahit', 'Listrik', 'Lain-lain'];
exports.listPengeluaranQuery = zod_1.z.object(validate_1.paginationShape);
const pengeluaranItemSchema = zod_1.z
    .object({
    kategori_pengeluaran: zod_1.z.enum(exports.KATEGORI_PENGELUARAN, {
        errorMap: () => ({ message: 'Pilih kategori biaya yang valid' }),
    }),
    jumlah: (0, validate_1.zMoney)({
        required: 'Nominal pengeluaran wajib diisi dengan angka lebih dari 0.',
        min: 'positive',
        negative: { message: 'Nominal pengeluaran wajib diisi dengan angka lebih dari 0.', code: error_codes_1.ERRORS.VAL_NOMINAL.code },
    }),
    keterangan: (0, validate_1.zOptionalText)('Keterangan maksimal 255 karakter', 255, { multiline: true }),
})
    .superRefine((v, ctx) => {
    if (v.kategori_pengeluaran === 'Lain-lain' && !v.keterangan) {
        ctx.addIssue({
            code: zod_1.z.ZodIssueCode.custom,
            path: ['keterangan'],
            message: 'Keterangan wajib diisi untuk kategori Lain-lain (maks. 255 karakter)',
            params: { code: error_codes_1.ERRORS.VAL_NOTES_REQUIRED.code },
        });
    }
});
const singlePengeluaranBody = zod_1.z
    .object({
    tanggal_pengeluaran: (0, validate_1.zDate)('Tanggal pengeluaran wajib diisi'),
    kategori_pengeluaran: zod_1.z.enum(exports.KATEGORI_PENGELUARAN, {
        errorMap: () => ({ message: 'Pilih kategori biaya yang valid' }),
    }),
    jumlah: (0, validate_1.zMoney)({
        required: 'Nominal pengeluaran wajib diisi dengan angka lebih dari 0.',
        min: 'positive',
        negative: { message: 'Nominal pengeluaran wajib diisi dengan angka lebih dari 0.', code: error_codes_1.ERRORS.VAL_NOMINAL.code },
    }),
    keterangan: (0, validate_1.zOptionalText)('Keterangan maksimal 255 karakter', 255, { multiline: true }),
})
    .superRefine((v, ctx) => {
    if (v.kategori_pengeluaran === 'Lain-lain' && !v.keterangan) {
        ctx.addIssue({
            code: zod_1.z.ZodIssueCode.custom,
            path: ['keterangan'],
            message: 'Keterangan wajib diisi untuk kategori Lain-lain (maks. 255 karakter)',
            params: { code: error_codes_1.ERRORS.VAL_NOTES_REQUIRED.code },
        });
    }
});
const multiPengeluaranBody = zod_1.z.object({
    tanggal_pengeluaran: (0, validate_1.zDate)('Tanggal pengeluaran wajib diisi'),
    items: zod_1.z
        .array(pengeluaranItemSchema, {
        required_error: 'Minimal satu item pengeluaran wajib diisi',
        invalid_type_error: 'Daftar item pengeluaran tidak valid',
    })
        .min(1, 'Minimal satu item pengeluaran wajib diisi')
        .max(50, 'Maksimal 50 item pengeluaran sekaligus'),
});
/** POST /pengeluaran (TSD 3.3k, FSD-2.4, BR-11 s.d. BR-13) - mendukung single maupun multi-item. */
exports.createPengeluaranBody = zod_1.z.union([multiPengeluaranBody, singlePengeluaranBody]);
exports.updatePengeluaranBody = singlePengeluaranBody;
//# sourceMappingURL=pengeluaran.schema.js.map