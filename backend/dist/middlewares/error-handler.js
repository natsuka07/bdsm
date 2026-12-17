"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.errorHandler = exports.notFoundHandler = void 0;
const error_codes_1 = require("../constants/error-codes");
const logger_1 = require("../utils/logger");
const response_1 = require("../utils/response");
/** 404 untuk route yang tidak dikenal. */
const notFoundHandler = (req, res) => {
    (0, response_1.sendError)(res, error_codes_1.ERRORS.NOT_FOUND_ROUTE.status, error_codes_1.ERRORS.NOT_FOUND_ROUTE.code, error_codes_1.ERRORS.NOT_FOUND_ROUTE.message);
    void req;
};
exports.notFoundHandler = notFoundHandler;
/**
 * Global error handler (AC-03): semua error diubah menjadi envelope JSON standar.
 * Detail teknis (stack trace, pesan driver) hanya masuk log server, tidak ke klien.
 */
const errorHandler = (err, req, res, _next) => {
    if (res.headersSent) {
        logger_1.logger.error('Error setelah respons terkirim', err, { path: req.path });
        return;
    }
    if (err instanceof error_codes_1.AppError) {
        if (err.status >= 500)
            logger_1.logger.error(`AppError ${err.code}`, err.cause ?? err, { path: req.path });
        (0, response_1.sendError)(res, err.status, err.code, err.message, err.details);
        return;
    }
    // Body JSON rusak / terlalu besar (dari express.json)
    const bodyErr = err;
    if (bodyErr?.type === 'entity.parse.failed') {
        (0, response_1.sendError)(res, error_codes_1.ERRORS.REQ_MALFORMED.status, error_codes_1.ERRORS.REQ_MALFORMED.code, error_codes_1.ERRORS.REQ_MALFORMED.message);
        return;
    }
    if (bodyErr?.type === 'entity.too.large') {
        (0, response_1.sendError)(res, 413, error_codes_1.ERRORS.REQ_MALFORMED.code, 'Data yang dikirim terlalu besar.');
        return;
    }
    // Kegagalan koneksi / query SQL Server -> ERR-SYS-01 (503)
    if ((0, error_codes_1.isDatabaseError)(err)) {
        logger_1.logger.error('Kesalahan database', err, { method: req.method, path: req.path });
        (0, response_1.sendError)(res, error_codes_1.ERRORS.SYS_DATABASE.status, error_codes_1.ERRORS.SYS_DATABASE.code, error_codes_1.ERRORS.SYS_DATABASE.message);
        return;
    }
    logger_1.logger.error('Kesalahan tidak terduga', err, { method: req.method, path: req.path });
    (0, response_1.sendError)(res, error_codes_1.ERRORS.SYS_UNEXPECTED.status, error_codes_1.ERRORS.SYS_UNEXPECTED.code, error_codes_1.ERRORS.SYS_UNEXPECTED.message);
};
exports.errorHandler = errorHandler;
//# sourceMappingURL=error-handler.js.map