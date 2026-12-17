import express from "express";
import {
    createAccountController,
    updateAccountStatusController,
    listAccountsController,
} from "../controllers/account.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createAccountRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseJson = express.json({ limit: "8kb" });

    router.post(
        "/accounts",
        disableCaching,
        requireAuth,
        parseJson,
        createAccountController,
    );
    router.patch(
        "/accounts/:id/status",
        disableCaching,
        requireAuth,
        parseJson,
        updateAccountStatusController,
    );

    router.get(
        "/accounts",
        disableCaching,
        requireAuth,
        listAccountsController,
    );

    return router;
}
