import { useState } from 'react';
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom';
import { Alert } from '../../components/ui/Alert';
import { StatusBadge } from '../../components/ui/Badges';
import { useAuth } from '../../context/AuthContext';
import { useApiGet } from '../../hooks/useApiGet';
import { downloadPdf } from '../../lib/download';
import { getErrorMessage } from '../../lib/errors';
import { formatRupiah, formatTanggal, NAMA_BULAN } from '../../lib/format';
import { api } from '../../services/api';
import type { PesananDetail } from '../../types/api';

/** SCR-05: nota pesanan (hanya baca). Pembayaran dicatat di SCR-06. */
export function DetailPesananPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const { user } = useAuth();
  const canEdit = user?.role === 'Admin' || user?.role === 'Pemilik' || user?.role === 'Kasir';
  const canDelete = user?.role === 'Pemilik';
  const flash = (useLocation().state as { flash?: string } | null)?.flash;
  const { data: d, loading, error, reload } = useApiGet<PesananDetail>(`/pesanan/${id}`);
  const [downloadingPdf, setDownloadingPdf] = useState(false);
  const [pdfError, setPdfError] = useState<string | null>(null);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [deleteError, setDeleteError] = useState<string | null>(null);

  const handleDownloadPdf = async () => {
    if (!id) return;
    setPdfError(null);
    setDownloadingPdf(true);
    try {
      await downloadPdf(`/pesanan/${id}/nota`, {});
    } catch (err) {
      setPdfError(err instanceof Error ? err.message : 'Gagal mengunduh PDF nota');
    } finally {
      setDownloadingPdf(false);
    }
  };

  const handleDelete = async () => {
    if (!id || !d || deleting) return;
    setDeleteError(null);
    setDeleting(true);
    try {
      await api.delete(`/pesanan/${id}`);
      navigate('/pesanan', {
        replace: true,
        state: { flash: `Pesanan ${d.no_pesanan} berhasil dihapus.` },
      });
    } catch (err) {
      setDeleteError(getErrorMessage(err, 'Gagal menghapus pesanan'));
    } finally {
      setDeleting(false);
    }
  };

  if (loading) return <div>Memuat detail pesanan...</div>;
  if (error || !d) {
    return (
      <div>
        <Alert kind="error" onRetry={reload}>{error ?? 'Pesanan tidak ditemukan.'}</Alert>
        <Link to="/pesanan" className="btn btn-secondary">Kembali ke daftar pesanan</Link>
      </div>
    );
  }

  const minNotaRows = 12;
  const emptyRowCount = Math.max(0, minNotaRows - d.items.length);
  const formatTanggalIndo = (value: string) => {
    const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(value.trim());
    if (!m) return value;
    const bulan = NAMA_BULAN[Number(m[2]) - 1];
    return bulan ? `${Number(m[3])} ${bulan} ${m[1]}` : value;
  };

  return (
    <div>
      <div className="no-print">
        <div className="page-header">
          <div>
            <h2>Nota Pesanan {d.no_pesanan}</h2>
            <p className="page-subtitle">Dicatat oleh {d.dicatat_oleh}</p>
          </div>
          <div className="toolbar no-print">
            {d.status_pesanan === 'Belum Lunas' && (
              <Link to={`/pesanan/${d.pesanan_id}/pembayaran`} className="btn btn-primary">Catat pembayaran</Link>
            )}
            {canEdit && (
              <Link to={`/pesanan/${d.pesanan_id}/edit`} className="btn btn-secondary">Edit pesanan</Link>
            )}
            <button type="button" className="btn btn-secondary" onClick={handleDownloadPdf} disabled={downloadingPdf}>
              {downloadingPdf ? 'Menyiapkan PDF...' : 'Cetak nota'}
            </button>
            {canDelete && (
              <button
                type="button"
                className="btn btn-danger"
                onClick={() => { setConfirmDelete(true); setDeleteError(null); }}
                disabled={deleting}
              >
                Hapus pesanan
              </button>
            )}
            <Link to="/pesanan" className="btn btn-secondary">Kembali</Link>
          </div>
        </div>

        {deleteError && <Alert kind="error">{deleteError}</Alert>}
        {confirmDelete && (
          <div className="card" style={{ borderColor: '#fca5a5', background: 'var(--danger-bg)', marginBottom: '1rem' }}>
            <p style={{ marginBottom: '0.75rem', fontWeight: 500 }}>
              Yakin ingin menghapus pesanan <strong>{d.no_pesanan}</strong>? Data pesanan, item, dan riwayat pembayarannya akan dihapus permanen.
            </p>
            <div className="toolbar">
              <button type="button" className="btn btn-danger btn-sm" onClick={handleDelete} disabled={deleting}>
                {deleting ? 'Menghapus...' : 'Ya, hapus pesanan'}
              </button>
              <button type="button" className="btn btn-secondary btn-sm" onClick={() => setConfirmDelete(false)} disabled={deleting}>
                Batal
              </button>
            </div>
          </div>
        )}
        {pdfError && <Alert kind="error">{pdfError}</Alert>}
        {flash && <Alert kind="success">{flash}</Alert>}

        <div className="grid-3">
          <div className="card">
            <div className="stat-label">Pelanggan</div>
            <div className="stat-value stat-small">{d.customer.nama_customer}</div>
            <div className="muted">{d.customer.no_kontak}</div>
          </div>
          <div className="card">
            <div className="stat-label">Tagihan</div>
            <dl className="kv">
              <div><dt>Total</dt><dd>{formatRupiah(d.harga_total)}</dd></div>
              <div><dt>Dibayar</dt><dd>{formatRupiah(d.total_dibayar)}</dd></div>
              <div><dt>Sisa piutang</dt><dd className={d.sisa_piutang > 0 ? 'text-danger' : ''}>{formatRupiah(d.sisa_piutang)}</dd></div>
            </dl>
          </div>
          <div className="card">
            <div className="stat-label">Status</div>
            <div style={{ margin: '0.4rem 0' }}><StatusBadge status={d.status_pesanan} /></div>
            <dl className="kv">
              <div><dt>Tanggal masuk</dt><dd>{formatTanggal(d.tanggal_masuk)}</dd></div>
              <div><dt>Tenggat</dt><dd>{formatTanggal(d.tenggat)}</dd></div>
              {d.tanggal_lunas && <div><dt>Lunas pada</dt><dd>{formatTanggal(d.tanggal_lunas)}</dd></div>}
            </dl>
          </div>
        </div>

        <div className="card">
          <h3 className="card-title">Rincian pesanan</h3>
          <div className="table-container">
            <table className="data-table">
              <thead><tr><th>Rincian</th><th className="num">Qty</th><th className="num">Harga per item</th><th className="num">Subtotal</th></tr></thead>
              <tbody>
                {d.items.map((item, i) => (
                  <tr key={item.item_id ?? i}>
                    <td>{item.rincian_pesanan}</td>
                    <td className="num">{item.kuantitas}</td>
                    <td className="num">{formatRupiah(item.harga_per_item)}</td>
                    <td className="num">{formatRupiah(item.subtotal)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        <div className="card">
          <h3 className="card-title">Riwayat pembayaran</h3>
          <div className="table-container">
            <table className="data-table">
              <thead><tr><th>Tanggal</th><th>Jenis</th><th className="num">Nominal</th></tr></thead>
              <tbody>
                {d.riwayat_pembayaran.length === 0 ? (
                  <tr><td colSpan={3} className="state-cell">Belum ada pembayaran tercatat.</td></tr>
                ) : (
                  d.riwayat_pembayaran.map((p) => (
                    <tr key={p.pembayaran_id}>
                      <td>{formatTanggal(p.tanggal_bayar)}</td>
                      <td><span className="badge badge-rendah">{p.jenis_pembayaran}</span></td>
                      <td className="num">{formatRupiah(p.jumlah)}</td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>
        </div>
      </div>

      <div className="nota-print-only">
        <div className="nota-sheet">
          <div className="nota-header">
            <div className="nota-brand">
              <div className="nota-logo-block">
                <svg
                  className="nota-logo-svg"
                  viewBox="0 0 180 78"
                  aria-hidden="true"
                >
                  <path
                    d="M 122 10 C 98 2, 70 8, 74 22 C 78 34, 106 42, 104 54 C 102 68, 76 74, 52 70 C 74 68, 90 62, 92 52 C 94 42, 68 32, 66 20 C 64 8, 92 6, 122 10 Z"
                    fill="#1E2C8A"
                  />
                  <path
                    d="M 8 72 C 24 50, 42 20, 62 22 C 74 23, 74 38, 84 38 C 96 38, 102 22, 118 24 C 132 26, 134 50, 148 52 C 158 53, 166 44, 172 36 C 164 52, 152 64, 138 62 C 122 60, 120 38, 110 38 C 98 38, 92 50, 78 48 C 66 46, 66 34, 56 34 C 42 34, 24 62, 8 72 Z"
                    fill="#E61E25"
                  />
                </svg>
                <div className="nota-company-name">Sekar Melati</div>
                <div className="nota-company-konveksindo">KONVEKSINDO</div>
                <div className="nota-company-garment">Garment and Printing</div>
                <div className="nota-company-solo">SOLO</div>
                <div className="nota-company-address">
                  Alamat:Jl.Bone Timur III,Banyunyar
                  <br />
                  Banjarsari,Solo
                </div>
              </div>
            </div>

            <div className="nota-meta-right">
              <div className="nota-dotted-row">Tanggal: {formatTanggalIndo(d.tanggal_masuk)}</div>
              <div className="nota-kepada-label">Kepada</div>
              <div className="nota-dotted-row">Nama : {d.customer.nama_customer}</div>
              <div className="nota-dotted-row">No/Telp : {d.customer.no_kontak || '-'}</div>
            </div>
          </div>

          <div className="nota-number-bar">
            <div className="nota-no-text">NOTA NO. {d.no_pesanan}</div>
            <div className="nota-tenggat-text">Tenggat: {formatTanggalIndo(d.tenggat)}</div>
          </div>

          <table className="nota-table">
            <thead>
              <tr>
                <th style={{ width: '14%' }}>BANYAKNYA</th>
                <th style={{ width: '46%' }}>NAMA BARANG</th>
                <th style={{ width: '20%' }}>HARGA</th>
                <th style={{ width: '20%' }}>JUMLAH</th>
              </tr>
            </thead>
            <tbody>
              {d.items.map((item, idx) => {
                const subtotal = item.subtotal ?? item.kuantitas * item.harga_per_item;
                return (
                  <tr key={item.item_id ?? idx}>
                    <td style={{ textAlign: 'center' }}>{item.kuantitas}</td>
                    <td>{item.rincian_pesanan}</td>
                    <td style={{ textAlign: 'right' }}>{item.harga_per_item.toLocaleString('id-ID')}</td>
                    <td style={{ textAlign: 'right' }}>{subtotal.toLocaleString('id-ID')}</td>
                  </tr>
                );
              })}
              {Array.from({ length: emptyRowCount }).map((_, idx) => (
                <tr key={`empty-${idx}`}>
                  <td>&nbsp;</td>
                  <td>&nbsp;</td>
                  <td>&nbsp;</td>
                  <td>&nbsp;</td>
                </tr>
              ))}
              <tr className="nota-total-row">
                <td colSpan={3} className="nota-total-label">Jumlah Rp.</td>
                <td className="nota-total-value">{d.harga_total.toLocaleString('id-ID')}</td>
              </tr>
            </tbody>
          </table>

          <div className="nota-footer-summary">
            <div>
              <div>Status Pembayaran : {d.status_pesanan}</div>
              <div>Total Dibayar : Rp {d.total_dibayar.toLocaleString('id-ID')}</div>
              <div>Sisa Piutang : Rp {d.sisa_piutang.toLocaleString('id-ID')}</div>
            </div>
            <div className="nota-sign-box">
              <div>Hormat Kami,</div>
              <div className="nota-sign-space" />
              <div>({d.dicatat_oleh})</div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
