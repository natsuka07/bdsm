import type { Request } from 'express';
import { p, runQuery } from '../../config/database';
import { env } from '../../config/env';
import { AppError, ERRORS } from '../../constants/error-codes';
import { formatSqlDate, formatWibDateTime, todayWIB, toSqlDate } from '../../utils/date';
import { logger } from '../../utils/logger';
import { escapeHtml, isMailConfigured, sendMail } from '../../utils/mailer';
import { tulisAuditLog } from '../audit-log/audit.service';

export type ModeNotifikasi = 'manual' | 'otomatis';

export interface HasilNotifikasi {
  terkirim: boolean;
  jumlah_pesanan: number;
  total_sisa_piutang: number;
  /** Alamat penerima (belum disamarkan); controller menyamarkannya sebelum dikirim ke klien. */
  penerima: string[];
}

interface PiutangRow {
  nama_customer: string;
  no_pesanan: string;
  remaining_debt: number;
  tenggat: Date;
}

interface BarisEmail {
  pelanggan: string;
  noPesanan: string;
  sisa: number;
  tenggat: string;
  status: string;
  lewat: boolean;
}

const MAX_BARIS_EMAIL = 30;
const COOLDOWN_MANUAL_MS = 2 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;

let sedangMengirim = false;
let terakhirManualMs = 0;

const rupiah = new Intl.NumberFormat('id-ID', { style: 'currency', currency: 'IDR', maximumFractionDigits: 0 });

function addDays(dateStr: string, days: number): string {
  return new Date(Date.parse(`${dateStr}T00:00:00Z`) + days * DAY_MS).toISOString().slice(0, 10);
}

function selisihHari(tenggat: string, hariIni: string): number {
  return Math.round((Date.parse(`${tenggat}T00:00:00Z`) - Date.parse(`${hariIni}T00:00:00Z`)) / DAY_MS);
}

function labelStatus(selisih: number): string {
  if (selisih < 0) return `Lewat ${-selisih} hari`;
  if (selisih === 0) return 'Jatuh tempo hari ini';
  return `Jatuh tempo ${selisih} hari lagi`;
}

/** Pesanan Belum Lunas yang sudah lewat tenggat atau jatuh tempo dalam N hari ke depan (WIB). */
async function ambilPiutangPerhatian(hariIni: string): Promise<BarisEmail[]> {
  const batas = addDays(hariIni, env.PIUTANG_NOTIF_DUE_SOON_DAYS);
  const r = await runQuery<PiutangRow>(
    `SELECT nama_customer, no_pesanan, remaining_debt, tenggat
       FROM v_daftar_piutang
      WHERE tenggat <= @batas
      ORDER BY tenggat ASC, remaining_debt DESC, no_pesanan`,
    [p.date('batas', toSqlDate(batas))],
  );
  return r.recordset.map((row) => {
    const tenggat = formatSqlDate(row.tenggat) ?? '';
    const selisih = selisihHari(tenggat, hariIni);
    return {
      pelanggan: row.nama_customer,
      noPesanan: row.no_pesanan,
      sisa: Number(row.remaining_debt),
      tenggat,
      status: labelStatus(selisih),
      lewat: selisih < 0,
    };
  });
}

function formatTanggalId(value: string): string {
  const [y, m, d] = value.split('-');
  return `${d}/${m}/${y}`;
}

