"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.listTransaksiQuery = void 0;
const zod_1 = require("zod");
const error_codes_1 = require("../../constants/error-codes");
const validate_1 = require("../../middlewares/validate");
/** FSD-2.6 / BR-16: kata kunci, tanggal awal, tanggal akhir; awal tidak boleh melebihi akhir. */
exports.listTransaksiQuery = zod_1.z
    .object({
    keyword: (0, validate_1.zOptionalText)('Kata kunci pencarian tidak valid', 100),
    tanggal_awal: (0, validate_1.zOptionalDate)('Tanggal awal tidak valid'),
    tanggal_akhir: (0, validate_1.zOptionalDate)('Tanggal akhir tidak valid'),
    ...validate_1.paginationShape,
})
    .superRefine((v, ctx) => {
    if (v.tanggal_awal && v.tanggal_akhir && v.tanggal_awal > v.tanggal_akhir) {
        const params = { code: error_codes_1.ERRORS.VAL_DATE_RANGE.code };
        ctx.addIssue({
            code: zod_1.z.ZodIssueCode.custom,
            path: ['tanggal_awal'],
            message: 'Tanggal awal tidak boleh melebihi tanggal akhir',
            params,
        });
        ctx.addIssue({
            code: zod_1.z.ZodIssueCode.custom,
            path: ['tanggal_akhir'],
            message: 'Tanggal akhir tidak boleh sebelum tanggal awal',
            params,
        });
    }
});
//# sourceMappingURL=transaksi.schema.js.map