import express from "express";
import {
    getRequestController,
    listCategoriesController,
    listRequestsController,
    replyController,
    submitRequestController,
    updateStatusController,
} from "../controllers/service-request.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createServiceRequestRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseBody = express.json({ limit: "16kb" });

    router.get("/request-categories", disableCaching, requireAuth, listCategoriesController);
    router.post("/service-requests", disableCaching, requireAuth, parseBody, submitRequestController);
    router.get("/service-requests", disableCaching, requireAuth, listRequestsController);
    router.get("/service-requests/:requestId", disableCaching, requireAuth, getRequestController);
    router.post("/service-requests/:requestId/status", disableCaching, requireAuth, parseBody, updateStatusController);
    router.post("/service-requests/:requestId/replies", disableCaching, requireAuth, parseBody, replyController);

    return router;
}
