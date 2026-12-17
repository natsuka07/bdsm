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
exports.list = list;
exports.detail = detail;
exports.create = create;
exports.update = update;
exports.remove = remove;
exports.catatPembayaran = catatPembayaran;
exports.cetakNota = cetakNota;
const error_codes_1 = require("../../constants/error-codes");
const logger_1 = require("../../utils/logger");
const response_1 = require("../../utils/response");
const pdf_generator_service_1 = require("../laporan/pdf-generator.service");
const pesananService = __importStar(require("./pesanan.service"));
function requireUser(req) {
    if (!req.user)
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    return req.user;
}
async function list(req, res) {
    const { data, meta } = await pesananService.listPesanan(req.validated.query);
    (0, response_1.sendPaginated)(res, data, meta, data.length === 0 ? 'Belum ada data pesanan.' : 'Daftar pesanan berhasil dimuat');
}
async function detail(req, res) {
    const data = await pesananService.getPesananDetail(req.validated.params.id);
    (0, response_1.sendSuccess)(res, data, 'Detail pesanan berhasil dimuat');
}
async function create(req, res) {
    const user = requireUser(req);
    const data = await pesananService.createPesanan(req.validated.body, user.adminId, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, data, 'Pesanan berhasil dibuat', 201);
}
async function update(req, res) {
    requireUser(req);
    const data = await pesananService.updatePesanan(req.validated.params.id, req.validated.body, req.dbContext);
    (0, response_1.sendSuccess)(res, data, 'Pesanan berhasil diperbarui');
}
async function remove(req, res) {
    const user = requireUser(req);
    const data = await pesananService.deletePesanan(req.validated.params.id, user.adminId, user.username, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, data, 'Pesanan berhasil dihapus');
}
async function catatPembayaran(req, res) {
    const user = requireUser(req);
    const data = await pesananService.catatPembayaran(req.validated.params.id, req.validated.body, user.adminId, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, data, 'Pembayaran berhasil dicatat');
}
async function cetakNota(req, res) {
    const user = requireUser(req);
    const detail = await pesananService.getPesananDetail(req.validated.params.id);
    const customer = detail.customer;
    const notaData = {
        no_pesanan: String(detail.no_pesanan ?? ''),
        tanggal_masuk: String(detail.tanggal_masuk ?? ''),
        tenggat: String(detail.tenggat ?? ''),
        nama_customer: customer?.nama_customer ?? String(detail.nama_customer ?? ''),
        no_kontak: customer?.no_kontak ?? '',
        dicatat_oleh: String(detail.dicatat_oleh ?? user.fullName),
        harga_total: Number(detail.harga_total ?? 0),
        total_dibayar: Number(detail.total_dibayar ?? 0),
        sisa_piutang: Number(detail.sisa_piutang ?? 0),
        status_pesanan: String(detail.status_pesanan ?? ''),
        items: detail.items ?? [],
    };
    let buffer;
    try {
        buffer = await (0, pdf_generator_service_1.generateNotaPdf)(notaData, user.fullName);
    }
    catch (err) {
        logger_1.logger.error('Gagal membuat PDF nota pesanan', err);
        throw new error_codes_1.AppError(error_codes_1.ERRORS.SYS_PDF, undefined, { cause: err });
    }
    const safeNo = notaData.no_pesanan.replace(/[^a-zA-Z0-9_-]/g, '-') || 'pesanan';
    res
        .status(200)
        .set({
        'Content-Type': 'application/pdf',
        'Content-Disposition': `attachment; filename="nota-${safeNo}.pdf"`,
        'Content-Length': String(buffer.length),
        'Cache-Control': 'no-store',
    })
        .end(buffer);
}
//# sourceMappingURL=pesanan.controller.js.map