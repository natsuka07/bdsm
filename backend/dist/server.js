"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
const app_1 = __importDefault(require("./app"));
const database_1 = require("./config/database");
const env_1 = require("./config/env");
const logger_1 = require("./utils/logger");
let server;
async function start() {
    await (0, database_1.connectDatabase)(); // gagal cepat bila database tidak bisa dihubungi
    server = app_1.default.listen(env_1.env.PORT, () => {
        logger_1.logger.info(`API berjalan di port ${env_1.env.PORT}`, {
            env: env_1.env.NODE_ENV,
            docs: env_1.env.ENABLE_SWAGGER ? `/api-docs` : 'nonaktif',
        });
    });
}
async function shutdown(signal) {
    logger_1.logger.info(`Menerima ${signal}, menutup server...`);
    const force = setTimeout(() => process.exit(1), 10_000);
    force.unref();
    try {
        if (server)
            await new Promise((resolve) => server.close(() => resolve()));
        await (0, database_1.closeDatabase)();
    }
    finally {
        process.exit(0);
    }
}
process.on('SIGINT', () => void shutdown('SIGINT'));
process.on('SIGTERM', () => void shutdown('SIGTERM'));
process.on('unhandledRejection', (reason) => logger_1.logger.error('unhandledRejection', reason));
process.on('uncaughtException', (err) => {
    logger_1.logger.error('uncaughtException', err);
    process.exit(1);
});
start().catch((err) => {
    logger_1.logger.error('Gagal menjalankan server', err);
    process.exit(1);
});
//# sourceMappingURL=server.js.map