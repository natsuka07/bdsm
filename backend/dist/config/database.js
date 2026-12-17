"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.p = void 0;
exports.connectDatabase = connectDatabase;
exports.getPool = getPool;
exports.closeDatabase = closeDatabase;
exports.runTransaction = runTransaction;
exports.runQuery = runQuery;
exports.runProc = runProc;
const mssql_1 = __importDefault(require("mssql"));
const env_1 = require("./env");
const logger_1 = require("../utils/logger");
/** Pembuat parameter bertipe untuk driver mssql. Nilai NVARCHAR dipotong sesuai panjang kolom. */
exports.p = {
    uuid: (name, value) => ({ name, type: mssql_1.default.UniqueIdentifier, value }),
    varchar: (name, value, length) => ({
        name,
        type: mssql_1.default.NVarChar(length),
        value: value === null ? null : value.slice(0, length),
    }),
    text: (name, value) => ({ name, type: mssql_1.default.NVarChar(mssql_1.default.MAX), value }),
    int: (name, value) => ({ name, type: mssql_1.default.Int, value }),
    bool: (name, value) => ({ name, type: mssql_1.default.Bit, value }),
    bit: (name, value) => ({ name, type: mssql_1.default.Bit, value }),
    decimal: (name, value) => ({ name, type: mssql_1.default.Decimal(12, 2), value }),
    date: (name, value) => ({ name, type: mssql_1.default.Date, value }),
    timestamptz: (name, value) => ({ name, type: mssql_1.default.DateTime2, value }),
};
let pool = null;
let connecting = null;
function buildPoolConfig() {
    if (env_1.env.DATABASE_URL) {
        return env_1.env.DATABASE_URL;
    }
    // Mendukung format DB_HOST=localhost\SQLEXPRESS maupun DB_INSTANCE=SQLEXPRESS terpisah.
    let server = env_1.env.DB_HOST;
    let instanceName = env_1.env.DB_INSTANCE;
    if (!instanceName && server.includes('\\')) {
        const [hostPart, instPart] = server.split('\\');
        if (hostPart)
            server = hostPart;
        if (instPart)
            instanceName = instPart;
    }
    const config = {
        server,
        database: env_1.env.DB_NAME ?? '',
        user: env_1.env.DB_USER ?? '',
        password: env_1.env.DB_PASSWORD ?? '',
        ...(instanceName ? {} : { port: env_1.env.DB_PORT }),
        connectionTimeout: 15_000,
        requestTimeout: 15_000,
        pool: {
            max: 10,
            min: 0,
            idleTimeoutMillis: 30_000,
        },
        options: {
            encrypt: env_1.env.DB_ENCRYPT,
            trustServerCertificate: env_1.env.DB_TRUST_SERVER_CERTIFICATE,
            useUTC: true,
            appName: 'sekar-melati-backend',
            ...(instanceName ? { instanceName } : {}),
        },
    };
    return config;
}
async function connectDatabase() {
    if (pool?.connected)
        return pool;
    if (connecting)
        return connecting;
    connecting = (async () => {
        const cfg = buildPoolConfig();
        const next = typeof cfg === 'string' ? new mssql_1.default.ConnectionPool(cfg) : new mssql_1.default.ConnectionPool(cfg);
        next.on('error', (err) => logger_1.logger.error('Kesalahan pada connection pool SQL Server', err));
        await next.connect();
        await next.request().query('SELECT 1 AS ok');
        pool = next;
        logger_1.logger.info('Koneksi SQL Server siap', {
            host: env_1.env.DATABASE_URL ? '(DATABASE_URL)' : env_1.env.DB_HOST,
            instance: env_1.env.DB_INSTANCE ?? undefined,
            database: env_1.env.DB_NAME ?? '(DATABASE_URL)',
        });
        return next;
    })();
    try {
        return await connecting;
    }
    finally {
        connecting = null;
    }
}
async function getPool() {
    if (pool?.connected)
        return pool;
    return connectDatabase();
}
async function closeDatabase() {
    if (pool) {
        const current = pool;
        pool = null;
        await current.close();
    }
}
function bindParams(request, params) {
    for (const prm of params) {
        request.input(prm.name, prm.type, prm.value);
    }
}
function toQueryResult(res) {
    const recordset = (res.recordset ?? []);
    const rowCount = res.rowsAffected?.[0] ?? recordset.length;
    return { recordset, rowCount };
}
async function applyAuditContext(request, ctx) {
    request.input('admin_id', mssql_1.default.UniqueIdentifier, ctx?.adminId ?? null);
    request.input('admin_username', mssql_1.default.NVarChar(50), ctx?.adminUsername ? ctx.adminUsername.slice(0, 50) : null);
    request.input('ip_address', mssql_1.default.NVarChar(45), ctx?.ipAddress ? ctx.ipAddress.slice(0, 45) : null);
    request.input('user_agent', mssql_1.default.NVarChar(500), ctx?.userAgent ? ctx.userAgent.slice(0, 500) : null);
    await request.execute('dbo.sp_set_audit_ctx');
}
/**
 * Menjalankan beberapa query dalam satu transaksi (BEGIN/COMMIT, ROLLBACK otomatis bila error).
 * Bila ctx diberikan, konteks audit (admin, IP, user-agent) di-set ke SESSION_CONTEXT melalui
 * dbo.sp_set_audit_ctx lalu dibersihkan sebelum koneksi kembali ke pool agar tidak bocor.
 */
async function runTransaction(ctx, fn) {
    const activePool = await getPool();
    const tx = new mssql_1.default.Transaction(activePool);
    await tx.begin();
    let committed = false;
    try {
        if (ctx) {
            await applyAuditContext(new mssql_1.default.Request(tx), ctx);
        }
        const result = await fn({
            query: async (text, params = []) => {
                const req = new mssql_1.default.Request(tx);
                bindParams(req, params);
                const res = await req.query(text);
                return toQueryResult(res);
            },
        });
        if (ctx) {
            await applyAuditContext(new mssql_1.default.Request(tx), null);
        }
        await tx.commit();
        committed = true;
        return result;
    }
    catch (err) {
        if (!committed) {
            if (ctx) {
                try {
                    await applyAuditContext(new mssql_1.default.Request(tx), null);
                }
                catch {
                    // abaikan jika transaksi sudah aborted
                }
            }
            try {
                await tx.rollback();
            }
            catch {
                // abaikan error rollback sekunder
            }
        }
        throw err;
    }
}
/**
 * Menjalankan query parameterized (AC-06). Bila ctx diberikan, query berjalan dalam transaksi
 * dengan konteks audit SESSION_CONTEXT (lihat runTransaction).
 */
async function runQuery(text, params = [], ctx) {
    if (ctx)
        return runTransaction(ctx, (tx) => tx.query(text, params));
    const activePool = await getPool();
    const req = activePool.request();
    bindParams(req, params);
    const res = await req.query(text);
    return toQueryResult(res);
}
/**
 * Memanggil stored procedure SQL Server (dbo.<name>) dengan named parameter (@nama).
 */
async function runProc(name, inputs) {
    const activePool = await getPool();
    const req = activePool.request();
    bindParams(req, inputs);
    const res = await req.execute(`dbo.${name}`);
    return toQueryResult(res);
}
//# sourceMappingURL=database.js.map