import express from "express";
import {
    getInvoiceController,
    listInvoicesController,
    previewInvoiceController,
    publishInvoiceController,
} from "../controllers/invoice.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createInvoiceRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    const parseBody = express.json({ limit: "8kb" });

    router.get("/apartments/:apartmentId/invoice-preview", disableCaching, requireAuth, previewInvoiceController);
    router.post("/apartments/:apartmentId/invoices", disableCaching, requireAuth, parseBody, publishInvoiceController);
    router.get("/invoices", disableCaching, requireAuth, listInvoicesController);
    router.get("/invoices/:invoiceId", disableCaching, requireAuth, getInvoiceController);

    return router;
}
