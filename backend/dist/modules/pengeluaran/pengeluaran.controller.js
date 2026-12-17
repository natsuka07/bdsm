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
const error_codes_1 = require("../../constants/error-codes");
const response_1 = require("../../utils/response");
const pengeluaranService = __importStar(require("./pengeluaran.service"));
async function list(req, res) {
    const { data, meta } = await pengeluaranService.listPengeluaran(req.validated.query);
    (0, response_1.sendPaginated)(res, data, meta, 'Daftar pengeluaran berhasil dimuat');
}
async function detail(req, res) {
    const data = await pengeluaranService.getPengeluaranDetail(req.validated.params.id);
    (0, response_1.sendSuccess)(res, data, 'Detail pengeluaran berhasil dimuat');
}
async function create(req, res) {
    if (!req.user)
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    const data = await pengeluaranService.createPengeluaran(req.validated.body, req.user.adminId, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, data, 'Pengeluaran berhasil dicatat', 201);
}
async function update(req, res) {
    if (!req.user)
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    const data = await pengeluaranService.updatePengeluaran(req.validated.params.id, req.validated.body, req.user.adminId, req.user.username, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, data, 'Pengeluaran berhasil diperbarui');
}
async function remove(req, res) {
    if (!req.user)
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    const data = await pengeluaranService.deletePengeluaran(req.validated.params.id, req.user.adminId, req.user.username, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, data, 'Pengeluaran berhasil dihapus');
}
//# sourceMappingURL=pengeluaran.controller.js.map