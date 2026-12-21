import express from "express";
import {
    checkInController,
    checkOutController,
    createPassController,
    ensureVehicleDetailsController,
    listAreasController,
    listAreaSpacesController,
    listRegistrationsController,
    listSessionsController,
    registerVehicleController,
    reviewRegistrationController,
} from "../controllers/parking.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createParkingRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseBody = express.json({ limit: "8kb" });

    router.post("/parking-vehicles", disableCaching, requireAuth, parseBody, ensureVehicleDetailsController);
    router.post("/parking-registrations", disableCaching, requireAuth, parseBody, registerVehicleController);
    router.get("/parking-registrations", disableCaching, requireAuth, listRegistrationsController);
    router.post("/parking-registrations/:registrationId/review", disableCaching, requireAuth, parseBody, reviewRegistrationController);
    router.post("/parking-registrations/:registrationId/monthly-passes", disableCaching, requireAuth, parseBody, createPassController);

    router.get("/parking-areas", disableCaching, requireAuth, listAreasController);
    router.get("/parking-areas/:areaId/spaces", disableCaching, requireAuth, listAreaSpacesController);
    router.get("/parking-sessions", disableCaching, requireAuth, listSessionsController);
    router.post("/parking-sessions/check-in", disableCaching, requireAuth, parseBody, checkInController);
    router.post("/parking-sessions/:sessionId/check-out", disableCaching, requireAuth, checkOutController);

    return router;
}
