import type { Request } from 'express';
import { p, runProc, runQuery, type SqlParam } from '../../config/database';
import { escapeLike } from '../../utils/sanitizer';
import { wibDayStart, wibNextDayStart } from '../../utils/date';
import { buildMeta, offsetOf } from '../../utils/response';
import { logger } from '../../utils/logger';
import { parseUserAgent } from '../../utils/user-agent';
import type { PaginationMeta } from '../../types/api-response';
import type { JenisTindakan, ListAuditLogsQuery } from './audit.schema';

export interface AuditEntry {
  adminId: string | null;
  adminUsername: string;
  actionType: string;
  resourceType?: string | null;
  resourceId?: string | null;
  newValues?: Record<string, unknown> | null;
  ipAddress: string;
  userAgent?: string | null;
}

const ACTION_PREDICATES: Record<JenisTindakan, string> = {
  Tambah: `action_type LIKE N'%!_CREATED' ESCAPE '!'`,
  Edit: `(action_type LIKE N'%!_UPDATED' ESCAPE '!' OR action_type = N'ROLE_CHANGED')`,
  Hapus: `(action_type LIKE N'%!_DELETED' ESCAPE '!' OR action_type LIKE N'%!_VOIDED' ESCAPE '!')`,
  Login: `action_type LIKE N'LOGIN%'`,
  Logout: `action_type = N'LOGOUT'`,
  AksesDitolak: `action_type = N'ACCESS_DENIED'`,
};

/** Kolom old_values/new_values di SQL Server berupa NVARCHAR(MAX) JSON string. */
function parseJson(value: unknown): unknown {
  if (value === null || value === undefined) return null;
  if (typeof value !== 'string') return value;
  try {
    return JSON.parse(value);
  } catch {
    return value;
  }
}

interface AuditRow {
  log_id: string;
  created_at: Date;
  admin_username: string;
  action_type: string;
  resource_type: string | null;
  resource_id: string | null;
  old_values: unknown;
  new_values: unknown;
  ip_address: string;
  user_agent: string | null;
}

/**
 * Mencatat kejadian yang tidak dipicu trigger (LOGIN_*, LOGOUT, ACCESS_DENIED, perubahan akun admin)
 * lewat sp_tulis_audit_log. Gagal menulis log TIDAK boleh membatalkan proses utama (BR-29):
 * error dicatat ke log server dan fungsi tetap selesai tanpa melempar.
 */
export class AuditLogService {
  async tulisAuditLog(entry: AuditEntry): Promise<void> {
    try {
      await runProc('sp_tulis_audit_log', [
        p.uuid('admin_id', entry.adminId),
        p.varchar('admin_username', entry.adminUsername.slice(0, 50), 50),
        p.varchar('action_type', entry.actionType, 50),
        p.varchar('resource_type', entry.resourceType ?? null, 50),
        p.uuid('resource_id', entry.resourceId ?? null),
        p.text('new_values', entry.newValues ? JSON.stringify(entry.newValues) : null),
        p.varchar('ip_address', entry.ipAddress, 45),
        p.varchar('user_agent', entry.userAgent ?? null, 500),
      ]);
    } catch (err) {
      logger.error('Gagal menulis audit log', err, { actionType: entry.actionType });
    }
  }

  /** Catat upaya akses ditolak (BR-31, ERR-AUTH-03). */
  async catatAksesDitolak(req: Request, requiredRoles: readonly string[]): Promise<void> {
    await this.tulisAuditLog({
      adminId: req.user?.adminId ?? null,
      adminUsername: req.user?.username ?? 'unknown',
      actionType: 'ACCESS_DENIED',
      resourceType: 'Akses',
      newValues: { method: req.method, path: req.originalUrl.split('?')[0], required_roles: requiredRoles },
      ipAddress: req.clientIp,
      userAgent: req.userAgent,
    });
  }

  // ---------------------------------------------------------------------------
  // Daftar audit log (FSD-2.13)
  // ---------------------------------------------------------------------------
  async listAuditLogs(
    query: ListAuditLogsQuery,
  ): Promise<{ data: unknown[]; meta: PaginationMeta }> {
    const where: string[] = [];
    const params: SqlParam[] = [];

    if (query.rentang_tanggal.awal) {
      where.push('created_at >= @awal');
      params.push(p.timestamptz('awal', wibDayStart(query.rentang_tanggal.awal)));
    }
    if (query.rentang_tanggal.akhir) {
      where.push('created_at < @akhir');
      params.push(p.timestamptz('akhir', wibNextDayStart(query.rentang_tanggal.akhir)));
    }
    if (query.nama_pengguna) {
      where.push(`LOWER(admin_username) LIKE LOWER(@nama) ESCAPE '!'`);
      params.push(p.varchar('nama', `%${escapeLike(query.nama_pengguna)}%`, 60));
    }
    if (query.jenis_tindakan) {
      where.push(ACTION_PREDICATES[query.jenis_tindakan]);
    }
    const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';

    const count = await runQuery<{ total: number }>(
      `SELECT COUNT(*) AS total FROM dbo.v_audit_detail ${whereSql}`,
      params,
    );
    const total = count.recordset[0]?.total ?? 0;

    const rows = await runQuery<AuditRow>(
      `SELECT log_id, created_at, admin_username, action_type, resource_type, resource_id,
              old_values, new_values, ip_address, user_agent
         FROM dbo.v_audit_detail
         ${whereSql}
        ORDER BY created_at DESC, log_id
       OFFSET @offset ROWS FETCH NEXT @limit ROWS ONLY`,
      [...params, p.int('offset', offsetOf(query.page, query.per_page)), p.int('limit', query.per_page)],
    );

    return {
      data: rows.recordset.map((r) => ({
        log_id: r.log_id,
        nama_pengguna: r.admin_username,
        action_type: r.action_type,
        resource_type: r.resource_type,
        resource_id: r.resource_id,
        old_values: parseJson(r.old_values),
        new_values: parseJson(r.new_values),
        ip_address: r.ip_address,
        user_agent: r.user_agent,
        perangkat: parseUserAgent(r.user_agent),
        created_at: r.created_at.toISOString(),
      })),
      meta: buildMeta(query.page, query.per_page, total),
    };
  }
}

const auditLogService = new AuditLogService();
export const tulisAuditLog = auditLogService.tulisAuditLog.bind(auditLogService);
export const catatAksesDitolak = auditLogService.catatAksesDitolak.bind(auditLogService);
export const listAuditLogs = auditLogService.listAuditLogs.bind(auditLogService);
