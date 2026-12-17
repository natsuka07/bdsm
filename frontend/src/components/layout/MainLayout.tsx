import { useEffect, useState } from 'react';
import { Menu } from 'lucide-react';
import { NavLink, Outlet, useNavigate } from 'react-router-dom';
import { useAuth } from '../../context/AuthContext';
import { SystemHealthWidget } from '../ui/SystemHealthWidget';

const linkClass = ({ isActive }: { isActive: boolean }) => `nav-item ${isActive ? 'active' : ''}`;
const SIDEBAR_STORAGE_KEY = 'sidebar_open';

function readInitialSidebarState(): boolean {
  try {
    const saved = localStorage.getItem(SIDEBAR_STORAGE_KEY);
    return saved === null ? true : saved === 'true';
  } catch {
    return true;
  }
}

export function MainLayout() {
  const { user, logout } = useAuth();
  const navigate = useNavigate();
  const [sidebarOpen, setSidebarOpen] = useState<boolean>(readInitialSidebarState);

  useEffect(() => {
    try {
      localStorage.setItem(SIDEBAR_STORAGE_KEY, String(sidebarOpen));
    } catch {
      // Abaikan jika storage tidak tersedia
    }
  }, [sidebarOpen]);

  const handleLogout = async () => {
    await logout();
    navigate('/login');
  };

  return (
    <div className="app-container">
      {/* Sidebar Navigasi Murni */}
      <aside className={`sidebar no-print ${sidebarOpen ? '' : 'sidebar-hidden'}`} aria-hidden={!sidebarOpen}>
        <div className="sidebar-header">
          <h2>Sekar Melati</h2>
          <small style={{ color: '#94a3b8' }}>Keuangan & Konveksi</small>
        </div>
        <nav className="sidebar-nav" aria-label="Menu utama">
          <NavLink to="/dashboard" className={linkClass}>Dashboard</NavLink>
          <NavLink to="/pesanan" className={linkClass}>Pesanan</NavLink>
          <NavLink to="/piutang" className={linkClass}>Daftar Piutang</NavLink>
          <NavLink to="/riwayat-transaksi" className={linkClass}>Riwayat Transaksi</NavLink>
          {(user?.role === 'Pemilik' || user?.role === 'Admin') && (
            <>
              <NavLink to="/pengeluaran" className={linkClass}>Pengeluaran</NavLink>
              <NavLink to="/laporan/laba-rugi" className={linkClass}>Laporan Laba/Rugi</NavLink>
            </>
          )}
          {user?.role === 'Pemilik' && (
            <>
              <NavLink to="/laporan/level-utang" className={linkClass}>Laporan Level Utang</NavLink>
              <NavLink to="/riwayat-aktivitas" className={linkClass}>Riwayat Aktivitas</NavLink>
            </>
          )}
          {(user?.role === 'Pemilik' || user?.role === 'Admin') && (
            <NavLink to="/laporan/ekspor" className={linkClass}>Ekspor Laporan</NavLink>
          )}
        </nav>
      </aside>

      {/* Area Konten Utama */}
      <main className="main-content">
        <header className="topbar no-print">
          <div className="topbar-left">
            <button
              type="button"
              className="sidebar-toggle-btn"
              onClick={() => setSidebarOpen((prev) => !prev)}
              aria-label={sidebarOpen ? 'Sembunyikan menu' : 'Tampilkan menu'}
              aria-expanded={sidebarOpen}
              title={sidebarOpen ? 'Sembunyikan menu' : 'Tampilkan menu'}
            >
              <Menu size={20} />
            </button>
            <div style={{ fontWeight: 600, color: 'var(--text-secondary)' }}>Sistem Keuangan CV Sekar Melati</div>
          </div>
          <div className="user-profile">
            <span>{user?.full_name}</span>
            <span className="role-badge">{user?.role}</span>
            <button type="button" className="btn btn-secondary btn-sm" onClick={handleLogout}>Keluar</button>
          </div>
        </header>
        <div className="content-body">
          <Outlet />
        </div>
      </main>

      {/* Widget Health Floating di Pojok Kiri Bawah */}
      <SystemHealthWidget />
    </div>
  );
}
