"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.PesananDetailService = exports.PesananAuditNotifier = exports.PesananCalculator = void 0;
const error_codes_1 = require("../../constants/error-codes");
const date_1 = require("../../utils/date");
const pesanan_detail_repository_1 = require("./pesanan-detail.repository");
/**
 * =========================================================================
 * [OOP: KOMPOSISI (COMPOSITION)]
 * Class internal helper untuk kalkulasi pesanan.
 * Class ini diinstansiasi langsung di dalam PesananDetailService (lifecycle
 * terikat erat dengan service - hubungan "part-of").
 * =========================================================================
 */
class PesananCalculator {
    // [OOP: ENKAPSULASI] - Property private disembunyikan dari akses luar
    minVal = 0;
    // Implementasi tunggal yang menangani kedua signature overload
    hitungSubtotal(arg1, arg2) {
        if (Array.isArray(arg1)) {
            return arg1.reduce((sum, item) => sum + item.jumlah * Number(item.harga_per_item), this.minVal);
        }
        return Math.max(this.minVal, arg1 * (arg2 ?? 0));
    }
    // [OOP: ENKAPSULASI LOGIKA]
    hitungSisaPiutang(hargaTotal, totalDibayar) {
        return Math.max(this.minVal, hargaTotal - totalDibayar);
    }
}
exports.PesananCalculator = PesananCalculator;
/**
 * =========================================================================
 * [OOP: ASOSIASI (ASSOCIATION)]
 * Class notifier audit independen.
 * Berhubungan dengan PesananDetailService melalui asosiasi "uses-a"
 * tanpa kepemilikan daur hidup (lifecycle).
 * =========================================================================
 */
class PesananAuditNotifier {
    notifyAccess(pesananId, action) {
        // Asosiasi: mencatat aktivitas pemanggilan pesanan
    }
}
exports.PesananAuditNotifier = PesananAuditNotifier;
class PesananDetailService {
    // [OOP: ENKAPSULASI] - Field-field private terlindungi
    repository;
    calculator;
    notifier;
    /**
     * [OOP: AGREGASI (AGGREGATION)]
     * Repository & Notifier diinjeksi via constructor (Dependency Injection).
     * Objek repository dan notifier dapat eksis secara independen di luar class ini.
     *
     * [OOP: KOMPOSISI (COMPOSITION)]
     * this.calculator diinstansiasi secara internal di dalam constructor.
     */
    constructor(repository = new pesanan_detail_repository_1.SqlPesananDetailRepository(), notifier = new PesananAuditNotifier()) {
        // 7. AGREGASI (has-a mandiri)
        this.repository = repository;
        this.notifier = notifier;
        // 6. KOMPOSISI (part-of terikat erat)
        this.calculator = new PesananCalculator();
    }
    // [OOP: ENKAPSULASI] - Private helper method
    formatItem(item) {
        const kuantitas = item.jumlah;
        const hargaPerItem = Number(item.harga_per_item);
        return {
            item_id: item.item_id,
            rincian_pesanan: item.rincian_pesanan,
            kuantitas,
            harga_per_item: hargaPerItem,
            subtotal: this.calculator.hitungSubtotal(kuantitas, hargaPerItem),
        };
    }
    /**
     * [OOP: ASYNCHRONOUS (ASYNC / AWAIT)]
     * [OOP: POLIMORFISME] - Memanggil this.repository.findDetail() secara polimorfis
     * baik terhadap SqlPesananDetailRepository maupun InMemoryPesananDetailRepository.
     * [OOP: ASOSIASI] - Memanggil this.notifier.notifyAccess()
     */
    async getPesananDetail(pesananId, options) {
        // 8. ASOSIASI (uses-a)
        this.notifier.notifyAccess(pesananId, 'GET_DETAIL');
        // 2. POLIMORFISME & 5. ASYNC
        const { pesanan, items, pembayaran } = await this.repository.findDetail(pesananId);
        if (!pesanan) {
            throw new error_codes_1.AppError(error_codes_1.ERRORS.NOT_FOUND_PESANAN);
        }
        const totalDibayar = pembayaran.reduce((sum, row) => sum + Number(row.jumlah), 0);
        const hargaTotal = Number(pesanan.harga_total);
        const includePayment = options?.includePaymentHistory ?? true;
        const paymentHistory = includePayment
            ? pembayaran.map((row) => ({
                pembayaran_id: row.pembayaran_id,
                tanggal_bayar: (0, date_1.formatSqlDate)(row.tanggal_bayar),
                jenis_pembayaran: row.jenis_pembayaran,
                jumlah: Number(row.jumlah),
            }))
            : [];
        return {
            pesanan_id: pesanan.pesanan_id,
            no_pesanan: pesanan.no_pesanan,
            tanggal_masuk: (0, date_1.formatSqlDate)(pesanan.tanggal_masuk),
            tenggat: (0, date_1.formatSqlDate)(pesanan.tenggat),
            tanggal_lunas: (0, date_1.formatSqlDate)(pesanan.tanggal_lunas),
            nama_customer: pesanan.nama_customer,
            customer: {
                customer_id: pesanan.customer_id,
                nama_customer: pesanan.nama_customer,
                no_kontak: pesanan.no_kontak,
            },
            dicatat_oleh: pesanan.dicatat_oleh,
            items: items.map((item) => this.formatItem(item)),
            harga_total: hargaTotal,
            total_dibayar: totalDibayar,
            // Menggunakan kalkulator terenkapsulasi
            sisa_piutang: this.calculator.hitungSisaPiutang(hargaTotal, totalDibayar),
            status_pesanan: pesanan.status_pesanan,
            riwayat_pembayaran: paymentHistory,
        };
    }
}
exports.PesananDetailService = PesananDetailService;
//# sourceMappingURL=pesanan-detail.service.js.map