import express from "express";
import {
    cancelPaymentController,
    confirmPaymentController,
    getPaymentController,
    listPaymentsController,
    rejectPaymentController,
    startPaymentController,
} from "../controllers/payment.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createPaymentRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseBody = express.json({ limit: "16kb" });

    router.post("/payments", disableCaching, requireAuth, parseBody, startPaymentController);
    router.get("/payments", disableCaching, requireAuth, listPaymentsController);
    router.get("/payments/:paymentId", disableCaching, requireAuth, getPaymentController);
    router.post("/payments/:paymentId/confirm", disableCaching, requireAuth, parseBody, confirmPaymentController);
    router.post("/payments/:paymentId/reject", disableCaching, requireAuth, parseBody, rejectPaymentController);
    router.post("/payments/:paymentId/cancel", disableCaching, requireAuth, cancelPaymentController);

    return router;
}
