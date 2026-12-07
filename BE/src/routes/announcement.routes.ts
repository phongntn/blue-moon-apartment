import express from "express";
import {
    archiveAnnouncementController,
    createAnnouncementController,
    editAnnouncementController,
    getAnnouncementController,
    listAnnouncementsController,
    publishAnnouncementController,
    readAnnouncementController,
} from "../controllers/announcement.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createAnnouncementRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseBody = express.json({ limit: "64kb" });

    router.get("/announcements", disableCaching, requireAuth, listAnnouncementsController);
    router.post("/announcements", disableCaching, requireAuth, parseBody, createAnnouncementController);
    router.get("/announcements/:announcementId", disableCaching, requireAuth, getAnnouncementController);
    router.put("/announcements/:announcementId", disableCaching, requireAuth, parseBody, editAnnouncementController);
    router.post("/announcements/:announcementId/publish", disableCaching, requireAuth, publishAnnouncementController);
    router.post("/announcements/:announcementId/archive", disableCaching, requireAuth, archiveAnnouncementController);
    router.post("/announcements/:announcementId/read", disableCaching, requireAuth, readAnnouncementController);

    return router;
}
