import { p, runQuery } from '../../config/database';

const activeSessions = new Map<string, string>();
let columnChecked = false;
let columnAvailable = false;

/** Pastikan kolom active_jti tersedia di tabel admins (aman untuk DB lama maupun baru). */
export async function ensureActiveJtiColumn(): Promise<boolean> {
  if (columnChecked) return columnAvailable;
  try {
    const check = await runQuery<{ ada: number }>(
      `SELECT 1 AS ada
         FROM sys.columns
        WHERE object_id = OBJECT_ID(N'dbo.admins')
          AND name = N'active_jti'`,
    );
    if (check.recordset.length === 0) {
      await runQuery('ALTER TABLE dbo.admins ADD active_jti NVARCHAR(64) NULL');
    }
    columnAvailable = true;
  } catch {
    columnAvailable = false;
  } finally {
    columnChecked = true;
  }
  return columnAvailable;
}

/** Catat jti terbaru sebagai satu-satunya sesi aktif untuk admin ini (otomatis menggantikan sesi lama). */
export async function setActiveSession(adminId: string, jti: string): Promise<void> {
  const key = adminId.toLowerCase();
  activeSessions.set(key, jti);
  if (await ensureActiveJtiColumn()) {
    await runQuery(
      `UPDATE dbo.admins SET active_jti = @jti WHERE admin_id = @admin_id`,
      [p.varchar('jti', jti, 64), p.uuid('admin_id', adminId)],
    );
  }
}

/** Hapus sesi aktif jika jti cocok (dipanggil saat logout). */
export async function clearActiveSession(adminId: string, jti: string): Promise<void> {
  const key = adminId.toLowerCase();
  if (activeSessions.get(key) === jti) {
    activeSessions.delete(key);
  }
  if (await ensureActiveJtiColumn()) {
    await runQuery(
      `UPDATE dbo.admins SET active_jti = NULL WHERE admin_id = @admin_id AND active_jti = @jti`,
      [p.uuid('admin_id', adminId), p.varchar('jti', jti, 64)],
    );
  }
}

/** Cek apakah jti masih merupakan sesi aktif terbaru milik admin tersebut. */
export async function isSessionActive(adminId: string, jti: string): Promise<boolean> {
  const key = adminId.toLowerCase();
  if (await ensureActiveJtiColumn()) {
    const res = await runQuery<{ active_jti: string | null }>(
      `SELECT active_jti FROM dbo.admins WHERE admin_id = @admin_id`,
      [p.uuid('admin_id', adminId)],
    );
    const dbJti = res.recordset[0]?.active_jti;
    if (dbJti) {
      activeSessions.set(key, dbJti);
      return dbJti === jti;
    }
    return false;
  }
  const memJti = activeSessions.get(key);
  return memJti === undefined ? true : memJti === jti;
}
