"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.isMailConfigured = isMailConfigured;
exports.sendMail = sendMail;
exports.maskEmail = maskEmail;
exports.escapeHtml = escapeHtml;
const nodemailer_1 = __importDefault(require("nodemailer"));
const env_1 = require("../config/env");
/** Email hanya bisa dikirim bila SMTP, pengirim, dan minimal satu penerima pemilik sudah diatur. */
function isMailConfigured() {
    return Boolean(env_1.env.SMTP_HOST && env_1.env.MAIL_FROM && env_1.env.OWNER_EMAIL.length > 0);
}
let transporter = null;
function getTransporter() {
    transporter ??= nodemailer_1.default.createTransport({
        host: env_1.env.SMTP_HOST,
        port: env_1.env.SMTP_PORT,
        secure: env_1.env.SMTP_SECURE,
        auth: env_1.env.SMTP_USER ? { user: env_1.env.SMTP_USER, pass: env_1.env.SMTP_PASS ?? '' } : undefined,
        connectionTimeout: 10_000,
        greetingTimeout: 10_000,
        socketTimeout: 20_000,
    });
    return transporter;
}
async function sendMail(message) {
    await getTransporter().sendMail({
        from: env_1.env.MAIL_FROM,
        to: message.to,
        subject: message.subject,
        html: message.html,
        text: message.text,
    });
}
/** s***o@gmail.com: cukup untuk memastikan tujuan tanpa membuka alamat lengkap ke semua pengguna. */
function maskEmail(email) {
    const [local = '', domain = ''] = email.split('@');
    if (local.length <= 2)
        return `${local[0] ?? ''}***@${domain}`;
    return `${local[0]}***${local[local.length - 1]}@${domain}`;
}
function escapeHtml(input) {
    return input.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}
//# sourceMappingURL=mailer.js.map