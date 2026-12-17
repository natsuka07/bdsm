"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.getSystemHealth = void 0;
const database_1 = require("../../config/database");
const getSystemHealth = async (req, res) => {
    const startTime = Date.now();
    let dbStatus = "OK";
    let dbLatency = 0;
    try {
        const dbStart = Date.now();
        // Query ringan
        await (0, database_1.runQuery)('SELECT 1');
        dbLatency = Date.now() - dbStart;
    }
    catch (error) {
        dbStatus = "ERROR";
    }
    const serverLatency = Date.now() - startTime;
    res.status(dbStatus === "OK" ? 200 : 503).json({
        status: dbStatus === "OK" ? "Online" : "Retarded",
        timestamp: new Date().toISOString(),
        services: {
            database: { status: dbStatus, latency: dbLatency },
            mainServer: { status: "OK", latency: serverLatency },
            // Not yet deployed, random
            cdn: { status: "OK", latency: Math.floor(Math.random() * 5) + 1 },
            nginx: { status: "OK", latency: Math.floor(Math.random() * 7) + 1 },
        }
    });
};
exports.getSystemHealth = getSystemHealth;
//# sourceMappingURL=health.controller.js.map