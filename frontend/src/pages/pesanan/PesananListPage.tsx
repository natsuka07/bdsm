import { useState, type FormEvent } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { Alert } from '../../components/ui/Alert';
import { Pagination } from '../../components/ui/Pagination';
import { StatusBadge } from '../../components/ui/Badges';
import { StateRow } from '../../components/ui/StateRow';
import { useAuth } from '../../context/AuthContext';
import { useApiGet } from '../../hooks/useApiGet';
import { getErrorMessage } from '../../lib/errors';
import { formatRupiah, formatTanggal } from '../../lib/format';
import { api } from '../../services/api';
import type { PesananSummary } from '../../types/api';

export function PesananListPage() {
  const navigate = useNavigate();
  const { user } = useAuth();
  const isPemilik = user?.role === 'Pemilik';
  const locationState = useLocation().state as { flash?: string } | null;
  const [flashMessage, setFlashMessage] = useState<string | null>(locationState?.flash ?? null);
  const [deleteTarget, setDeleteTarget] = useState<PesananSummary | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [deleteError, setDeleteError] = useState<string | null>(null);
  const [searchInput, setSearchInput] = useState('');
  const [search, setSearch] = useState('');
  const [status, setStatus] = useState('');
  const [page, setPage] = useState(1);

  const { data, meta, loading, error, reload } = useApiGet<PesananSummary[]>('/pesanan', {
    search, status_pesanan: status, page, per_page: 15,
  });
  const rows = data ?? [];

  const onSearch = (e: FormEvent) => {
    e.preventDefault();
    setPage(1);
    setSearch(searchInput.trim());
  };

  const handleDelete = async () => {
    if (!deleteTarget || deleting) return;
    setDeleteError(null);
    setDeleting(true);
    try {
      await api.delete(`/pesanan/${deleteTarget.pesanan_id}`);
      setFlashMessage(`Pesanan ${deleteTarget.no_pesanan} berhasil dihapus.`);
      setDeleteTarget(null);
      reload();
    } catch (err) {
      setDeleteError(getErrorMessage(err, 'Gagal menghapus pesanan'));
    } finally {
      setDeleting(false);
    }
  };

  return (
    <div>
      <div className="page-header">
        <h2>Daftar Pesanan</h2>
        <Link to="/pesanan/tambah" className="btn btn-primary">Tambah pesanan</Link>
      </div>

      {flashMessage && <Alert kind="success">{flashMessage}</Alert>}
      {deleteError && <Alert kind="error">{deleteError}</Alert>}
      {deleteTarget && (
        <div className="card" style={{ borderColor: '#fca5a5', background: 'var(--danger-bg)', marginBottom: '1rem' }}>
          <p style={{ marginBottom: '0.75rem', fontWeight: 500 }}>
            Yakin ingin menghapus pesanan <strong>{deleteTarget.no_pesanan}</strong> ({deleteTarget.nama_customer})?
            Data pesanan, item, dan riwayat pembayarannya akan dihapus permanen.
          </p>
          <div className="toolbar">
            <button type="button" className="btn btn-danger btn-sm" onClick={handleDelete} disabled={deleting}>
              {deleting ? 'Menghapus...' : 'Ya, hapus pesanan'}
            </button>
            <button type="button" className="btn btn-secondary btn-sm" onClick={() => setDeleteTarget(null)} disabled={deleting}>
              Batal
            </button>
          </div>
        </div>
      )}

      <form className="card filters" onSubmit={onSearch} role="search">
        <input type="search" className="form-input" placeholder="Cari nama pelanggan atau no. pesanan"
          aria-label="Cari pesanan" value={searchInput} onChange={(e) => setSearchInput(e.target.value)} />
        <select className="form-select filter-select" aria-label="Filter status" value={status}
          onChange={(e) => { setStatus(e.target.value); setPage(1); }}>
          <option value="">Semua status</option>
          <option value="Belum Lunas">Belum Lunas</option>
          <option value="Lunas">Lunas</option>
        </select>
        <button type="submit" className="btn btn-secondary">Cari</button>
      </form>

      <div className="table-container card flush">
        <table className="data-table">
          <thead>
            <tr>
              <th>No. pesanan</th><th>Pelanggan</th><th>Tanggal masuk</th><th>Tenggat</th>
              <th className="num">Total</th><th className="num">Dibayar</th><th className="num">Sisa</th><th>Status</th>
              {isPemilik && <th>Aksi</th>}
            </tr>
          </thead>
          <tbody>
            <StateRow cols={isPemilik ? 9 : 8} loading={loading} error={error} onRetry={reload}
              isEmpty={rows.length === 0} emptyText="Belum ada data pesanan." />
            {!loading && !error && rows.map((row) => (
              <tr key={row.pesanan_id} className="row-link" onClick={() => navigate(`/pesanan/${row.pesanan_id}`)}>
                <td><Link to={`/pesanan/${row.pesanan_id}`} onClick={(e) => e.stopPropagation()}><strong>{row.no_pesanan}</strong></Link></td>
                <td>{row.nama_customer}</td>
                <td>{formatTanggal(row.tanggal_masuk)}</td>
                <td>{formatTanggal(row.tenggat)}</td>
                <td className="num">{formatRupiah(row.harga_total)}</td>
                <td className="num">{formatRupiah(row.total_dibayar)}</td>
                <td className={`num ${row.sisa_piutang > 0 ? 'text-danger' : ''}`}>{formatRupiah(row.sisa_piutang)}</td>
                <td><StatusBadge status={row.status_pesanan} /></td>
                {isPemilik && (
                  <td onClick={(e) => e.stopPropagation()}>
                    <button
                      type="button"
                      className="btn btn-danger btn-sm"
                      onClick={() => { setDeleteTarget(row); setDeleteError(null); }}
                    >
                      Hapus
                    </button>
                  </td>
                )}
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <Pagination meta={meta} page={page} onPage={setPage} label="pesanan" />
    </div>
  );
}
