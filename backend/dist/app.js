"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
const cookie_parser_1 = __importDefault(require("cookie-parser"));
const cors_1 = __importDefault(require("cors"));
const express_1 = __importDefault(require("express"));
const helmet_1 = __importDefault(require("helmet"));
const swagger_ui_express_1 = __importDefault(require("swagger-ui-express"));
const env_1 = require("./config/env");
const swagger_1 = require("./config/swagger");
const error_handler_1 = require("./middlewares/error-handler");
const session_context_1 = require("./middlewares/session-context");
const routes_1 = __importDefault(require("./routes"));
const app = (0, express_1.default)();
app.set('trust proxy', env_1.env.TRUST_PROXY); // IP klien benar di belakang Nginx
app.disable('x-powered-by');
// Swagger UI memakai skrip inline, jadi dipasang sebelum helmet (CSP).
if (env_1.env.ENABLE_SWAGGER) {
    app.use('/api-docs', swagger_ui_express_1.default.serve, swagger_ui_express_1.default.setup(swagger_1.swaggerSpec));
}
app.use((0, helmet_1.default)());
app.use((0, cors_1.default)({
    origin: env_1.env.CORS_ORIGIN,
    credentials: true,
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Authorization', 'Content-Type'],
    exposedHeaders: ['Content-Disposition'],
}));
app.use(express_1.default.json({ limit: '100kb' }));
app.use((0, cookie_parser_1.default)());
app.use(session_context_1.sessionContext);
// Liveness untuk Nginx / monitoring; tidak menyentuh database dan tidak membuka data apa pun.
app.get('/health', (_req, res) => {
    res.json({ status: 'ok' });
});
app.use('/api/v1', routes_1.default);
app.use(error_handler_1.notFoundHandler);
app.use(error_handler_1.errorHandler);
exports.default = app;
//# sourceMappingURL=app.js.map