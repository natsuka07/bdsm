"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.susunEmail = susunEmail;
exports.kirimNotifikasiPiutang = kirimNotifikasiPiutang;
exports.resetNotifikasiState = resetNotifikasiState;
const database_1 = require("../../config/database");
const env_1 = require("../../config/env");
const error_codes_1 = require("../../constants/error-codes");
const date_1 = require("../../utils/date");
const logger_1 = require("../../utils/logger");
const mailer_1 = require("../../utils/mailer");
const audit_service_1 = require("../audit-log/audit.service");
const MAX_BARIS_EMAIL = 30;
const COOLDOWN_MANUAL_MS = 2 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;
let sedangMengirim = false;
let terakhirManualMs = 0;
const rupiah = new Intl.NumberFormat('id-ID', { style: 'currency', currency: 'IDR', maximumFractionDigits: 0 });
function addDays(dateStr, days) {
    return new Date(Date.parse(`${dateStr}T00:00:00Z`) + days * DAY_MS).toISOString().slice(0, 10);
}
function selisihHari(tenggat, hariIni) {
    return Math.round((Date.parse(`${tenggat}T00:00:00Z`) - Date.parse(`${hariIni}T00:00:00Z`)) / DAY_MS);
}
function labelStatus(selisih) {
    if (selisih < 0)
        return `Lewat ${-selisih} hari`;
    if (selisih === 0)
        return 'Jatuh tempo hari ini';
    return `Jatuh tempo ${selisih} hari lagi`;
}
/** Pesanan Belum Lunas yang sudah lewat tenggat atau jatuh tempo dalam N hari ke depan (WIB). */
async function ambilPiutangPerhatian(hariIni) {
    const batas = addDays(hariIni, env_1.env.PIUTANG_NOTIF_DUE_SOON_DAYS);
    const r = await (0, database_1.runQuery)(`SELECT nama_customer, no_pesanan, remaining_debt, tenggat
       FROM v_daftar_piutang
      WHERE tenggat <= @batas
      ORDER BY tenggat ASC, remaining_debt DESC, no_pesanan`, [database_1.p.date('batas', (0, date_1.toSqlDate)(batas))]);
    return r.recordset.map((row) => {
        const tenggat = (0, date_1.formatSqlDate)(row.tenggat) ?? '';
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
function formatTanggalId(value) {
    const [y, m, d] = value.split('-');
    return `${d}/${m}/${y}`;
}
/** Isi email. Nama pelanggan berasal dari input pengguna, jadi selalu di-escape di versi HTML. */
function susunEmail(rows, pengirim, waktu = new Date()) {
    const lewat = rows.filter((r) => r.lewat).length;
    const mendekati = rows.length - lewat;
    const total = rows.reduce((sum, r) => sum + r.sisa, 0);
    const tampil = rows.slice(0, MAX_BARIS_EMAIL);
    const sisaBaris = rows.length - tampil.length;
    const subject = `[Sekar Melati] Pengingat piutang: ${rows.length} pesanan perlu perhatian`;
    const ringkas = `${lewat} pesanan lewat tenggat dan ${mendekati} pesanan jatuh tempo dalam ${env_1.env.PIUTANG_NOTIF_DUE_SOON_DAYS} hari ke depan, total sisa piutang ${rupiah.format(total)}.`;
    const text = [
        'Pengingat Piutang - CV Sekar Melati',
        `Per ${(0, date_1.formatWibDateTime)(waktu)} | ${pengirim}`,
        '',
        ringkas,
        '',
        ...tampil.map((r) => `- ${r.pelanggan} | ${r.noPesanan} | sisa ${rupiah.format(r.sisa)} | tenggat ${formatTanggalId(r.tenggat)} | ${r.status}`),
        ...(sisaBaris > 0 ? [`...dan ${sisaBaris} pesanan lainnya (lihat menu Daftar Piutang).`] : []),
    ].join('\n');
    const th = 'style="text-align:left;padding:6px 10px;border-bottom:2px solid #ccc;"';
    const td = (extra = '') => `style="padding:6px 10px;border-bottom:1px solid #eee;${extra}"`;
    const htmlRows = tampil
        .map((r) => `<tr><td ${td()}>${(0, mailer_1.escapeHtml)(r.pelanggan)}</td><td ${td()}>${(0, mailer_1.escapeHtml)(r.noPesanan)}</td>` +
        `<td ${td('text-align:right;')}>${(0, mailer_1.escapeHtml)(rupiah.format(r.sisa))}</td>` +
        `<td ${td()}>${(0, mailer_1.escapeHtml)(formatTanggalId(r.tenggat))}</td>` +
        `<td ${td(r.lewat ? 'color:#b91c1c;font-weight:bold;' : '')}>${(0, mailer_1.escapeHtml)(r.status)}</td></tr>`)
        .join('');
    const html = `<div style="font-family:Arial,sans-serif;font-size:14px;color:#222;">` +
        `<h2 style="margin:0 0 4px;">Pengingat Piutang</h2>` +
        `<div style="color:#666;margin-bottom:12px;">CV Sekar Melati &middot; per ${(0, mailer_1.escapeHtml)((0, date_1.formatWibDateTime)(waktu))} &middot; ${(0, mailer_1.escapeHtml)(pengirim)}</div>` +
        `<p>${(0, mailer_1.escapeHtml)(ringkas)}</p>` +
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
async function kirimNotifikasiPiutang(opts) {
    if (!(0, mailer_1.isMailConfigured)())
        throw new error_codes_1.AppError(error_codes_1.ERRORS.MAIL_NOT_CONFIGURED);
    if (opts.mode === 'manual') {
        if (sedangMengirim || Date.now() - terakhirManualMs < COOLDOWN_MANUAL_MS)
            throw new error_codes_1.AppError(error_codes_1.ERRORS.MAIL_COOLDOWN);
    }
    if (sedangMengirim)
        throw new error_codes_1.AppError(error_codes_1.ERRORS.MAIL_COOLDOWN);
    sedangMengirim = true;
    try {
        const rows = await ambilPiutangPerhatian((0, date_1.todayWIB)());
        const penerima = [...env_1.env.OWNER_EMAIL];
        if (rows.length === 0)
            return { terkirim: false, jumlah_pesanan: 0, total_sisa_piutang: 0, penerima };
        const pengirim = opts.mode === 'manual' && opts.req?.user
            ? `Dikirim oleh ${opts.req.user.fullName} (${opts.req.user.role})`
            : 'Pengingat otomatis harian';
        const mail = susunEmail(rows, pengirim);
        try {
            await (0, mailer_1.sendMail)({ to: penerima, subject: mail.subject, html: mail.html, text: mail.text });
        }
        catch (err) {
            logger_1.logger.error('Gagal mengirim email notifikasi piutang', err, { mode: opts.mode });
            throw new error_codes_1.AppError(error_codes_1.ERRORS.MAIL_SEND_FAILED, undefined, { cause: err });
        }
        if (opts.mode === 'manual')
            terakhirManualMs = Date.now();
        await (0, audit_service_1.tulisAuditLog)({
            adminId: opts.req?.user?.adminId ?? null,
            adminUsername: opts.req?.user?.username ?? 'sistem',
            actionType: 'PIUTANG_NOTIFIED',
            resourceType: 'Piutang',
            newValues: { mode: opts.mode, jumlah_pesanan: rows.length, jumlah_penerima: penerima.length, total_sisa_piutang: mail.total },
            ipAddress: opts.req?.clientIp ?? 'sistem',
            userAgent: opts.req?.userAgent ?? null,
        });
        return { terkirim: true, jumlah_pesanan: rows.length, total_sisa_piutang: mail.total, penerima };
    }
    finally {
        sedangMengirim = false;
    }
}
/** Untuk pengujian: setel ulang penjaga kirim ganda. */
function resetNotifikasiState() {
    sedangMengirim = false;
    terakhirManualMs = 0;
}
//# sourceMappingURL=piutang-notifikasi.service.js.map