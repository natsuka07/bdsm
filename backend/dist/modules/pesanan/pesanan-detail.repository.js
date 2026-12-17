"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.InMemoryPesananDetailRepository = exports.SqlPesananDetailRepository = exports.BasePesananRepository = void 0;
const database_1 = require("../../config/database");
/**
 * =========================================================================
 * [OOP: BASE CLASS & ENKAPSULASI]
 * Superclass abstrak sebagai cetak biru untuk seluruh repository detail pesanan.
 * =========================================================================
 */
class BasePesananRepository {
    // [OOP: ENKAPSULASI] - Property protected hanya dapat diakses oleh class ini dan kelas turunannya
    dataSourceName;
    constructor(dataSourceName) {
        this.dataSourceName = dataSourceName;
    }
    // Method dasar yang dirancang untuk di-override oleh subclass
    logQuery(_action, _id) {
        // Default implementation: mencatat aksi repository
    }
}
exports.BasePesananRepository = BasePesananRepository;
/**
 * =========================================================================
 * [OOP: POLIMORFISME, INHERITANCE, OVERRIDING & ASYNC]
 * Implementasi repository yang mengambil data langsung dari Microsoft SQL Server.
 * Meng-extend BasePesananRepository (Inheritance) dan mengimplementasikan
 * PesananDetailRepository (Polimorfisme).
 * =========================================================================
 */
class SqlPesananDetailRepository extends BasePesananRepository {
    constructor() {
        super('SQL_SERVER_DATABASE');
    }
    // [OOP: OVERRIDING] - Menimpa method logQuery milik BasePesananRepository
    logQuery(action, id) {
        super.logQuery(action, id);
        // Custom log behavior khusus SQL Server
    }
    // [OOP: ASYNCHRONOUS] - Implementasi async/await database query
    async findDetail(pesananId) {
        this.logQuery('findDetail', pesananId);
        const id = [database_1.p.uuid('id', pesananId)];
        const [pesananRes, itemRes, pembayaranRes] = await Promise.all([
            (0, database_1.runQuery)(`SELECT p.pesanan_id, p.no_pesanan, p.tanggal_masuk, p.tenggat, p.tanggal_lunas, p.harga_total,
                p.status_pesanan, p.created_at,
                c.customer_id, c.nama_customer, c.no_kontak,
                a.full_name AS dicatat_oleh
           FROM dbo.pesanan p
           JOIN dbo.customers c ON c.customer_id = p.customer_id
           JOIN dbo.admins a ON a.admin_id = p.admin_id
          WHERE p.pesanan_id = @id`, id),
            (0, database_1.runQuery)(`SELECT item_id, rincian_pesanan, jumlah, harga_per_item
           FROM dbo.item_pesanan
          WHERE pesanan_id = @id
          ORDER BY rincian_pesanan`, id),
            (0, database_1.runQuery)(`SELECT pembayaran_id, tanggal_bayar, jenis_pembayaran, jumlah
           FROM dbo.pembayaran
          WHERE pesanan_id = @id
          ORDER BY tanggal_bayar DESC, created_at DESC`, id),
        ]);
        const pesananRows = pesananRes.recordset;
        const items = itemRes.recordset;
        const pembayaran = pembayaranRes.recordset;
        return {
            pesanan: pesananRows?.[0] ?? null,
            items: items ?? [],
            pembayaran: pembayaran ?? [],
        };
    }
}
exports.SqlPesananDetailRepository = SqlPesananDetailRepository;
/**
 * =========================================================================
 * [OOP: POLIMORFISME]
 * Implementasi in-memory repository (alternatif polimorfis untuk testing / caching)
 * yang memiliki interface yang sama persis dengan SqlPesananDetailRepository.
 * =========================================================================
 */
class InMemoryPesananDetailRepository extends BasePesananRepository {
    // [OOP: ENKAPSULASI] - Koleksi data disimpan secara privat
    storage = new Map();
    constructor() {
        super('IN_MEMORY_CACHE');
    }
    // [OOP: OVERRIDING] - Meng-override method logQuery
    logQuery(_action, _id) {
        // Custom log behavior in-memory
    }
    // [OOP: ASYNCHRONOUS]
    async findDetail(pesananId) {
        this.logQuery('findDetailInMemory', pesananId);
        return (this.storage.get(pesananId) ?? {
            pesanan: null,
            items: [],
            pembayaran: [],
        });
    }
    seed(pesananId, data) {
        this.storage.set(pesananId, data);
    }
}
exports.InMemoryPesananDetailRepository = InMemoryPesananDetailRepository;
//# sourceMappingURL=pesanan-detail.repository.js.map