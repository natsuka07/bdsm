import { useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { Alert } from '../../components/ui/Alert';
import { Pagination } from '../../components/ui/Pagination';
import { StateRow } from '../../components/ui/StateRow';
import { useAuth } from '../../context/AuthContext';
import { useApiGet } from '../../hooks/useApiGet';
import { getErrorMessage } from '../../lib/errors';
import { formatRupiah, formatTanggal } from '../../lib/format';
import { api } from '../../services/api';
import type { PengeluaranRow } from '../../types/api';

/** SCR-09: daftar pengeluaran operasional. */
export function PengeluaranPage() {
  const { user } = useAuth();
  const canEdit = user?.role === 'Pemilik' || user?.role === 'Admin';
  const canDelete = user?.role === 'Pemilik';
  const locationFlash = (useLocation().state as { flash?: string } | null)?.flash ?? null;
  const [flashMessage, setFlashMessage] = useState<string | null>(locationFlash);
  const [deleteTarget, setDeleteTarget] = useState<PengeluaranRow | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [deleteError, setDeleteError] = useState<string | null>(null);
  const [page, setPage] = useState(1);
  const { data, meta, loading, error, reload } = useApiGet<PengeluaranRow[]>('/pengeluaran', { page, per_page: 15 });
  const rows = data ?? [];

  const handleDelete = async () => {
    if (!deleteTarget || deleting) return;
    setDeleteError(null);
    setDeleting(true);
    try {
      await api.delete(`/pengeluaran/${deleteTarget.pengeluaran_id}`);
      setFlashMessage(
        `Pengeluaran ${deleteTarget.kategori_pengeluaran} (${formatRupiah(deleteTarget.jumlah)}) berhasil dihapus.`,
      );
      setDeleteTarget(null);
      reload();
    } catch (err) {
      setDeleteError(getErrorMessage(err, 'Gagal menghapus pengeluaran'));
    } finally {
      setDeleting(false);
    }
  };

  return (
    <div>
      <div className="page-header">
        <h2>Pengeluaran Operasional</h2>
        <Link to="/pengeluaran/tambah" className="btn btn-primary">Tambah pengeluaran</Link>
      </div>

      {flashMessage && <Alert kind="success">{flashMessage}</Alert>}
      {deleteError && <Alert kind="error">{deleteError}</Alert>}
      {deleteTarget && (
        <div className="card" style={{ borderColor: '#fca5a5', background: 'var(--danger-bg)', marginBottom: '1rem' }}>
          <p style={{ marginBottom: '0.75rem', fontWeight: 500 }}>
            Yakin ingin menghapus pengeluaran <strong>{deleteTarget.kategori_pengeluaran}</strong> sebesar{' '}
            <strong>{formatRupiah(deleteTarget.jumlah)}</strong> ({formatTanggal(deleteTarget.tanggal_pengeluaran)})?
          </p>
          <div className="toolbar">
            <button type="button" className="btn btn-danger btn-sm" onClick={handleDelete} disabled={deleting}>
              {deleting ? 'Menghapus...' : 'Ya, hapus pengeluaran'}
            </button>
            <button type="button" className="btn btn-secondary btn-sm" onClick={() => setDeleteTarget(null)} disabled={deleting}>
              Batal
            </button>
          </div>
        </div>
      )}

      <div className="table-container card flush">
        <table className="data-table">
          <thead>
            <tr>
              <th>Tanggal</th><th>Kategori</th><th className="num">Nominal</th><th>Keterangan</th>
              {canEdit && <th>Aksi</th>}
            </tr>
          </thead>
          <tbody>
            <StateRow cols={canEdit ? 5 : 4} loading={loading} error={error} onRetry={reload}
              isEmpty={rows.length === 0} emptyText="Belum ada pengeluaran tercatat." />
            {!loading && !error && rows.map((r) => (
              <tr key={r.pengeluaran_id}>
                <td>{formatTanggal(r.tanggal_pengeluaran)}</td>
                <td>{r.kategori_pengeluaran}</td>
                <td className="num">{formatRupiah(r.jumlah)}</td>
                <td>{r.keterangan ?? '-'}</td>
                {canEdit && (
                  <td>
                    <div className="toolbar">
                      <Link to={`/pengeluaran/${r.pengeluaran_id}/edit`} className="btn btn-secondary btn-sm">
                        Edit
                      </Link>
                      {canDelete && (
                        <button
                          type="button"
                          className="btn btn-danger btn-sm"
                          onClick={() => { setDeleteTarget(r); setDeleteError(null); }}
                        >
                          Hapus
                        </button>
                      )}
                    </div>
                  </td>
                )}
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <Pagination meta={meta} page={page} onPage={setPage} label="pengeluaran" />
    </div>
  );
}
