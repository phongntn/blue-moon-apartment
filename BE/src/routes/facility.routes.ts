import express from "express";
import {
    createFacilityController,
    getFacilityController,
    listFacilitiesController,
    updateFacilityStatusController,
} from "../controllers/facility.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createFacilityRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseBody = express.json({ limit: "8kb" });

    router.get("/facilities", disableCaching, requireAuth, listFacilitiesController);
    router.post("/facilities", disableCaching, requireAuth, parseBody, createFacilityController);
    router.get("/facilities/:facilityId", disableCaching, requireAuth, getFacilityController);
    router.post("/facilities/:facilityId/status", disableCaching, requireAuth, parseBody, updateFacilityStatusController);

    return router;
}
