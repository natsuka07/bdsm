"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
const express_1 = require("express");
const authenticate_1 = require("../middlewares/authenticate");
const health_controller_1 = require("../modules/health/health.controller");
const admin_routes_1 = __importDefault(require("../modules/admin/admin.routes"));
const auth_routes_1 = __importDefault(require("../modules/auth/auth.routes"));
const pesanan_routes_1 = __importDefault(require("../modules/pesanan/pesanan.routes"));
const audit_routes_1 = __importDefault(require("../modules/audit-log/audit.routes"));
const dashboard_routes_1 = __importDefault(require("../modules/dashboard/dashboard.routes"));
const laporan_routes_1 = __importDefault(require("../modules/laporan/laporan.routes"));
const pengeluaran_routes_1 = __importDefault(require("../modules/pengeluaran/pengeluaran.routes"));
const piutang_routes_1 = __importDefault(require("../modules/piutang/piutang.routes"));
const transaksi_routes_1 = __importDefault(require("../modules/transaksi/transaksi.routes"));
/**
 * Seluruh endpoint di bawah /api/v1.
 * AC-04: kecuali /auth/login (public) dan /auth/logout (authenticate dipasang di router auth),
 * semua modul dilindungi authenticate di sini sehingga tidak ada modul yang bisa lupa memasangnya.
 * Pembatasan role (RBAC, AC-07) dipasang per route lewat checkRole di masing-masing modul.
 */
const router = (0, express_1.Router)();
router.use('/auth', auth_routes_1.default);
router.use('/admins', authenticate_1.authenticate, admin_routes_1.default);
router.use('/pesanan', authenticate_1.authenticate, pesanan_routes_1.default);
router.use('/dashboard', authenticate_1.authenticate, dashboard_routes_1.default);
router.use('/piutang', authenticate_1.authenticate, piutang_routes_1.default);
router.use('/riwayat-transaksi', authenticate_1.authenticate, transaksi_routes_1.default);
router.use('/pengeluaran', authenticate_1.authenticate, pengeluaran_routes_1.default);
router.use('/laporan', authenticate_1.authenticate, laporan_routes_1.default);
// TSD 3.2 menulis /admin/audit-logs, TSD 3.3 menulis /audit-logs: keduanya masuk.
router.use(['/audit-logs', '/admin/audit-logs'], authenticate_1.authenticate, audit_routes_1.default);
router.get('/health', health_controller_1.getSystemHealth);
exports.default = router;
//# sourceMappingURL=index.js.map