import type { Request, Response } from 'express';
import { maskEmail } from '../../utils/mailer';
import { sendPaginated, sendSuccess } from '../../utils/response';
import type { ListPiutangQuery } from './piutang.schema';
import * as notifikasiService from './piutang-notifikasi.service';
import * as piutangService from './piutang.service';

export async function list(req: Request, res: Response): Promise<void> {
  const { data, meta } = await piutangService.listPiutang(req.validated.query as ListPiutangQuery);
  sendPaginated(res, data, meta, data.length === 0 ? 'Tidak ada piutang aktif saat ini' : 'Daftar piutang berhasil dimuat');
}

/** Kirim ringkasan piutang lewat tenggat / mendekati tenggat ke email pemilik. */
export async function kirimNotifikasi(req: Request, res: Response): Promise<void> {
  const hasil = await notifikasiService.kirimNotifikasiPiutang({ mode: 'manual', req });
  sendSuccess(
    res,
    { ...hasil, penerima: hasil.penerima.map(maskEmail) },
    hasil.terkirim
      ? 'Notifikasi piutang berhasil dikirim ke email pemilik'
      : 'Tidak ada piutang yang lewat tenggat atau mendekati tenggat, email tidak dikirim',
  );
}
