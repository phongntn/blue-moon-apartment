import express from "express";
import {
    getApartmentDetailController,
    listApartmentsController,
    assignInitialOwnerController,
    transferApartmentOwnerController,
    updateApartmentStatusController,
    getApartmentStatusHistoryController,
} from "../controllers/apartment.controller.ts";

import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createApartmentRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);

    router.get(
        "/apartments",
        disableCaching,
        requireAuth,
        listApartmentsController,
    );
    router.get(
        "/apartments/:id",
        disableCaching,
        requireAuth,
        getApartmentDetailController,
    );

    router.post(
        "/apartments/:id/ownership-assignments",
        disableCaching,
        requireAuth,
        express.json({ limit: "8kb" }),
        assignInitialOwnerController,
    );

    router.post(
        "/apartments/:id/ownership-transfers",
        disableCaching,
        requireAuth,
        express.json({ limit: "8kb" }),
        transferApartmentOwnerController,
    );

    router.post(
        "/apartments/:id/status",
        disableCaching,
        requireAuth,
        express.json({ limit: "8kb" }),
        updateApartmentStatusController,
    );

    router.get(
        "/apartments/:id/status-history",
        disableCaching,
        requireAuth,
        getApartmentStatusHistoryController,
    );
    return router;
}
