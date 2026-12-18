import express from "express";
import { disableCaching } from "../middleware/disable-caching.ts";
import { sendError } from "../middleware/error-handler.ts";
import { createRequireAuth, type AuthenticatedHandler } from "../middleware/require-auth.ts";
import { deliverPaymentReminder, listPaymentReminders, markPaymentReminderRead } from "../repositories/alert.repository.ts";
import type { AuthService } from "../services/auth.service.ts";
import { asObject, parseId } from "../utils/inputs.ts";

const sendReminder: AuthenticatedHandler = async (request, response) => {
    if (response.locals.user.role !== "ADMIN") {
        return sendError(response, 403, "FORBIDDEN", "Only admins can send payment reminders.");
    }
    const invoiceId = parseId(request.params.invoiceId);
    if (invoiceId === null) return sendError(response, 400, "INVALID_INPUT", "Invalid invoice ID.");
    const data = await deliverPaymentReminder(invoiceId);
    if (!data) return sendError(response, 404, "INVOICE_NOT_FOUND", "Invoice was not found.");
    response.json({ data });
};

const listAlerts: AuthenticatedHandler = async (_request, response) => {
    const user = response.locals.user;
    if (user.role !== "HOMEOWNER") {
        return sendError(response, 403, "FORBIDDEN", "Only homeowners can access this inbox.");
    }
    response.json({ data: await listPaymentReminders(BigInt(user.id)) });
};

const readAlert: AuthenticatedHandler = async (request, response) => {
    const user = response.locals.user;
    if (user.role !== "HOMEOWNER") {
        return sendError(response, 403, "FORBIDDEN", "Only homeowners can access this inbox.");
    }
    const alertId = parseId(request.params.id);
    const body = asObject(request.body);
    if (alertId === null || body?.read !== true || Object.keys(body).length !== 1) {
        return sendError(response, 400, "INVALID_INPUT", "Provide an alert ID and read: true.");
    }
    const data = await markPaymentReminderRead(BigInt(user.id), alertId);
    if (!data) return sendError(response, 404, "ALERT_NOT_FOUND", "Alert was not found.");
    response.json({ data });
};

export function createAlertRouter(authService: AuthService) {
    const router = express.Router();
    const authenticate = createRequireAuth(authService);
    router.post("/invoices/:invoiceId/payment-due-reminder", disableCaching, authenticate, sendReminder);
    router.get("/alerts", disableCaching, authenticate, listAlerts);
    router.patch("/alerts/:id/receipt", disableCaching, authenticate, express.json({ limit: "8kb" }), readAlert);
    return router;
}
