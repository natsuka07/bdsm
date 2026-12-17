"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.generateNotaPdf = exports.generateLevelUtangPdf = exports.generateLabaRugiPdf = exports.PdfGeneratorService = void 0;
exports.formatRupiah = formatRupiah;
const pdfkit_1 = __importDefault(require("pdfkit"));
// Pastikan font standar pdfkit ikut terbawa oleh tracer/bundler serverless Vercel.
require("pdfkit/standard-fonts/Helvetica");
require("pdfkit/standard-fonts/HelveticaBold");
require("pdfkit/standard-fonts/HelveticaOblique");
require("pdfkit/standard-fonts/TimesBold");
require("pdfkit/standard-fonts/TimesBoldItalic");
const date_1 = require("../../utils/date");
/** Nominal Rupiah dengan pemisah titik ribuan, contoh: Rp 150.000 (BR-25). */
function formatRupiah(value) {
    const rounded = Math.round(Math.abs(value));
    const grouped = rounded.toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.');
    return `${value < 0 ? '-' : ''}Rp ${grouped}`;
}
const COMPANY_NAME = 'CV SEKAR MELATI';
const MARGIN = 50;
function formatAngka(value) {
    const rounded = Math.round(Math.abs(value));
    return `${value < 0 ? '-' : ''}${rounded.toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.')}`;
}
function formatTanggalIndo(value) {
    const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(value.trim());
    if (!m)
        return value;
    const bulan = date_1.NAMA_BULAN[Number(m[2]) - 1];
    if (!bulan)
        return value;
    return `${Number(m[3])} ${bulan} ${m[1]}`;
}
function render(title, build) {
    return new Promise((resolve, reject) => {
        const doc = new pdfkit_1.default({
            size: 'A4',
            margin: MARGIN,
            info: { Title: title, Author: COMPANY_NAME, Producer: COMPANY_NAME },
        });
        const chunks = [];
        doc.on('data', (chunk) => chunks.push(chunk));
        doc.on('end', () => resolve(Buffer.concat(chunks)));
        doc.on('error', reject);
        try {
            build(doc);
            doc.end();
        }
        catch (err) {
            reject(err);
        }
    });
}
/** Header resmi CV Sekar Melati (BR-25). */
function drawHeader(doc, subtitle, periode) {
    doc.font('Helvetica-Bold').fontSize(18).text(COMPANY_NAME, { align: 'center' });
    doc.moveDown(0.2);
    doc.font('Helvetica-Bold').fontSize(13).text(subtitle, { align: 'center' });
    if (periode) {
        doc.font('Helvetica').fontSize(11).text(periode, { align: 'center' });
    }
    doc.moveDown(0.6);
    const y = doc.y;
    doc.moveTo(MARGIN, y).lineTo(doc.page.width - MARGIN, y).lineWidth(1.5).stroke();
    doc.moveDown(1);
}
function drawFooter(doc, printedBy) {
    doc.font('Helvetica').fontSize(8).fillColor('#555555');
    doc.text(`Dicetak ${(0, date_1.formatWibDateTime)()} oleh ${printedBy}`, MARGIN, doc.page.height - MARGIN + 10, {
        align: 'left',
        lineBreak: false,
    });
    doc.fillColor('#000000');
}
class PdfGeneratorService {
    generateLabaRugiPdf(data, printedBy) {
        const periode = `Periode: ${date_1.NAMA_BULAN[data.bulan - 1]} ${data.tahun}`;
        return render(`Laporan Laba/Rugi ${periode}`, (doc) => {
            drawHeader(doc, 'LAPORAN LABA / RUGI', periode);
            const left = MARGIN;
            const right = doc.page.width - MARGIN;
            const rows = [
                ['Total Pemasukan (pembayaran diterima)', formatRupiah(data.total_pemasukan), false],
                ['Total Pengeluaran Operasional', formatRupiah(data.total_pengeluaran), false],
                [data.laba_rugi_bersih < 0 ? 'Rugi Bersih' : 'Laba Bersih', formatRupiah(data.laba_rugi_bersih), true],
            ];
            for (const [label, amount, bold] of rows) {
                const y = doc.y;
                if (bold) {
                    doc.moveTo(left, y).lineTo(right, y).lineWidth(0.8).stroke();
                    doc.moveDown(0.4);
                }
                const textY = doc.y;
                doc.font(bold ? 'Helvetica-Bold' : 'Helvetica').fontSize(12);
                doc.text(label, left, textY, { width: 300, lineBreak: false });
                doc.text(amount, left + 300, textY, { width: right - left - 300, align: 'right', lineBreak: false });
                doc.moveDown(1.2);
            }
            if (!data.ada_transaksi) {
                doc.moveDown(0.5);
                doc.font('Helvetica-Oblique').fontSize(10).text('Belum ada transaksi tercatat pada bulan ini.', left);
            }
            drawFooter(doc, printedBy);
        });
    }
    generateLevelUtangPdf(rows, printedBy, filterLevel) {
        return render('Laporan Level Utang', (doc) => {
            drawHeader(doc, 'LAPORAN LEVEL UTANG PELANGGAN', filterLevel ? `Filter level: ${filterLevel}` : undefined);
            const columns = [
                { title: 'Pelanggan', width: 150, align: 'left' },
                { title: 'Total Piutang', width: 95, align: 'right' },
                { title: 'Frekuensi', width: 85, align: 'left' },
                { title: 'Telat (hari)', width: 70, align: 'right' },
                { title: 'Level', width: 95, align: 'left' },
            ];
            const bottomLimit = doc.page.height - MARGIN - 30;
            const drawRow = (cells, bold) => {
                let x = MARGIN;
                const y = doc.y;
                doc.font(bold ? 'Helvetica-Bold' : 'Helvetica').fontSize(9);
                columns.forEach((col, i) => {
                    doc.text(cells[i] ?? '', x + 2, y, { width: col.width - 6, align: col.align, lineBreak: false, ellipsis: true });
                    x += col.width;
                });
                doc.y = y + 16;
                if (bold) {
                    doc.moveTo(MARGIN, doc.y - 3).lineTo(MARGIN + 495, doc.y - 3).lineWidth(0.8).stroke();
                }
            };
            if (rows.length === 0) {
                doc.font('Helvetica-Oblique').fontSize(11).text('Belum ada data piutang pelanggan untuk dianalisis.', MARGIN);
            }
            else {
                drawRow(columns.map((c) => c.title), true);
                for (const r of rows) {
                    if (doc.y > bottomLimit) {
                        doc.addPage();
                        drawRow(columns.map((c) => c.title), true);
                    }
                    drawRow([
                        r.nama_customer,
                        formatRupiah(r.total_piutang),
                        r.frekuensi_utang_kategori,
                        String(r.hari_keterlambatan),
                        r.level_utang,
                    ], false);
                }
            }
            drawFooter(doc, printedBy);
        });
    }
    /** Cetak Nota Pesanan format nota toko klasik (header monogram, tabel grid, Jumlah Rp.). */
    generateNotaPdf(data, printedBy) {
        return new Promise((resolve, reject) => {
            const margin = 42;
            const doc = new pdfkit_1.default({
                size: 'A4',
                margin,
                info: { Title: `Nota ${data.no_pesanan}`, Author: COMPANY_NAME, Producer: COMPANY_NAME },
            });
            const chunks = [];
            doc.on('data', (chunk) => chunks.push(chunk));
            doc.on('end', () => resolve(Buffer.concat(chunks)));
            doc.on('error', reject);
            try {
                const left = margin;
                const right = doc.page.width - margin;
                const width = right - left;
                const top = margin;
                // 1. Logo & Identitas Usaha Sekar Melati Konveksindo (kiri atas)
                const brandX = left;
                const brandW = 290;
                // Grafik swoosh SM (merah & biru) diposisikan di tengah atas blok brand
                const svgW = 180;
                const logoScale = 0.56;
                const logoOffsetX = brandX + (brandW - svgW * logoScale) / 2;
                const logoOffsetY = top;
                doc.save();
                doc.translate(logoOffsetX, logoOffsetY).scale(logoScale);
                doc
                    .path('M 122 10 C 98 2, 70 8, 74 22 C 78 34, 106 42, 104 54 C 102 68, 76 74, 52 70 C 74 68, 90 62, 92 52 C 94 42, 68 32, 66 20 C 64 8, 92 6, 122 10 Z')
                    .fill('#1E2C8A');
                doc
                    .path('M 8 72 C 24 50, 42 20, 62 22 C 74 23, 74 38, 84 38 C 96 38, 102 22, 118 24 C 132 26, 134 50, 148 52 C 158 53, 166 44, 172 36 C 164 52, 152 64, 138 62 C 122 60, 120 38, 110 38 C 98 38, 92 50, 78 48 C 66 46, 66 34, 56 34 C 42 34, 24 62, 8 72 Z')
                    .fill('#E61E25');
                doc.restore();
                // Teks identitas usaha di bawah swoosh (tanpa nomor telepon sesuai permintaan)
                doc.font('Times-BoldItalic').fontSize(15).fillColor('#1E2C8A').text('Sekar Melati', brandX, top + 44, {
                    width: brandW,
                    align: 'center',
                });
                doc
                    .font('Helvetica-Bold')
                    .fontSize(8.5)
                    .fillColor('#1E2C8A')
                    .text('KONVEKSINDO', brandX, top + 61, {
                    width: brandW,
                    align: 'center',
                    characterSpacing: 3.5,
                });
                doc.font('Helvetica-Bold').fontSize(9.5).fillColor('#E61E25').text('Garment and Printing', brandX, top + 72, {
                    width: brandW,
                    align: 'center',
                });
                doc.font('Helvetica-Bold').fontSize(9.5).fillColor('#E61E25').text('SOLO', brandX, top + 83, {
                    width: brandW,
                    align: 'center',
                });
                doc
                    .font('Times-Bold')
                    .fontSize(8)
                    .fillColor('#000000')
                    .text('Alamat:Jl.Bone Timur III,Banyunyar', brandX, top + 94, {
                    width: brandW,
                    align: 'center',
                });
                doc.font('Times-Bold').fontSize(8).fillColor('#000000').text('Banjarsari,Solo', brandX, top + 103, {
                    width: brandW,
                    align: 'center',
                });
                // 3. Blok Tanggal & Kepada (kanan atas)
                const rightColX = left + 310;
                const rightColW = right - rightColX;
                doc.font('Helvetica').fontSize(10.5).text(`Tanggal: ${formatTanggalIndo(data.tanggal_masuk)}`, rightColX, top + 4, {
                    width: rightColW,
                    align: 'left',
                    lineBreak: false,
                });
                doc.moveTo(rightColX + 46, top + 18).lineTo(right, top + 18).dash(1.5, { space: 2 }).lineWidth(0.8).stroke().undash();
                doc.font('Helvetica-Bold').fontSize(10.5).text('Kepada', rightColX, top + 26, {
                    width: rightColW,
                    align: 'center',
                });
                doc.font('Helvetica').fontSize(10).text(`Nama : ${data.nama_customer}`, rightColX + 4, top + 44, {
                    width: rightColW - 8,
                    align: 'left',
                    lineBreak: false,
                    ellipsis: true,
                });
                doc.moveTo(rightColX, top + 58).lineTo(right, top + 58).dash(1.5, { space: 2 }).lineWidth(0.8).stroke().undash();
                doc.font('Helvetica').fontSize(9.5).text(`No/Telp : ${data.no_kontak || '-'}`, rightColX + 4, top + 64, {
                    width: rightColW - 8,
                    align: 'left',
                    lineBreak: false,
                    ellipsis: true,
                });
                doc.moveTo(rightColX, top + 78).lineTo(right, top + 78).dash(1.5, { space: 2 }).lineWidth(0.8).stroke().undash();
                // 4. Baris NOTA NO. & Tenggat
                const notaBarY = top + 118;
                doc.font('Helvetica-Bold').fontSize(11).text('NOTA NO.', left, notaBarY, { lineBreak: false });
                doc.font('Helvetica-Bold').fontSize(11).text(data.no_pesanan, left + 62, notaBarY, { lineBreak: false });
                doc.moveTo(left, notaBarY + 15).lineTo(left + 190, notaBarY + 15).lineWidth(1).stroke();
                const tenggatLabel = `Tenggat: ${formatTanggalIndo(data.tenggat)}`;
                doc.font('Helvetica').fontSize(9.5).text(tenggatLabel, rightColX, notaBarY + 1, {
                    width: rightColW,
                    align: 'right',
                    lineBreak: false,
                });
                doc.moveTo(rightColX + 40, notaBarY + 15).lineTo(right, notaBarY + 15).dash(1.5, { space: 2 }).lineWidth(0.8).stroke().undash();
                // 5. Tabel Grid Utama (BANYAKNYA | NAMA BARANG | HARGA | JUMLAH)
                const tableTop = notaBarY + 22;
                const colWidths = [74, 241, 95, 101]; // total = 511 (A4 width 595.28 - 84 = 511.28)
                const colStarts = [
                    left,
                    left + colWidths[0],
                    left + colWidths[0] + colWidths[1],
                    left + colWidths[0] + colWidths[1] + colWidths[2],
                ];
                const tableRight = colStarts[3] + colWidths[3];
                const headerH = 24;
                const rowH = 24;
                const minRows = 12;
                const totalRows = Math.max(minRows, data.items.length);
                const columns = [
                    { title: 'BANYAKNYA', x: colStarts[0], width: colWidths[0] },
                    { title: 'NAMA BARANG', x: colStarts[1], width: colWidths[1] },
                    { title: 'HARGA', x: colStarts[2], width: colWidths[2] },
                    { title: 'JUMLAH', x: colStarts[3], width: colWidths[3] },
                ];
                const drawTableHeader = (startY) => {
                    doc.moveTo(left, startY).lineTo(tableRight, startY).lineWidth(1.5).stroke();
                    doc.font('Helvetica-Bold').fontSize(10);
                    columns.forEach((col) => {
                        doc.text(col.title, col.x + 4, startY + 7, {
                            width: col.width - 8,
                            align: 'center',
                            lineBreak: false,
                        });
                    });
                    doc.moveTo(left, startY + headerH).lineTo(tableRight, startY + headerH).lineWidth(1.2).stroke();
                };
                let currentY = tableTop;
                let segmentTop = tableTop;
                drawTableHeader(currentY);
                currentY += headerH;
                const pageBottom = doc.page.height - margin - 95;
                for (let idx = 0; idx < totalRows; idx++) {
                    if (currentY + rowH > pageBottom) {
                        // Tutup garis vertikal segmen halaman saat ini
                        for (const colX of colStarts.slice(1)) {
                            doc.moveTo(colX, segmentTop).lineTo(colX, currentY).lineWidth(0.9).stroke();
                        }
                        doc.addPage();
                        currentY = margin;
                        segmentTop = margin;
                        drawTableHeader(currentY);
                        currentY += headerH;
                    }
                    const item = data.items[idx];
                    if (item) {
                        doc.font('Helvetica').fontSize(9.5);
                        doc.text(String(item.kuantitas), colStarts[0] + 4, currentY + 7, {
                            width: colWidths[0] - 8,
                            align: 'center',
                            lineBreak: false,
                        });
                        doc.text(item.rincian_pesanan, colStarts[1] + 6, currentY + 7, {
                            width: colWidths[1] - 12,
                            align: 'left',
                            lineBreak: false,
                            ellipsis: true,
                        });
                        doc.text(formatAngka(item.harga_per_item), colStarts[2] + 4, currentY + 7, {
                            width: colWidths[2] - 8,
                            align: 'right',
                            lineBreak: false,
                        });
                        doc.text(formatAngka(item.subtotal), colStarts[3] + 4, currentY + 7, {
                            width: colWidths[3] - 8,
                            align: 'right',
                            lineBreak: false,
                        });
                    }
                    currentY += rowH;
                    const isLastRow = idx === totalRows - 1;
                    doc
                        .moveTo(left, currentY)
                        .lineTo(tableRight, currentY)
                        .lineWidth(isLastRow ? 1.2 : 0.7)
                        .stroke();
                }
                // Garis vertikal pemisah kolom (kolom HARGA/JUMLAH diteruskan sampai baris Jumlah Rp.)
                const totalRowH = 26;
                doc.moveTo(colStarts[1], segmentTop).lineTo(colStarts[1], currentY).lineWidth(0.9).stroke();
                doc.moveTo(colStarts[2], segmentTop).lineTo(colStarts[2], currentY).lineWidth(0.9).stroke();
                doc.moveTo(colStarts[3], segmentTop).lineTo(colStarts[3], currentY + totalRowH).lineWidth(1.1).stroke();
                // 6. Baris Jumlah Rp.
                doc.font('Helvetica-Bold').fontSize(10.5).text('Jumlah Rp.', colStarts[2] - 20, currentY + 7, {
                    width: colWidths[2] + 14,
                    align: 'right',
                    lineBreak: false,
                });
                doc.font('Helvetica-Bold').fontSize(10.5).text(formatAngka(data.harga_total), colStarts[3] + 4, currentY + 7, {
                    width: colWidths[3] - 8,
                    align: 'right',
                    lineBreak: false,
                });
                // Double bottom border di kolom JUMLAH (seperti pada contoh gambar)
                const totalBottomY = currentY + totalRowH;
                doc.moveTo(colStarts[3], totalBottomY).lineTo(tableRight, totalBottomY).lineWidth(1).stroke();
                doc.moveTo(colStarts[3], totalBottomY + 3).lineTo(tableRight, totalBottomY + 3).lineWidth(1).stroke();
                // 7. Ringkasan Pembayaran & Tanda Tangan di bawah tabel
                const summaryY = totalBottomY + 18;
                doc.font('Helvetica').fontSize(9);
                doc.text(`Status Pembayaran : ${data.status_pesanan}`, left, summaryY, { lineBreak: false });
                doc.text(`Total Dibayar     : ${formatRupiah(data.total_dibayar)}`, left, summaryY + 14, { lineBreak: false });
                doc.text(`Sisa Piutang      : ${formatRupiah(data.sisa_piutang)}`, left, summaryY + 28, { lineBreak: false });
                doc.font('Helvetica').fontSize(9.5).text('Hormat Kami,', right - 140, summaryY, {
                    width: 140,
                    align: 'center',
                });
                doc.font('Helvetica').fontSize(9).text(`(${data.dicatat_oleh || printedBy})`, right - 140, summaryY + 42, {
                    width: 140,
                    align: 'center',
                });
                drawFooter(doc, printedBy);
                doc.end();
            }
            catch (err) {
                reject(err);
            }
        });
    }
}
exports.PdfGeneratorService = PdfGeneratorService;
const pdfGeneratorService = new PdfGeneratorService();
exports.generateLabaRugiPdf = pdfGeneratorService.generateLabaRugiPdf.bind(pdfGeneratorService);
exports.generateLevelUtangPdf = pdfGeneratorService.generateLevelUtangPdf.bind(pdfGeneratorService);
exports.generateNotaPdf = pdfGeneratorService.generateNotaPdf.bind(pdfGeneratorService);
//# sourceMappingURL=pdf-generator.service.js.map