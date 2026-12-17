/** Pastikan kolom active_jti tersedia di tabel admins (aman untuk DB lama maupun baru). */
export declare function ensureActiveJtiColumn(): Promise<boolean>;
/** Catat jti terbaru sebagai satu-satunya sesi aktif untuk admin ini (otomatis menggantikan sesi lama). */
export declare function setActiveSession(adminId: string, jti: string): Promise<void>;
/** Hapus sesi aktif jika jti cocok (dipanggil saat logout). */
export declare function clearActiveSession(adminId: string, jti: string): Promise<void>;
/** Cek apakah jti masih merupakan sesi aktif terbaru milik admin tersebut. */
export declare function isSessionActive(adminId: string, jti: string): Promise<boolean>;
//# sourceMappingURL=session-store.d.ts.map