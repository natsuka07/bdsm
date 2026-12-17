import sql, {
  type config as MssqlConfig,
  type ConnectionPool,
  type IResult,
  type ISqlType,
  type ISqlTypeFactoryWithNoParams,
  type Request as SqlRequest,
} from 'mssql';
import { env } from './env';
import { logger } from '../utils/logger';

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
export const p = {
  uuid: (name: string, value: string | null): SqlParam => ({ name, type: sql.UniqueIdentifier, value }),
  varchar: (name: string, value: string | null, length: number): SqlParam => ({
    name,
    type: sql.NVarChar(length),
    value: value === null ? null : value.slice(0, length),
  }),
  text: (name: string, value: string | null): SqlParam => ({ name, type: sql.NVarChar(sql.MAX), value }),
  int: (name: string, value: number | null): SqlParam => ({ name, type: sql.Int, value }),
  bool: (name: string, value: boolean): SqlParam => ({ name, type: sql.Bit, value }),
  bit: (name: string, value: boolean): SqlParam => ({ name, type: sql.Bit, value }),
  decimal: (name: string, value: number | null): SqlParam => ({ name, type: sql.Decimal(12, 2), value }),
  date: (name: string, value: Date | null): SqlParam => ({ name, type: sql.Date, value }),
  timestamptz: (name: string, value: Date | null): SqlParam => ({ name, type: sql.DateTime2, value }),
};

/** Stored procedure yang dipanggil backend (TSD 5.1). */
export type ProcName =
  | 'sp_catat_pesanan_baru'
  | 'sp_catat_pembayaran'
  | 'sp_catat_pengeluaran'
  | 'sp_catat_percobaan_login'
  | 'sp_tulis_audit_log';

export interface QueryResult<T> {
  recordset: T[];
  rowCount: number;
}

let pool: ConnectionPool | null = null;
let connecting: Promise<ConnectionPool> | null = null;

function buildPoolConfig(): MssqlConfig | string {
  if (env.DATABASE_URL) {
    return env.DATABASE_URL;
  }

  // Mendukung format DB_HOST=localhost\SQLEXPRESS maupun DB_INSTANCE=SQLEXPRESS terpisah.
  let server = env.DB_HOST;
  let instanceName = env.DB_INSTANCE;
  if (!instanceName && server.includes('\\')) {
    const [hostPart, instPart] = server.split('\\');
    if (hostPart) server = hostPart;
    if (instPart) instanceName = instPart;
  }

  const config: MssqlConfig = {
    server,
    database: env.DB_NAME ?? '',
    user: env.DB_USER ?? '',
    password: env.DB_PASSWORD ?? '',
    ...(instanceName ? {} : { port: env.DB_PORT }),
    connectionTimeout: 15_000,
    requestTimeout: 15_000,
    pool: {
      max: 10,
      min: 0,
      idleTimeoutMillis: 30_000,
    },
    options: {
      encrypt: env.DB_ENCRYPT,
      trustServerCertificate: env.DB_TRUST_SERVER_CERTIFICATE,
      useUTC: true,
      appName: 'sekar-melati-backend',
      ...(instanceName ? { instanceName } : {}),
    },
  };

  return config;
}

export async function connectDatabase(): Promise<ConnectionPool> {
  if (pool?.connected) return pool;
  if (connecting) return connecting;

  connecting = (async () => {
    const cfg = buildPoolConfig();
    const next = typeof cfg === 'string' ? new sql.ConnectionPool(cfg) : new sql.ConnectionPool(cfg);
    next.on('error', (err) => logger.error('Kesalahan pada connection pool SQL Server', err));
    await next.connect();
    await next.request().query('SELECT 1 AS ok');
    pool = next;
    logger.info('Koneksi SQL Server siap', {
      host: env.DATABASE_URL ? '(DATABASE_URL)' : env.DB_HOST,
      instance: env.DB_INSTANCE ?? undefined,
      database: env.DB_NAME ?? '(DATABASE_URL)',
    });
    return next;
  })();

  try {
    return await connecting;
  } finally {
    connecting = null;
  }
}