/** Isi email. Nama pelanggan berasal dari input pengguna, jadi selalu di-escape di versi HTML. */
export function susunEmail(rows: BarisEmail[], pengirim: string, waktu: Date = new Date()) {
  const lewat = rows.filter((r) => r.lewat).length;
  const mendekati = rows.length - lewat;
  const total = rows.reduce((sum, r) => sum + r.sisa, 0);
  const tampil = rows.slice(0, MAX_BARIS_EMAIL);
  const sisaBaris = rows.length - tampil.length;

  const subject = `[Sekar Melati] Pengingat piutang: ${rows.length} pesanan perlu perhatian`;
  const ringkas = `${lewat} pesanan lewat tenggat dan ${mendekati} pesanan jatuh tempo dalam ${env.PIUTANG_NOTIF_DUE_SOON_DAYS} hari ke depan, total sisa piutang ${rupiah.format(total)}.`;

  const text = [
    'Pengingat Piutang - CV Sekar Melati',
    `Per ${formatWibDateTime(waktu)} | ${pengirim}`,
    '',
    ringkas,
    '',
    ...tampil.map(
      (r) => `- ${r.pelanggan} | ${r.noPesanan} | sisa ${rupiah.format(r.sisa)} | tenggat ${formatTanggalId(r.tenggat)} | ${r.status}`,
    ),
    ...(sisaBaris > 0 ? [`...dan ${sisaBaris} pesanan lainnya (lihat menu Daftar Piutang).`] : []),
  ].join('\n');

  const th = 'style="text-align:left;padding:6px 10px;border-bottom:2px solid #ccc;"';
  const td = (extra = '') => `style="padding:6px 10px;border-bottom:1px solid #eee;${extra}"`;
  const htmlRows = tampil
    .map(
      (r) =>
        `<tr><td ${td()}>${escapeHtml(r.pelanggan)}</td><td ${td()}>${escapeHtml(r.noPesanan)}</td>` +
        `<td ${td('text-align:right;')}>${escapeHtml(rupiah.format(r.sisa))}</td>` +
        `<td ${td()}>${escapeHtml(formatTanggalId(r.tenggat))}</td>` +
        `<td ${td(r.lewat ? 'color:#b91c1c;font-weight:bold;' : '')}>${escapeHtml(r.status)}</td></tr>`,
    )
    .join('');

  const html =
    `<div style="font-family:Arial,sans-serif;font-size:14px;color:#222;">` +
    `<h2 style="margin:0 0 4px;">Pengingat Piutang</h2>` +
    `<div style="color:#666;margin-bottom:12px;">CV Sekar Melati &middot; per ${escapeHtml(formatWibDateTime(waktu))} &middot; ${escapeHtml(pengirim)}</div>` +
    `<p>${escapeHtml(ringkas)}</p>` +
    `<table style="border-collapse:collapse;width:100%;max-width:720px;"><thead><tr>` +
    `<th ${th}>Pelanggan</th><th ${th}>No. pesanan</th><th ${th.replace('left', 'right')}>Sisa piutang</th><th ${th}>Tenggat</th><th ${th}>Status</th>` +
    `</tr></thead><tbody>${htmlRows}</tbody></table>` +
    (sisaBaris > 0 ? `<p style="color:#666;">...dan ${sisaBaris} pesanan lainnya. Lihat menu Daftar Piutang untuk rincian lengkap.</p>` : '') +
    `</div>`;

  return { subject, html, text, total };
}

/**
 * Kirim ringkasan piutang yang lewat tenggat / mendekati tenggat ke email pemilik (OWNER_EMAIL).
 * Tidak mengirim email kosong: bila tidak ada pesanan yang perlu perhatian, hasilnya terkirim=false.
 * Setiap pengiriman yang berhasil dicatat ke audit log (PIUTANG_NOTIFIED).
 */
export async function kirimNotifikasiPiutang(opts: { mode: ModeNotifikasi; req?: Request }): Promise<HasilNotifikasi> {
  if (!isMailConfigured()) throw new AppError(ERRORS.MAIL_NOT_CONFIGURED);

  if (opts.mode === 'manual') {
    if (sedangMengirim || Date.now() - terakhirManualMs < COOLDOWN_MANUAL_MS) throw new AppError(ERRORS.MAIL_COOLDOWN);
  }
  if (sedangMengirim) throw new AppError(ERRORS.MAIL_COOLDOWN);
  sedangMengirim = true;

  try {
    const rows = await ambilPiutangPerhatian(todayWIB());
    const penerima = [...env.OWNER_EMAIL];
    if (rows.length === 0) return { terkirim: false, jumlah_pesanan: 0, total_sisa_piutang: 0, penerima };

    const pengirim =
      opts.mode === 'manual' && opts.req?.user
        ? `Dikirim oleh ${opts.req.user.fullName} (${opts.req.user.role})`
        : 'Pengingat otomatis harian';
    const mail = susunEmail(rows, pengirim);

    try {
      await sendMail({ to: penerima, subject: mail.subject, html: mail.html, text: mail.text });
    } catch (err) {
      logger.error('Gagal mengirim email notifikasi piutang', err, { mode: opts.mode });
      throw new AppError(ERRORS.MAIL_SEND_FAILED, undefined, { cause: err });
    }
    if (opts.mode === 'manual') terakhirManualMs = Date.now();

    await tulisAuditLog({
      adminId: opts.req?.user?.adminId ?? null,
      adminUsername: opts.req?.user?.username ?? 'sistem',
      actionType: 'PIUTANG_NOTIFIED',
      resourceType: 'Piutang',
      newValues: { mode: opts.mode, jumlah_pesanan: rows.length, jumlah_penerima: penerima.length, total_sisa_piutang: mail.total },
      ipAddress: opts.req?.clientIp ?? 'sistem',
      userAgent: opts.req?.userAgent ?? null,
    });

    return { terkirim: true, jumlah_pesanan: rows.length, total_sisa_piutang: mail.total, penerima };
  } finally {
    sedangMengirim = false;
  }
}

/** Untuk pengujian: setel ulang penjaga kirim ganda. */
export function resetNotifikasiState(): void {
  sedangMengirim = false;
  terakhirManualMs = 0;
}
