import express from "express";
import {
    editReadingController,
    listReadingsController,
    recordReadingController,
} from "../controllers/utility-reading.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createUtilityReadingRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseBody = express.json({ limit: "8kb" });

    router.get("/utility-readings", disableCaching, requireAuth, listReadingsController);
    router.get("/apartments/:apartmentId/utility-readings", disableCaching, requireAuth, listReadingsController);
    router.post("/apartments/:apartmentId/utility-readings", disableCaching, requireAuth, parseBody, recordReadingController);
    router.patch("/apartments/:apartmentId/utility-readings/:readingId", disableCaching, requireAuth, parseBody, editReadingController);

    return router;
}
