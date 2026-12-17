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
exports.updateRole = updateRole;
const response_1 = require("../../utils/response");
const adminService = __importStar(require("./admin.service"));
async function list(req, res) {
    const { data, meta } = await adminService.listAdmins(req.validated.query);
    (0, response_1.sendPaginated)(res, data, meta, 'Daftar admin berhasil dimuat');
}
async function detail(req, res) {
    const data = await adminService.getAdmin(req, req.validated.params.id);
    (0, response_1.sendSuccess)(res, data, 'Detail admin berhasil dimuat');
}
async function create(req, res) {
    const data = await adminService.createAdmin(req, req.validated.body);
    (0, response_1.sendSuccess)(res, data, 'Admin berhasil dibuat', 201);
}
async function updateRole(req, res) {
    const { role } = req.validated.body;
    const data = await adminService.updateRole(req, req.validated.params.id, role);
    (0, response_1.sendSuccess)(res, data, 'Role berhasil diubah');
}
//# sourceMappingURL=admin.controller.js.map