import express from "express";
import { createFeeRateController, listFeeTypesController } from "../controllers/fee.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createFeeRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseBody = express.json({ limit: "8kb" });

    router.get("/fee-types", disableCaching, requireAuth, listFeeTypesController);
    router.post("/fee-types/:feeTypeId/rates", disableCaching, requireAuth, parseBody, createFeeRateController);

    return router;
}
