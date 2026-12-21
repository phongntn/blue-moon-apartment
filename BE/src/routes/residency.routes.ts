import express from "express";
import {
    editResidentController,
    listAvailableResidentsController,
    listResidenciesController,
    moveInController,
    moveOutController,
} from "../controllers/residency.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createResidencyRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseBody = express.json({ limit: "8kb" });

    router.get("/apartments/:apartmentId/residencies", disableCaching, requireAuth, listResidenciesController);
    router.get("/apartments/:apartmentId/available-residents", disableCaching, requireAuth, listAvailableResidentsController);
    router.post("/apartments/:apartmentId/residencies", disableCaching, requireAuth, parseBody, moveInController);
    router.patch("/apartments/:apartmentId/residents/:residentId", disableCaching, requireAuth, parseBody, editResidentController);
    router.patch("/apartments/:apartmentId/residencies/:residencyId/move-out", disableCaching, requireAuth, parseBody, moveOutController);

    return router;
}
