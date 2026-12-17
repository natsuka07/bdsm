import { p, runProc, runQuery } from '../../config/database';
import { AppError, ERRORS } from '../../constants/error-codes';
import { formatSqlDate, toSqlDate } from '../../utils/date';
import { buildMeta, offsetOf } from '../../utils/response';
import type { PaginationMeta } from '../../types/api-response';
import { tulisAuditLog } from '../audit-log/audit.service';
import type {
  CreatePengeluaranBody,
  ListPengeluaranQuery,
  PengeluaranItemInput,
  UpdatePengeluaranBody,
} from './pengeluaran.schema';

interface PengeluaranRow {
  pengeluaran_id: string;
  tanggal_pengeluaran: Date;
  kategori_pengeluaran: string;
  jumlah: number;
  keterangan: string | null;
}

interface CatatPengeluaranRow {
  result: string;
  pengeluaran_id?: string | null;
}

/** SCR-09: daftar pengeluaran, terbaru dulu. */
export class PengeluaranService {
  async listPengeluaran(
    query: ListPengeluaranQuery,
  ): Promise<{ data: unknown[]; meta: PaginationMeta }> {
    const count = await runQuery<{ total: number }>('SELECT COUNT(*) AS total FROM dbo.pengeluaran');
    const rows = await runQuery<PengeluaranRow>(
      `SELECT pengeluaran_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan
         FROM dbo.pengeluaran
        ORDER BY tanggal_pengeluaran DESC, created_at DESC
       OFFSET @offset ROWS FETCH NEXT @limit ROWS ONLY`,
      [p.int('offset', offsetOf(query.page, query.per_page)), p.int('limit', query.per_page)],
    );
    return {
      data: rows.recordset.map((r) => ({
        pengeluaran_id: r.pengeluaran_id,
        tanggal_pengeluaran: formatSqlDate(r.tanggal_pengeluaran),
        kategori_pengeluaran: r.kategori_pengeluaran,
        jumlah: Number(r.jumlah),
        keterangan: r.keterangan,
      })),
      meta: buildMeta(query.page, query.per_page, count.recordset[0]?.total ?? 0),
    };
  }

  private async insertSinglePengeluaran(
    tanggal: string,
    item: PengeluaranItemInput,
    adminId: string,
    ip: string,
    userAgent: string | null,
  ): Promise<string | null> {
    const result = await runProc<CatatPengeluaranRow>('sp_catat_pengeluaran', [
      p.uuid('admin_id', adminId),
      p.date('tanggal_pengeluaran', toSqlDate(tanggal)),
      p.varchar('kategori_pengeluaran', item.kategori_pengeluaran, 20),
      p.decimal('jumlah', item.jumlah),
      p.varchar('keterangan', item.keterangan ?? null, 255),
      p.varchar('ip_address', ip, 45),
      p.varchar('user_agent', userAgent, 500),
    ]);

    const row = result.recordset?.[0];
    if (!row) throw new AppError(ERRORS.SYS_DATABASE);

    switch (row.result) {
      case 'SUCCESS':
        break;
      case 'AMOUNT_INVALID':
        throw new AppError(ERRORS.VAL_NOMINAL, 'Nominal pengeluaran wajib diisi dengan angka lebih dari 0.');
      case 'NOTES_REQUIRED':
        throw new AppError(ERRORS.VAL_NOTES_REQUIRED);
      default:
        throw new AppError(ERRORS.SYS_DATABASE);
    }

    if (row.pengeluaran_id) return row.pengeluaran_id;

    const latest = await runQuery<{ pengeluaran_id: string }>(
      `SELECT TOP (1) pengeluaran_id
         FROM dbo.pengeluaran
        WHERE admin_id = @admin_id
          AND tanggal_pengeluaran = @tanggal
          AND kategori_pengeluaran = @kategori
          AND jumlah = @jumlah
        ORDER BY created_at DESC`,
      [
        p.uuid('admin_id', adminId),
        p.date('tanggal', toSqlDate(tanggal)),
        p.varchar('kategori', item.kategori_pengeluaran, 20),
        p.decimal('jumlah', item.jumlah),
      ],
    );
    return latest.recordset[0]?.pengeluaran_id ?? null;
  }

  /**
   * FSD-2.4: sp_catat_pengeluaran. Mendukung satu item maupun banyak item sekaligus.
   */
  async createPengeluaran(body: CreatePengeluaranBody, adminId: string, ip: string, userAgent: string | null = null) {
    const items: PengeluaranItemInput[] =
      'items' in body
        ? body.items
        : [
            {
              kategori_pengeluaran: body.kategori_pengeluaran,
              jumlah: body.jumlah,
              keterangan: body.keterangan,
            },
          ];

    const ids: Array<string | null> = [];
    for (const item of items) {
      ids.push(await this.insertSinglePengeluaran(body.tanggal_pengeluaran, item, adminId, ip, userAgent));
    }

    return {
      pengeluaran_id: ids[0] ?? null,
      pengeluaran_ids: ids,
      count: ids.length,
    };
  }