export async function getPool(): Promise<ConnectionPool> {
  if (pool?.connected) return pool;
  return connectDatabase();
}

export async function closeDatabase(): Promise<void> {
  if (pool) {
    const current = pool;
    pool = null;
    await current.close();
  }
}

function bindParams(request: SqlRequest, params: SqlParam[]): void {
  for (const prm of params) {
    request.input(prm.name, prm.type, prm.value);
  }
}

function toQueryResult<T>(res: IResult<T>): QueryResult<T> {
  const recordset = (res.recordset ?? []) as T[];
  const rowCount = res.rowsAffected?.[0] ?? recordset.length;
  return { recordset, rowCount };
}

async function applyAuditContext(request: SqlRequest, ctx: DbContext | null): Promise<void> {
  request.input('admin_id', sql.UniqueIdentifier, ctx?.adminId ?? null);
  request.input('admin_username', sql.NVarChar(50), ctx?.adminUsername ? ctx.adminUsername.slice(0, 50) : null);
  request.input('ip_address', sql.NVarChar(45), ctx?.ipAddress ? ctx.ipAddress.slice(0, 45) : null);
  request.input('user_agent', sql.NVarChar(500), ctx?.userAgent ? ctx.userAgent.slice(0, 500) : null);
  await request.execute('dbo.sp_set_audit_ctx');
}

export interface Tx {
  query<T = Record<string, any>>(text: string, params?: SqlParam[]): Promise<QueryResult<T>>;
}

/**
 * Menjalankan beberapa query dalam satu transaksi (BEGIN/COMMIT, ROLLBACK otomatis bila error).
 * Bila ctx diberikan, konteks audit (admin, IP, user-agent) di-set ke SESSION_CONTEXT melalui
 * dbo.sp_set_audit_ctx lalu dibersihkan sebelum koneksi kembali ke pool agar tidak bocor.
 */
export async function runTransaction<R>(ctx: DbContext | undefined, fn: (tx: Tx) => Promise<R>): Promise<R> {
  const activePool = await getPool();
  const tx = new sql.Transaction(activePool);
  await tx.begin();
  let committed = false;
  try {
    if (ctx) {
      await applyAuditContext(new sql.Request(tx), ctx);
    }
    const result = await fn({
      query: async <T = Record<string, any>>(text: string, params: SqlParam[] = []) => {
        const req = new sql.Request(tx);
        bindParams(req, params);
        const res = await req.query<T>(text);
        return toQueryResult<T>(res);
      },
    });
    if (ctx) {
      await applyAuditContext(new sql.Request(tx), null);
    }
    await tx.commit();
    committed = true;
    return result;
  } catch (err) {
    if (!committed) {
      if (ctx) {
        try {
          await applyAuditContext(new sql.Request(tx), null);
        } catch {
          // abaikan jika transaksi sudah aborted
        }
      }
      try {
        await tx.rollback();
      } catch {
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
export async function runQuery<T = Record<string, any>>(
  text: string,
  params: SqlParam[] = [],
  ctx?: DbContext,
): Promise<QueryResult<T>> {
  if (ctx) return runTransaction(ctx, (tx) => tx.query<T>(text, params));
  const activePool = await getPool();
  const req = activePool.request();
  bindParams(req, params);
  const res = await req.query<T>(text);
  return toQueryResult<T>(res);
}

/**
 * Memanggil stored procedure SQL Server (dbo.<name>) dengan named parameter (@nama).
 */
export async function runProc<T = Record<string, any>>(name: ProcName, inputs: SqlParam[]): Promise<QueryResult<T>> {
  const activePool = await getPool();
  const req = activePool.request();
  bindParams(req, inputs);
  const res = await req.execute<T>(`dbo.${name}`);
  return toQueryResult<T>(res);
}
