"use strict";
var __createBinding = (this && this.__createBinding) || (Object.create ? (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    var desc = Object.getOwnPropertyDescriptor(m, k);
    if (!desc || ("get" in desc ? !m.__esModule : desc.writable || desc.configurable)) {
      desc = { enumerable: true, get: function() { return m[k]; } };
    }
    Object.defineProperty(o, k2, desc);
}) : (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    o[k2] = m[k];
}));
var __setModuleDefault = (this && this.__setModuleDefault) || (Object.create ? (function(o, v) {
    Object.defineProperty(o, "default", { enumerable: true, value: v });
}) : function(o, v) {
    o["default"] = v;
});
var __importStar = (this && this.__importStar) || (function () {
    var ownKeys = function(o) {
        ownKeys = Object.getOwnPropertyNames || function (o) {
            var ar = [];
            for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k)) ar[ar.length] = k;
            return ar;
        };
        return ownKeys(o);
    };
    return function (mod) {
        if (mod && mod.__esModule) return mod;
        var result = {};
        if (mod != null) for (var k = ownKeys(mod), i = 0; i < k.length; i++) if (k[i] !== "default") __createBinding(result, mod, k[i]);
        __setModuleDefault(result, mod);
        return result;
    };
})();
Object.defineProperty(exports, "__esModule", { value: true });
exports.labaRugi = labaRugi;
exports.levelUtang = levelUtang;
exports.exportPdf = exportPdf;
const error_codes_1 = require("../../constants/error-codes");
const logger_1 = require("../../utils/logger");
const response_1 = require("../../utils/response");
const laporanService = __importStar(require("./laporan.service"));
const pdf_generator_service_1 = require("./pdf-generator.service");
async function labaRugi(req, res) {
    const { bulan, tahun } = req.validated.query;
    const { ada_transaksi, ...data } = await laporanService.getLabaRugi(bulan, tahun);
    (0, response_1.sendSuccess)(res, data, ada_transaksi ? 'Laporan laba/rugi berhasil dimuat' : 'Belum ada transaksi tercatat pada bulan ini');
}
async function levelUtang(req, res) {
    const { level, page, per_page } = req.validated.query;
    const { data, meta } = await laporanService.listLevelUtang(level, page, per_page);
    (0, response_1.sendPaginated)(res, data, meta, data.length === 0 && !level
        ? 'Belum ada data piutang pelanggan untuk dianalisis'
        : 'Laporan level utang berhasil dimuat');
}
/** FSD-2.11: PDF dibuat penuh di memori dulu, sehingga kegagalan menghasilkan JSON error (bukan file rusak). */
async function exportPdf(req, res) {
    if (!req.user)
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    const { jenis } = req.validated.params;
    const query = req.validated.query;
    let buffer;
    let filename;
    if (jenis === 'laba-rugi') {
        if (query.bulan === undefined)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_REQUIRED, 'Pilih bulan laporan yang valid');
        if (query.tahun === undefined)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.VAL_REQUIRED, 'Pilih tahun laporan yang valid');
        const data = await laporanService.getLabaRugi(query.bulan, query.tahun);
        try {
            buffer = await (0, pdf_generator_service_1.generateLabaRugiPdf)(data, req.user.fullName);
        }
        catch (err) {
            logger_1.logger.error('Gagal membuat PDF laba/rugi', err);
            throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_PDF, undefined, { cause: err });
        }
        filename = `laporan-laba-rugi-${query.tahun}-${String(query.bulan).padStart(2, '0')}.pdf`;
    }
    else {
        const rows = await laporanService.listAllLevelUtang(query.level);
        try {
            buffer = await (0, pdf_generator_service_1.generateLevelUtangPdf)(rows, req.user.fullName, query.level);
        }
        catch (err) {
            logger_1.logger.error('Gagal membuat PDF level utang', err);
            throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_PDF, undefined, { cause: err });
        }
        filename = 'laporan-level-utang.pdf';
    }
    res
        .status(200)
        .set({
        'Content-Type': 'application/pdf',
        'Content-Disposition': `attachment; filename="${filename}"`,
        'Content-Length': String(buffer.length),
        'Cache-Control': 'no-store',
    })
        .end(buffer);
}
//# sourceMappingURL=laporan.controller.js.map