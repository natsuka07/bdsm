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
const express_1 = require("express");
const roles_1 = require("../../constants/roles");
const authorize_1 = require("../../middlewares/authorize");
const validate_1 = require("../../middlewares/validate");
const controller = __importStar(require("./pesanan.controller"));
const pesanan_schema_1 = require("./pesanan.schema");
const router = (0, express_1.Router)();
const semuaRole = (0, authorize_1.checkRole)(roles_1.ROLES.PEMILIK, roles_1.ROLES.ADMIN, roles_1.ROLES.KASIR);
router.get('/', semuaRole, (0, validate_1.validate)({ query: pesanan_schema_1.listPesananQuery }), controller.list);
router.post('/', semuaRole, (0, validate_1.validate)({ body: pesanan_schema_1.createPesananBody }), controller.create);
router.get('/:id', semuaRole, (0, validate_1.validate)({ params: pesanan_schema_1.pesananIdParams }), controller.detail);
router.put('/:id', semuaRole, (0, validate_1.validate)({ params: pesanan_schema_1.pesananIdParams, body: pesanan_schema_1.updatePesananBody }), controller.update);
router.delete('/:id', (0, authorize_1.checkRole)(roles_1.ROLES.PEMILIK), (0, validate_1.validate)({ params: pesanan_schema_1.pesananIdParams }), controller.remove);
router.get('/:id/nota', semuaRole, (0, validate_1.validate)({ params: pesanan_schema_1.pesananIdParams }), controller.cetakNota);
router.post('/:id/pembayaran', semuaRole, (0, validate_1.validate)({ params: pesanan_schema_1.pesananIdParams, body: pesanan_schema_1.catatPembayaranBody }), controller.catatPembayaran);
exports.default = router;
//# sourceMappingURL=pesanan.routes.js.map