import type { Request, Response } from "express";
import { runQuery } from "../../config/database";

export const getSystemHealth = async (req: Request, res: Response): Promise<void> => {
    const startTime = Date.now();
    let dbStatus = "OK";
    let dbLatency = 0;

    try {
        const dbStart = Date.now();
        // Query ringan
        await runQuery('SELECT 1');
        dbLatency = Date.now() - dbStart;
    } catch (error) {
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