  async getPengeluaranDetail(pengeluaranId: string) {
    const res = await runQuery<PengeluaranRow>(
      `SELECT pengeluaran_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan
         FROM dbo.pengeluaran
        WHERE pengeluaran_id = @id`,
      [p.uuid('id', pengeluaranId)],
    );
    const row = res.recordset[0];
    if (!row) throw new AppError(ERRORS.NOT_FOUND_PENGELUARAN);
    return {
      pengeluaran_id: row.pengeluaran_id,
      tanggal_pengeluaran: formatSqlDate(row.tanggal_pengeluaran),
      kategori_pengeluaran: row.kategori_pengeluaran,
      jumlah: Number(row.jumlah),
      keterangan: row.keterangan,
    };
  }

  async updatePengeluaran(
    pengeluaranId: string,
    body: UpdatePengeluaranBody,
    adminId: string,
    adminUsername: string,
    ip: string,
    userAgent: string | null = null,
  ) {
    const existingRes = await runQuery<PengeluaranRow>(
      `SELECT pengeluaran_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan
         FROM dbo.pengeluaran
        WHERE pengeluaran_id = @id`,
      [p.uuid('id', pengeluaranId)],
    );
    const existing = existingRes.recordset[0];
    if (!existing) throw new AppError(ERRORS.NOT_FOUND_PENGELUARAN);

    const keterangan = body.keterangan ?? null;
    await runQuery(
      `UPDATE dbo.pengeluaran
          SET tanggal_pengeluaran = @tanggal,
              kategori_pengeluaran = @kategori,
              jumlah = @jumlah,
              keterangan = @keterangan
        WHERE pengeluaran_id = @id`,
      [
        p.date('tanggal', toSqlDate(body.tanggal_pengeluaran)),
        p.varchar('kategori', body.kategori_pengeluaran, 20),
        p.decimal('jumlah', body.jumlah),
        p.varchar('keterangan', keterangan, 255),
        p.uuid('id', pengeluaranId),
      ],
    );

    await tulisAuditLog({
      adminId,
      adminUsername,
      actionType: 'EXPENSE_UPDATED',
      resourceType: 'pengeluaran',
      resourceId: pengeluaranId,
      newValues: {
        tanggal_pengeluaran: body.tanggal_pengeluaran,
        kategori_pengeluaran: body.kategori_pengeluaran,
        jumlah: body.jumlah,
        keterangan,
      },
      ipAddress: ip,
      userAgent,
    });

    return {
      pengeluaran_id: pengeluaranId,
      tanggal_pengeluaran: body.tanggal_pengeluaran,
      kategori_pengeluaran: body.kategori_pengeluaran,
      jumlah: body.jumlah,
      keterangan,
    };
  }

  async deletePengeluaran(
    pengeluaranId: string,
    adminId: string,
    adminUsername: string,
    ip: string,
    userAgent: string | null = null,
  ) {
    // Pakai OUTPUT ... INTO @deleted agar aman dengan trigger trg_audit_pengeluaran di SQL Server.
    const res = await runQuery<PengeluaranRow>(
      `DECLARE @deleted TABLE (
         pengeluaran_id UNIQUEIDENTIFIER,
         tanggal_pengeluaran DATE,
         kategori_pengeluaran NVARCHAR(20),
         jumlah DECIMAL(12, 2),
         keterangan NVARCHAR(255)
       );
       DELETE FROM dbo.pengeluaran
       OUTPUT DELETED.pengeluaran_id, DELETED.tanggal_pengeluaran, DELETED.kategori_pengeluaran,
              DELETED.jumlah, DELETED.keterangan
         INTO @deleted
        WHERE pengeluaran_id = @id;
       SELECT pengeluaran_id, tanggal_pengeluaran, kategori_pengeluaran, jumlah, keterangan
         FROM @deleted;`,
      [p.uuid('id', pengeluaranId)],
    );
    const deleted = res.recordset[0];
    if (!deleted) throw new AppError(ERRORS.NOT_FOUND_PENGELUARAN);

    await tulisAuditLog({
      adminId,
      adminUsername,
      actionType: 'EXPENSE_DELETED',
      resourceType: 'pengeluaran',
      resourceId: deleted.pengeluaran_id,
      newValues: {
        tanggal_pengeluaran: formatSqlDate(deleted.tanggal_pengeluaran),
        kategori_pengeluaran: deleted.kategori_pengeluaran,
        jumlah: Number(deleted.jumlah),
        keterangan: deleted.keterangan,
      },
      ipAddress: ip,
      userAgent,
    });

    return { pengeluaran_id: deleted.pengeluaran_id };
  }
}

const pengeluaranService = new PengeluaranService();
export const listPengeluaran = pengeluaranService.listPengeluaran.bind(pengeluaranService);
export const getPengeluaranDetail = pengeluaranService.getPengeluaranDetail.bind(pengeluaranService);
export const createPengeluaran = pengeluaranService.createPengeluaran.bind(pengeluaranService);
export const updatePengeluaran = pengeluaranService.updatePengeluaran.bind(pengeluaranService);
export const deletePengeluaran = pengeluaranService.deletePengeluaran.bind(pengeluaranService);
