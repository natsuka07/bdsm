import { Link } from 'react-router-dom';
import {
  CartesianGrid,
  Line,
  LineChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import { Alert } from '../../components/ui/Alert';
import { useAuth } from '../../context/AuthContext';
import { useApiGet } from '../../hooks/useApiGet';
import { formatRupiah, NAMA_BULAN } from '../../lib/format';
import type { DashboardSummary } from '../../types/api';

function formatYAxisRupiah(value: number): string {
  if (value >= 1_000_000) return `Rp ${(value / 1_000_000).toFixed(1).replace(/\.0$/, '')} jt`;
  if (value >= 1_000) return `Rp ${Math.round(value / 1_000)} rb`;
  return `Rp ${value}`;
}

export function DashboardPage() {
  const { user } = useAuth();
  const canAccessPengeluaranDanLaporan = user?.role === 'Pemilik' || user?.role === 'Admin';
  const { data, loading, error, reload } = useApiGet<DashboardSummary>('/dashboard/summary');
  const periode = data ? `${NAMA_BULAN[data.bulan - 1]} ${data.tahun}` : '';
  const rugi = (data?.total_laba_rugi_bulan_ini ?? 0) < 0;
  const pemasukanHarian = data?.pemasukan_harian ?? [];
  const totalPemasukan =
    data?.total_pemasukan_bulan_ini ??
    pemasukanHarian.reduce((sum, item) => sum + item.total_pemasukan, 0);

  return (
    <div>
      <div className="page-header">
        <div>
          <h2>Dashboard</h2>
          {periode && <p className="page-subtitle">Ringkasan bulan {periode}</p>}
        </div>
        <div className="toolbar">
          <Link to="/pesanan/tambah" className="btn btn-primary">Tambah pesanan</Link>
          {canAccessPengeluaranDanLaporan && (
            <Link to="/pengeluaran/tambah" className="btn btn-secondary">Tambah pengeluaran</Link>
          )}
        </div>
      </div>

      {error && <Alert kind="error" onRetry={reload}>{error}</Alert>}

      <div className="grid-3">
        <Link to="/pesanan" className="stat-card stat-link">
          <div className="stat-label">Pesanan masuk bulan ini</div>
          <div className="stat-value">{loading ? '...' : (data?.total_pesanan_bulan_ini ?? 0)}</div>
        </Link>
        <Link to="/piutang" className="stat-card stat-link">
          <div className="stat-label">Total piutang aktif</div>
          <div className="stat-value">{loading ? '...' : formatRupiah(data?.total_piutang_aktif ?? 0)}</div>
        </Link>
        {canAccessPengeluaranDanLaporan && (
          <Link to="/laporan/laba-rugi" className="stat-card stat-link">
            <div className="stat-label">{rugi ? 'Rugi bersih bulan ini' : 'Laba bersih bulan ini'}</div>
            <div className="stat-value" style={{ color: rugi ? 'var(--danger-text)' : 'var(--status-lunas-text)' }}>
              {loading ? '...' : formatRupiah(data?.total_laba_rugi_bulan_ini ?? 0)}
            </div>
          </Link>
        )}
      </div>

      <section className="card" style={{ marginTop: '1.5rem', padding: '1.5rem' }} aria-label="Statistik Pemasukan">
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.75rem', marginBottom: '1.25rem' }}>
          <div>
            <h3 style={{ fontSize: '1.05rem', fontWeight: 600 }}>Statistik Pemasukan Harian</h3>
            <p className="page-subtitle" style={{ marginTop: '0.15rem' }}>
              {periode ? `Pemasukan pembayaran diterima bulan ${periode}` : 'Pemasukan pembayaran diterima bulan ini'}
            </p>
          </div>
          <div style={{ textAlign: 'right' }}>
            <div className="stat-label" style={{ marginBottom: 0 }}>Total pemasukan bulan ini</div>
            <div style={{ fontSize: '1.15rem', fontWeight: 700, color: 'var(--primary)' }}>
              {loading ? '...' : formatRupiah(totalPemasukan)}
            </div>
          </div>
        </div>

        {loading ? (
          <div style={{ height: 280, display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--text-secondary)' }}>
            Memuat grafik pemasukan...
          </div>
        ) : pemasukanHarian.length === 0 ? (
          <div style={{ height: 220, display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--text-secondary)' }}>
            Belum ada data statistik pemasukan untuk bulan ini.
          </div>
        ) : (
          <div style={{ width: '100%', height: 300 }}>
            <ResponsiveContainer width="100%" height="100%" minWidth={240} minHeight={240}>
              <LineChart data={pemasukanHarian} margin={{ top: 10, right: 16, left: 10, bottom: 5 }}>
                <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" />
                <XAxis
                  dataKey="hari"
                  tick={{ fontSize: 12, fill: '#64748b' }}
                  tickLine={false}
                  axisLine={{ stroke: '#cbd5e1' }}
                />
                <YAxis
                  tickFormatter={formatYAxisRupiah}
                  tick={{ fontSize: 12, fill: '#64748b' }}
                  tickLine={false}
                  axisLine={{ stroke: '#cbd5e1' }}
                  width={82}
                />
                <Tooltip
                  formatter={(value) => [formatRupiah(Number(value ?? 0)), 'Pemasukan']}
                  labelFormatter={(hari) => `Tanggal ${hari}${periode ? ` ${periode}` : ''}`}
                  contentStyle={{
                    borderRadius: '8px',
                    border: '1px solid #e2e8f0',
                    boxShadow: '0 4px 6px -1px rgba(0, 0, 0, 0.1)',
                  }}
                />
                <Line
                  type="monotone"
                  dataKey="total_pemasukan"
                  name="Pemasukan"
                  stroke="#0f766e"
                  strokeWidth={2.5}
                  dot={{ r: 3, fill: '#0f766e' }}
                  activeDot={{ r: 5 }}
                />
              </LineChart>
            </ResponsiveContainer>
          </div>
        )}
      </section>
    </div>
  );
}
