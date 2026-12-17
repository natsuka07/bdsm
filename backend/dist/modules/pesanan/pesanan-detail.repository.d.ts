interface PesananRow {
    pesanan_id: string;
    no_pesanan: string;
    tanggal_masuk: Date;
    tenggat: Date;
    tanggal_lunas: Date | null;
    harga_total: number | string;
    status_pesanan: string;
    created_at: Date;
    customer_id: string;
    nama_customer: string;
    no_kontak: string;
    dicatat_oleh: string;
}
interface ItemPesananRow {
    item_id: string;
    rincian_pesanan: string;
    jumlah: number;
    harga_per_item: number | string;
}
interface PembayaranRow {
    pembayaran_id: string;
    tanggal_bayar: Date;
    jenis_pembayaran: string;
    jumlah: number | string;
}
export interface PesananDetailData {
    pesanan: PesananRow | null;
    items: ItemPesananRow[];
    pembayaran: PembayaranRow[];
}
/**
 * =========================================================================
 * [OOP: ABSTRAKSI & POLIMORFISME]
 * Kontrak interface repository untuk operasi pengambilan data detail pesanan.
 * Mendukung polimorfisme karena berbagai implementasi (SQL, InMemory/Mock)
 * dapat saling menggantikan (interchangeable).
 * =========================================================================
 */
export interface PesananDetailRepository {
    findDetail(pesananId: string): Promise<PesananDetailData>;
}
/**
 * =========================================================================
 * [OOP: BASE CLASS & ENKAPSULASI]
 * Superclass abstrak sebagai cetak biru untuk seluruh repository detail pesanan.
 * =========================================================================
 */
export declare abstract class BasePesananRepository {
    protected readonly dataSourceName: string;
    constructor(dataSourceName: string);
    logQuery(_action: string, _id: string): void;
    abstract findDetail(pesananId: string): Promise<PesananDetailData>;
}
/**
 * =========================================================================
 * [OOP: POLIMORFISME, INHERITANCE, OVERRIDING & ASYNC]
 * Implementasi repository yang mengambil data langsung dari Microsoft SQL Server.
 * Meng-extend BasePesananRepository (Inheritance) dan mengimplementasikan
 * PesananDetailRepository (Polimorfisme).
 * =========================================================================
 */
export declare class SqlPesananDetailRepository extends BasePesananRepository implements PesananDetailRepository {
    constructor();
    logQuery(action: string, id: string): void;
    findDetail(pesananId: string): Promise<PesananDetailData>;
}
/**
 * =========================================================================
 * [OOP: POLIMORFISME]
 * Implementasi in-memory repository (alternatif polimorfis untuk testing / caching)
 * yang memiliki interface yang sama persis dengan SqlPesananDetailRepository.
 * =========================================================================
 */
export declare class InMemoryPesananDetailRepository extends BasePesananRepository implements PesananDetailRepository {
    private readonly storage;
    constructor();
    logQuery(_action: string, _id: string): void;
    findDetail(pesananId: string): Promise<PesananDetailData>;
    seed(pesananId: string, data: PesananDetailData): void;
}
export {};
//# sourceMappingURL=pesanan-detail.repository.d.ts.map