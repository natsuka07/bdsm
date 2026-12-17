import { Router } from 'express';
import { authenticate } from '../../middlewares/authenticate';
import { validate } from '../../middlewares/validate';
import * as controller from './auth.controller';
import { forgotPasswordBody, loginBody, resetPasswordBody } from './auth.schema';

const router = Router();

// Public (AC-04: endpoint tanpa JWT)
router.post('/login', validate({ body: loginBody }), controller.login);
router.post('/forgot-password', validate({ body: forgotPasswordBody }), controller.forgotPassword);
router.post('/reset-password', validate({ body: resetPasswordBody }), controller.resetPassword);

// JWT wajib
router.get('/session', authenticate, controller.session);
router.post('/logout', authenticate, controller.logout);

export default router;
