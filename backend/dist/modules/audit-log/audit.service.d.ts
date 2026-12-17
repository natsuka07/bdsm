import type { Request } from 'express';
import type { PaginationMeta } from '../../types/api-response';
import type { ListAuditLogsQuery } from './audit.schema';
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
/**
 * Mencatat kejadian yang tidak dipicu trigger (LOGIN_*, LOGOUT, ACCESS_DENIED, perubahan akun admin)
 * lewat sp_tulis_audit_log. Gagal menulis log TIDAK boleh membatalkan proses utama (BR-29):
 * error dicatat ke log server dan fungsi tetap selesai tanpa melempar.
 */
export declare class AuditLogService {
    tulisAuditLog(entry: AuditEntry): Promise<void>;
    /** Catat upaya akses ditolak (BR-31, ERR-AUTH-03). */
    catatAksesDitolak(req: Request, requiredRoles: readonly string[]): Promise<void>;
    listAuditLogs(query: ListAuditLogsQuery): Promise<{
        data: unknown[];
        meta: PaginationMeta;
    }>;
}
export declare const tulisAuditLog: (entry: AuditEntry) => Promise<void>;
export declare const catatAksesDitolak: (req: Request, requiredRoles: readonly string[]) => Promise<void>;
export declare const listAuditLogs: (query: ListAuditLogsQuery) => Promise<{
    data: unknown[];
    meta: PaginationMeta;
}>;
//# sourceMappingURL=audit.service.d.ts.map