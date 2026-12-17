"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.listPiutangQuery = void 0;
const zod_1 = require("zod");
const validate_1 = require("../../middlewares/validate");
exports.listPiutangQuery = zod_1.z.object({
    search: (0, validate_1.zOptionalText)('Kata kunci pencarian tidak valid', 100),
    sort: zod_1.z.preprocess((v) => (v === '' ? undefined : v), zod_1.z
        .enum(['sisa_terbesar', 'tenggat_terdekat'], { errorMap: () => ({ message: 'Pengurutan tidak valid' }) })
        .default('sisa_terbesar')),
    ...validate_1.paginationShape,
});
//# sourceMappingURL=piutang.schema.js.map