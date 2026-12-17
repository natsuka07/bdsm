"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.ensureActiveJtiColumn = ensureActiveJtiColumn;
exports.setActiveSession = setActiveSession;
exports.clearActiveSession = clearActiveSession;
exports.isSessionActive = isSessionActive;
const database_1 = require("../../config/database");
const activeSessions = new Map();
let columnChecked = false;
let columnAvailable = false;
/** Pastikan kolom active_jti tersedia di tabel admins (aman untuk DB lama maupun baru). */
async function ensureActiveJtiColumn() {
    if (columnChecked)
        return columnAvailable;
    try {
        const check = await (0, database_1.runQuery)(`SELECT 1 AS ada
         FROM sys.columns
        WHERE object_id = OBJECT_ID(N'dbo.admins')
          AND name = N'active_jti'`);
        if (check.recordset.length === 0) {
            await (0, database_1.runQuery)('ALTER TABLE dbo.admins ADD active_jti NVARCHAR(64) NULL');
        }
        columnAvailable = true;
    }
    catch {
        columnAvailable = false;
    }
    finally {
        columnChecked = true;
    }
    return columnAvailable;
}
/** Catat jti terbaru sebagai satu-satunya sesi aktif untuk admin ini (otomatis menggantikan sesi lama). */
async function setActiveSession(adminId, jti) {
    const key = adminId.toLowerCase();
    activeSessions.set(key, jti);
    if (await ensureActiveJtiColumn()) {
        await (0, database_1.runQuery)(`UPDATE dbo.admins SET active_jti = @jti WHERE admin_id = @admin_id`, [database_1.p.varchar('jti', jti, 64), database_1.p.uuid('admin_id', adminId)]);
    }
}
/** Hapus sesi aktif jika jti cocok (dipanggil saat logout). */
async function clearActiveSession(adminId, jti) {
    const key = adminId.toLowerCase();
    if (activeSessions.get(key) === jti) {
        activeSessions.delete(key);
    }
    if (await ensureActiveJtiColumn()) {
        await (0, database_1.runQuery)(`UPDATE dbo.admins SET active_jti = NULL WHERE admin_id = @admin_id AND active_jti = @jti`, [database_1.p.uuid('admin_id', adminId), database_1.p.varchar('jti', jti, 64)]);
    }
}
/** Cek apakah jti masih merupakan sesi aktif terbaru milik admin tersebut. */
async function isSessionActive(adminId, jti) {
    const key = adminId.toLowerCase();
    if (await ensureActiveJtiColumn()) {
        const res = await (0, database_1.runQuery)(`SELECT active_jti FROM dbo.admins WHERE admin_id = @admin_id`, [database_1.p.uuid('admin_id', adminId)]);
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
//# sourceMappingURL=session-store.js.map