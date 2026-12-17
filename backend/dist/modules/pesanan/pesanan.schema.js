"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.catatPembayaranBody = exports.listPesananQuery = exports.pesananIdParams = exports.updatePesananBody = exports.createPesananBody = void 0;
const zod_1 = require("zod");
const error_codes_1 = require("../../constants/error-codes");
const validate_1 = require("../../middlewares/validate");
const itemSchema = zod_1.z.object({
    rincian_pesanan: (0, validate_1.zText)('Rincian pesanan wajib diisi (maks. 200 karakter)', 200, { multiline: true }),
    kuantitas: zod_1.z
        .number({
        required_error: 'Kuantitas harus berupa bilangan bulat lebih dari 0',
        invalid_type_error: 'Kuantitas harus berupa bilangan bulat lebih dari 0',
    })
        .int({ message: error_codes_1.ERRORS.VAL_QTY.message })
        .superRefine((v, ctx) => {
        if (v <= 0) {
            ctx.addIssue({
                code: zod_1.z.ZodIssueCode.custom,
                message: error_codes_1.ERRORS.VAL_QTY.message,
                params: { code: error_codes_1.ERRORS.VAL_QTY.code },
            });
        }
    }),
    harga_per_item: (0, validate_1.zMoney)({
        required: 'Harga per item wajib diisi',
        min: 'positive',
        negative: { message: error_codes_1.ERRORS.VAL_NEGATIVE.message, code: error_codes_1.ERRORS.VAL_NEGATIVE.code },
        zero: { message: 'Harga per item harus lebih dari Rp 0', code: error_codes_1.ERRORS.VAL_NEGATIVE.code },
    }),
});
/**
 * POST /pesanan (TSD 3.3e). Body memakai array `items` (1 atau lebih item berbeda
 * dalam satu pesanan) yang diteruskan ke sp_catat_pesanan_baru sebagai JSON.
 */
exports.createPesananBody = zod_1.z.object({
    nama_customer: (0, validate_1.zText)('Nama pelanggan wajib diisi (maks. 100 karakter)', 100),
    no_kontak: (0, validate_1.zPhone)('Nomor kontak wajib diisi dengan benar'),
    items: zod_1.z
        .array(itemSchema, {
        required_error: 'Rincian pesanan wajib diisi',
        invalid_type_error: 'Rincian pesanan wajib diisi',
    })
        .min(1, 'Minimal satu item pesanan wajib diisi')
        .max(50, 'Maksimal 50 item per pesanan'),
    dp: (0, validate_1.zMoney)({
        required: 'DP harus berupa angka',
        min: 'nonnegative',
        negative: { message: error_codes_1.ERRORS.VAL_NEGATIVE.message, code: error_codes_1.ERRORS.VAL_NEGATIVE.code },
    }).default(0),
    tenggat: (0, validate_1.zDate)('Tenggat pesanan wajib diisi dengan tanggal yang valid'),
});
exports.updatePesananBody = zod_1.z.object({
    nama_customer: (0, validate_1.zText)('Nama pelanggan wajib diisi (maks. 100 karakter)', 100),
    no_kontak: (0, validate_1.zPhone)('Nomor kontak wajib diisi dengan benar'),
    items: zod_1.z
        .array(itemSchema, {
        required_error: 'Rincian pesanan wajib diisi',
        invalid_type_error: 'Rincian pesanan wajib diisi',
    })
        .min(1, 'Minimal satu item pesanan wajib diisi')
        .max(50, 'Maksimal 50 item per pesanan'),
    tenggat: (0, validate_1.zDate)('Tenggat pesanan wajib diisi dengan tanggal yang valid'),
});
exports.pesananIdParams = zod_1.z.object({ id: (0, validate_1.zUuid)('ID pesanan tidak valid') });
exports.listPesananQuery = zod_1.z.object({
    search: (0, validate_1.zOptionalText)('Kata kunci pencarian tidak valid', 100),
    status_pesanan: zod_1.z.preprocess((v) => (v === '' ? undefined : v), zod_1.z.enum(['Belum Lunas', 'Lunas'], { errorMap: () => ({ message: 'Status pesanan tidak valid' }) }).optional()),
    ...validate_1.paginationShape,
});
exports.catatPembayaranBody = zod_1.z.object({
    tanggal_bayar: (0, validate_1.zDate)('Tanggal bayar wajib diisi'),
    jumlah: (0, validate_1.zMoney)({
        required: 'Jumlah bayar wajib diisi',
        min: 'positive',
        negative: { message: 'Nominal pembayaran harus lebih besar dari Rp 0.', code: error_codes_1.ERRORS.VAL_NOMINAL.code },
    }),
    jenis_pembayaran: zod_1.z.enum(['DP', 'Cicilan', 'Pelunasan'], {
        errorMap: () => ({ message: 'Pilih jenis pembayaran yang valid' }),
    }),
});
//# sourceMappingURL=pesanan.schema.js.map