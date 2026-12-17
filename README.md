sometaims

<img src="backend\absolutelyNecessary.gif" width="50%" alt="go search absolute disorder by acute dissaray">

## Struktur
```
.
├── backend/
│   ├── src/
│   │   ├── config/             # Konfigurasi database, env, dan Swagger UI
│   │   ├── constants/          # Kode error dan definisi role
│   │   ├── middlewares/        # Authenticate, authorize, error-handler, validate
│   │   ├── modules/            # Modul fitur backend (Admin, Auth, Pesanan, Piutang, Laporan, dll.)
│   │   ├── routes/             # Routing utama Express
│   │   ├── types/              # Type definitions dan interface API
│   │   ├── utils/              # Utility fungsi (JWT, logger, password, response)
│   │   ├── app.ts              # Express app setup
│   │   └── server.ts           # Entry point server backend
│   ├── .env.example
│   ├── package.json
│   └── tsconfig.json
├── database/
│   ├── functions/              # SQL Stored Functions (sisa piutang, total dibayar, dll.)
│   ├── schema/                 # DDL skema tabel dan indeks (01_tables_and_indexes.sql)
│   ├── security/               # Izin akses dan hak akses log audit
│   ├── seeds/                  # Data awal / seeding (level utang, admin)
│   ├── stored-procedures/      # Stored procedures (catat pembayaran, pesanan, pengeluaran)
│   ├── triggers/               # Database triggers untuk audit log dan pembaruan status
│   └── views/                  # Database views (laporan, daftar piutang, riwayat transaksi)
└── frontend/
    ├── src/
    │   ├── components/         # Komponen UI terpakai ulang, Layout, dan Protected Route
    │   ├── context/            # Context provider (AuthContext)
    │   ├── hooks/              # Custom React hooks (useApiGet)
    │   ├── lib/                # Helper modul (formatting, download, error handling)
    │   ├── pages/              # Halaman UI (Dashboard, Pesanan, Piutang, Laporan, Audit)
    │   ├── routes/             # Client-side routing (AppRoutes)
    │   ├── services/           # Service API client
    │   ├── styles/             # Global CSS
    │   ├── types/              # TypeScript types untuk API dan frontend
    │   ├── App.tsx             # Root component
    │   └── main.tsx            # Entry point Vite React
    ├── package.json
    └── vite.config.ts
```