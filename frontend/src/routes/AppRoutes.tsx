import { HashRouter, Navigate, Route, Routes } from 'react-router-dom';
import { MainLayout } from '../components/layout/MainLayout';
import { ProtectedRoute } from '../components/routes/ProtectedRoute';
import { AuthProvider } from '../context/AuthContext';
import { RiwayatAktivitasPage } from '../pages/audit/RiwayatAktivitasPage';
import { ForgotPasswordPage } from '../pages/auth/ForgotPasswordPage';
import { LoginPage } from '../pages/auth/LoginPage';
import { DashboardPage } from '../pages/dashboard/DashboardPage';
import { EksporLaporanPage } from '../pages/laporan/EksporLaporanPage';
import { LabaRugiPage } from '../pages/laporan/LabaRugiPage';
import { LevelUtangPage } from '../pages/laporan/LevelUtangPage';
import { CatatPembayaranPage } from '../pages/pesanan/CatatPembayaranPage';
import { DetailPesananPage } from '../pages/pesanan/DetailPesananPage';
import { EditPesananPage } from '../pages/pesanan/EditPesananPage';
import { PesananListPage } from '../pages/pesanan/PesananListPage';
import { TambahPesananPage } from '../pages/pesanan/TambahPesananPage';
import { EditPengeluaranPage } from '../pages/pengeluaran/EditPengeluaranPage';
import { PengeluaranPage } from '../pages/pengeluaran/PengeluaranPage';
import { TambahPengeluaranPage } from '../pages/pengeluaran/TambahPengeluaranPage';
import { PiutangPage } from '../pages/piutang/PiutangPage';
import { RiwayatTransaksiPage } from '../pages/transaksi/RiwayatTransaksiPage';
import { SystemHealthPage } from '../pages/health/SystemHealthPage';

/** Rute mengikuti TSD 3.1 (Screen Inventory). */
export function AppRoutes() {
  return (
    <AuthProvider>
      <HashRouter>
        <Routes>
          <Route path="/login" element={<LoginPage />} />
          <Route path="/lupa-password" element={<ForgotPasswordPage />} />

          <Route element={<ProtectedRoute />}>
            <Route element={<MainLayout />}>
              <Route path="/dashboard" element={<DashboardPage />} />
              <Route path="/pesanan" element={<PesananListPage />} />
              <Route path="/pesanan/tambah" element={<TambahPesananPage />} />
              <Route path="/pesanan/:id" element={<DetailPesananPage />} />
              <Route path="/pesanan/:id/edit" element={<EditPesananPage />} />
              <Route path="/pesanan/:id/pembayaran" element={<CatatPembayaranPage />} />
              <Route path="/piutang" element={<PiutangPage />} />
              <Route path="/riwayat-transaksi" element={<RiwayatTransaksiPage />} />
              <Route path="/health" element={<SystemHealthPage />} />
            </Route>
          </Route>

          <Route element={<ProtectedRoute allowedRoles={['Pemilik', 'Admin']} />}>
            <Route element={<MainLayout />}>
              <Route path="/pengeluaran" element={<PengeluaranPage />} />
              <Route path="/pengeluaran/tambah" element={<TambahPengeluaranPage />} />
              <Route path="/pengeluaran/:id/edit" element={<EditPengeluaranPage />} />
              <Route path="/laporan/laba-rugi" element={<LabaRugiPage />} />
              <Route path="/laporan/ekspor" element={<EksporLaporanPage />} />
            </Route>
          </Route>

          <Route element={<ProtectedRoute allowedRoles={['Pemilik']} />}>
            <Route element={<MainLayout />}>
              <Route path="/laporan/level-utang" element={<LevelUtangPage />} />
              <Route path="/riwayat-aktivitas" element={<RiwayatAktivitasPage />} />
            </Route>
          </Route>

          {/* Alamat lama sebelum rute disamakan dengan TSD */}
          <Route path="/pesanan/baru" element={<Navigate to="/pesanan/tambah" replace />} />
          <Route path="/laporan" element={<Navigate to="/laporan/laba-rugi" replace />} />
          <Route path="/audit-logs" element={<Navigate to="/riwayat-aktivitas" replace />} />
          <Route path="*" element={<Navigate to="/dashboard" replace />} />
        </Routes>
      </HashRouter>
    </AuthProvider>
  );
}
