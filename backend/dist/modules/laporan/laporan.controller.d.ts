import type { Request, Response } from 'express';
export declare function labaRugi(req: Request, res: Response): Promise<void>;
export declare function levelUtang(req: Request, res: Response): Promise<void>;
/** FSD-2.11: PDF dibuat penuh di memori dulu, sehingga kegagalan menghasilkan JSON error (bukan file rusak). */
export declare function exportPdf(req: Request, res: Response): Promise<void>;
//# sourceMappingURL=laporan.controller.d.ts.map