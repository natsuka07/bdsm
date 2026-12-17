"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.signToken = signToken;
exports.verifyToken = verifyToken;
const node_crypto_1 = require("node:crypto");
const jsonwebtoken_1 = __importDefault(require("jsonwebtoken"));
const env_1 = require("../config/env");
const roles_1 = require("../constants/roles");
function signToken(input) {
    const jti = (0, node_crypto_1.randomUUID)();
    const token = jsonwebtoken_1.default.sign({ admin_id: input.adminId, role: input.role, username: input.username }, env_1.env.JWT_SECRET, { algorithm: 'HS256', expiresIn: env_1.env.JWT_EXPIRES_IN_SECONDS, jwtid: jti });
    return { token, jti, expiresIn: env_1.env.JWT_EXPIRES_IN_SECONDS };
}
/** Melempar error bila token tidak valid / kedaluwarsa. Hanya HS256 yang diterima. */
function verifyToken(token) {
    const decoded = jsonwebtoken_1.default.verify(token, env_1.env.JWT_SECRET, { algorithms: ['HS256'] });
    if (typeof decoded === 'string')
        throw new Error('Payload token tidak valid');
    const { admin_id, role, username, jti, iat, exp } = decoded;
    if (typeof admin_id !== 'string' ||
        typeof username !== 'string' ||
        typeof jti !== 'string' ||
        typeof iat !== 'number' ||
        typeof exp !== 'number' ||
        !(0, roles_1.isRole)(role)) {
        throw new Error('Payload token tidak lengkap');
    }
    return { admin_id, role, username, jti, iat, exp };
}
//# sourceMappingURL=jwt.js.map