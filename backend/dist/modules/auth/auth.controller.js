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
exports.login = login;
exports.forgotPassword = forgotPassword;
exports.resetPassword = resetPassword;
exports.logout = logout;
exports.session = session;
const error_codes_1 = require("../../constants/error-codes");
const response_1 = require("../../utils/response");
const authService = __importStar(require("./auth.service"));
async function login(req, res) {
    const { username, password } = req.validated.body;
    const result = await authService.login(username, password, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, result, 'Login berhasil');
}
async function forgotPassword(req, res) {
    const body = req.validated.body;
    const result = await authService.forgotPassword(body, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, result, `Kode reset password telah dikirim ke email pemilik (${result.masked_email}).`);
}
async function resetPassword(req, res) {
    const body = req.validated.body;
    await authService.resetPassword(body, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, null, 'Password berhasil direset. Silakan login dengan password baru Anda.');
}
async function logout(req, res) {
    if (!req.user)
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    await authService.logout(req.user, req.clientIp, req.userAgent);
    (0, response_1.sendSuccess)(res, null, 'Logout berhasil');
}
async function session(req, res) {
    if (!req.user)
        throw new error_codes_1.AppError(error_codes_1.ERRORS.AUTH_REQUIRED);
    (0, response_1.sendSuccess)(res, {
        admin_id: req.user.adminId,
        username: req.user.username,
        full_name: req.user.fullName,
        role: req.user.role,
    }, 'Sesi aktif');
}
//# sourceMappingURL=auth.controller.js.map