"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.exportQuery = exports.exportParams = exports.levelUtangQuery = exports.labaRugiQuery = exports.LEVEL_UTANG = void 0;
const zod_1 = require("zod");
const validate_1 = require("../../middlewares/validate");
exports.LEVEL_UTANG = ['Rendah', 'Sedang', 'Tinggi', 'Kritis'];
const bulan = zod_1.z.coerce
    .number({ invalid_type_error: 'Pilih bulan laporan yang valid', required_error: 'Pilih bulan laporan yang valid' })
    .int('Pilih bulan laporan yang valid')
    .min(1, 'Pilih bulan laporan yang valid')
    .max(12, 'Pilih bulan laporan yang valid');
const tahun = zod_1.z.coerce
    .number({ invalid_type_error: 'Pilih tahun laporan yang valid', required_error: 'Pilih tahun laporan yang valid' })
    .int('Pilih tahun laporan yang valid')
    .min(2000, 'Pilih tahun laporan yang valid')
    .max(2100, 'Pilih tahun laporan yang valid');
const levelFilter = zod_1.z.preprocess((v) => (v === '' ? undefined : v), zod_1.z.enum(exports.LEVEL_UTANG, { errorMap: () => ({ message: 'Pilih level utang yang tersedia' }) }).optional());
exports.labaRugiQuery = zod_1.z.object({ bulan, tahun });
exports.levelUtangQuery = zod_1.z.object({ level: levelFilter, ...validate_1.paginationShape });
exports.exportParams = zod_1.z.object({
    jenis: zod_1.z.enum(['laba-rugi', 'level-utang'], {
        errorMap: () => ({ message: 'Jenis laporan tidak valid' }),
    }),
});
/** bulan/tahun hanya wajib untuk laba-rugi; dicek di controller. level dipakai untuk level-utang. */
exports.exportQuery = zod_1.z.object({
    bulan: zod_1.z.preprocess((v) => (v === '' ? undefined : v), bulan.optional()),
    tahun: zod_1.z.preprocess((v) => (v === '' ? undefined : v), tahun.optional()),
    level: levelFilter,
});
//# sourceMappingURL=laporan.schema.js.map