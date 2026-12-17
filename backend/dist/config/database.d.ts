import { type ConnectionPool, type ISqlType, type ISqlTypeFactoryWithNoParams } from 'mssql';
/** Konteks yang diteruskan ke SESSION_CONTEXT SQL Server agar trigger audit tahu siapa pelakunya. */
export interface DbContext {
    adminId: string | null;
    adminUsername: string | null;
    ipAddress: string;
    /** User-Agent klien; ikut ke konteks agar trigger audit mencatat perangkat/browser. */
    userAgent: string | null;
}
export type MssqlParamType = ISqlType | ISqlTypeFactoryWithNoParams;
export interface SqlParam {
    name: string;
    type: MssqlParamType;
    value: unknown;
}
/** Pembuat parameter bertipe untuk driver mssql. Nilai NVARCHAR dipotong sesuai panjang kolom. */
export declare const p: {
    uuid: (name: string, value: string | null) => SqlParam;
    varchar: (name: string, value: string | null, length: number) => SqlParam;
    text: (name: string, value: string | null) => SqlParam;
    int: (name: string, value: number | null) => SqlParam;
    bool: (name: string, value: boolean) => SqlParam;
    bit: (name: string, value: boolean) => SqlParam;
    decimal: (name: string, value: number | null) => SqlParam;
    date: (name: string, value: Date | null) => SqlParam;
    timestamptz: (name: string, value: Date | null) => SqlParam;
};
/** Stored procedure yang dipanggil backend (TSD 5.1). */
export type ProcName = 'sp_catat_pesanan_baru' | 'sp_catat_pembayaran' | 'sp_catat_pengeluaran' | 'sp_catat_percobaan_login' | 'sp_tulis_audit_log';
export interface QueryResult<T> {
    recordset: T[];
    rowCount: number;
}
export declare function connectDatabase(): Promise<ConnectionPool>;
export declare function getPool(): Promise<ConnectionPool>;
export declare function closeDatabase(): Promise<void>;
export interface Tx {
    query<T = Record<string, any>>(text: string, params?: SqlParam[]): Promise<QueryResult<T>>;
}
/**
 * Menjalankan beberapa query dalam satu transaksi (BEGIN/COMMIT, ROLLBACK otomatis bila error).
 * Bila ctx diberikan, konteks audit (admin, IP, user-agent) di-set ke SESSION_CONTEXT melalui
 * dbo.sp_set_audit_ctx lalu dibersihkan sebelum koneksi kembali ke pool agar tidak bocor.
 */
export declare function runTransaction<R>(ctx: DbContext | undefined, fn: (tx: Tx) => Promise<R>): Promise<R>;
/**
 * Menjalankan query parameterized (AC-06). Bila ctx diberikan, query berjalan dalam transaksi
 * dengan konteks audit SESSION_CONTEXT (lihat runTransaction).
 */
export declare function runQuery<T = Record<string, any>>(text: string, params?: SqlParam[], ctx?: DbContext): Promise<QueryResult<T>>;
/**
 * Memanggil stored procedure SQL Server (dbo.<name>) dengan named parameter (@nama).
 */
export declare function runProc<T = Record<string, any>>(name: ProcName, inputs: SqlParam[]): Promise<QueryResult<T>>;
//# sourceMappingURL=database.d.ts.map