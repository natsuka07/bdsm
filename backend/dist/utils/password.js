"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.hashPassword = hashPassword;
exports.comparePassword = comparePassword;
exports.compareAgainstDummy = compareAgainstDummy;
const bcrypt_1 = __importDefault(require("bcrypt"));
const env_1 = require("../config/env");
/** bcrypt cost >= 12 (AC-05). Password plaintext tidak pernah disimpan atau di-log. */
function hashPassword(plain) {
    return bcrypt_1.default.hash(plain, env_1.env.BCRYPT_COST);
}
function comparePassword(plain, hash) {
    return bcrypt_1.default.compare(plain, hash);
}
let dummyHashPromise = null;
/**
 * Dipanggil saat username tidak ditemukan agar waktu respons mirip login dengan
 * username valid (mencegah enumerasi username lewat timing).
 */
async function compareAgainstDummy(plain) {
    dummyHashPromise ??= bcrypt_1.default.hash('dummy-password-for-timing', env_1.env.BCRYPT_COST);
    await bcrypt_1.default.compare(plain, await dummyHashPromise);
}
//# sourceMappingURL=password.js.map