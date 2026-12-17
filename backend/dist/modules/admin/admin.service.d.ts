import type { Request } from 'express';
import { type AssignableRole } from '../../constants/roles';
import type { CreateAdminBody, ListAdminsQuery } from './admin.schema';
export declare class AdminService {
    listAdmins(query: ListAdminsQuery): Promise<{
        data: {
            admin_id: string;
            username: string;
            full_name: string;
            role: "Admin" | "Kasir" | "Pemilik";
            is_active: boolean;
            last_login_at: string | null;
            created_at: string;
        }[];
        meta: import("../../types/api-response").PaginationMeta;
    }>;
    /** Pemilik boleh melihat semua admin; Admin hanya dirinya sendiri (prinsip least privilege). */
    getAdmin(req: Request, id: string): Promise<{
        admin_id: string;
        username: string;
        full_name: string;
        role: "Admin" | "Kasir" | "Pemilik";
        is_active: boolean;
        last_login_at: string | null;
        created_at: string;
    }>;
    createAdmin(req: Request, body: CreateAdminBody): Promise<{
        admin_id: string;
        username: string;
        full_name: string;
        role: "Admin" | "Kasir" | "Pemilik";
    }>;
    updateRole(req: Request, id: string, role: AssignableRole): Promise<{
        admin_id: string;
        username: string;
        full_name: string;
        role: "Admin" | "Kasir" | "Pemilik";
        is_active: boolean;
        last_login_at: string | null;
        created_at: string;
    }>;
}
export declare const listAdmins: (query: ListAdminsQuery) => Promise<{
    data: {
        admin_id: string;
        username: string;
        full_name: string;
        role: "Admin" | "Kasir" | "Pemilik";
        is_active: boolean;
        last_login_at: string | null;
        created_at: string;
    }[];
    meta: import("../../types/api-response").PaginationMeta;
}>;
export declare const getAdmin: (req: Request, id: string) => Promise<{
    admin_id: string;
    username: string;
    full_name: string;
    role: "Admin" | "Kasir" | "Pemilik";
    is_active: boolean;
    last_login_at: string | null;
    created_at: string;
}>;
export declare const createAdmin: (req: Request, body: CreateAdminBody) => Promise<{
    admin_id: string;
    username: string;
    full_name: string;
    role: "Admin" | "Kasir" | "Pemilik";
}>;
export declare const updateRole: (req: Request, id: string, role: AssignableRole) => Promise<{
    admin_id: string;
    username: string;
    full_name: string;
    role: "Admin" | "Kasir" | "Pemilik";
    is_active: boolean;
    last_login_at: string | null;
    created_at: string;
}>;
//# sourceMappingURL=admin.service.d.ts.map