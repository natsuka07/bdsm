import type { Request, Response } from 'express';
import { AppError, ERRORS } from '../../constants/error-codes';
import { logger } from '../../utils/logger';
import { sendPaginated, sendSuccess } from '../../utils/response';
import { generateNotaPdf, type NotaPesananData } from '../laporan/pdf-generator.service';
import type { CatatPembayaranBody, CreatePesananBody, ListPesananQuery, UpdatePesananBody } from './pesanan.schema';
import * as pesananService from './pesanan.service';

function requireUser(req: Request) {
  if (!req.user) throw new AppError(ERRORS.AUTH_REQUIRED);
  return req.user;
}

export async function list(req: Request, res: Response): Promise<void> {
  const { data, meta } = await pesananService.listPesanan(req.validated.query as ListPesananQuery);
  sendPaginated(res, data, meta, data.length === 0 ? 'Belum ada data pesanan.' : 'Daftar pesanan berhasil dimuat');
}

export async function detail(req: Request, res: Response): Promise<void> {
  const data = await pesananService.getPesananDetail(req.validated.params.id as string);
  sendSuccess(res, data, 'Detail pesanan berhasil dimuat');
}

export async function create(req: Request, res: Response): Promise<void> {
  const user = requireUser(req);
  const data = await pesananService.createPesanan(req.validated.body as CreatePesananBody, user.adminId, req.clientIp, req.userAgent);
  sendSuccess(res, data, 'Pesanan berhasil dibuat', 201);
}

export async function update(req: Request, res: Response): Promise<void> {
  requireUser(req);
  const data = await pesananService.updatePesanan(
    req.validated.params.id as string,
    req.validated.body as UpdatePesananBody,
    req.dbContext,
  );
  sendSuccess(res, data, 'Pesanan berhasil diperbarui');
}

export async function remove(req: Request, res: Response): Promise<void> {
  const user = requireUser(req);
  const data = await pesananService.deletePesanan(
    req.validated.params.id as string,
    user.adminId,
    user.username,
    req.clientIp,
    req.userAgent,
  );
  sendSuccess(res, data, 'Pesanan berhasil dihapus');
}

export async function catatPembayaran(req: Request, res: Response): Promise<void> {
  const user = requireUser(req);
  const data = await pesananService.catatPembayaran(
    req.validated.params.id as string,
    req.validated.body as CatatPembayaranBody,
    user.adminId,
    req.clientIp,
    req.userAgent,
  );
  sendSuccess(res, data, 'Pembayaran berhasil dicatat');
}

export async function cetakNota(req: Request, res: Response): Promise<void> {
  const user = requireUser(req);
  const detail = await pesananService.getPesananDetail(req.validated.params.id as string);
  const customer = detail.customer as { nama_customer: string; no_kontak: string } | undefined;

  const notaData: NotaPesananData = {
    no_pesanan: String(detail.no_pesanan ?? ''),
    tanggal_masuk: String(detail.tanggal_masuk ?? ''),
    tenggat: String(detail.tenggat ?? ''),
    nama_customer: customer?.nama_customer ?? String(detail.nama_customer ?? ''),
    no_kontak: customer?.no_kontak ?? '',
    dicatat_oleh: String(detail.dicatat_oleh ?? user.fullName),
    harga_total: Number(detail.harga_total ?? 0),
    total_dibayar: Number(detail.total_dibayar ?? 0),
    sisa_piutang: Number(detail.sisa_piutang ?? 0),
    status_pesanan: String(detail.status_pesanan ?? ''),
    items: (detail.items as NotaPesananData['items']) ?? [],
  };

  let buffer: Buffer;
  try {
    buffer = await generateNotaPdf(notaData, user.fullName);
  } catch (err) {
    logger.error('Gagal membuat PDF nota pesanan', err);
    throw new AppError(ERRORS.SYS_PDF, undefined, { cause: err });
  }

  const safeNo = notaData.no_pesanan.replace(/[^a-zA-Z0-9_-]/g, '-') || 'pesanan';
  res
    .status(200)
    .set({
      'Content-Type': 'application/pdf',
      'Content-Disposition': `attachment; filename="nota-${safeNo}.pdf"`,
      'Content-Length': String(buffer.length),
      'Cache-Control': 'no-store',
    })
    .end(buffer);
}
