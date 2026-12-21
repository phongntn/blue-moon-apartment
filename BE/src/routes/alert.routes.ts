import express from "express";
import { disableCaching } from "../middleware/disable-caching.ts";
import { sendError } from "../middleware/error-handler.ts";
import { createRequireAuth, type AuthenticatedHandler } from "../middleware/require-auth.ts";
import { deliverPaymentReminder, listActiveFireAlerts, listPaymentReminders, markPaymentReminderRead, resolveFireAlert, simulateFireAlert } from "../repositories/alert.repository.ts";
import type { AuthService } from "../services/auth.service.ts";
import { asObject, parseId, readText } from "../utils/inputs.ts";

const activeFires: AuthenticatedHandler = async (_request, response) => {
    const role = response.locals.user.role;
    if (role !== "ADMIN" && role !== "HOMEOWNER") {
        return sendError(response, 403, "FORBIDDEN", "You cannot view building fire alerts.");
    }
    response.json({ data: await listActiveFireAlerts() });
};

const resolveFire: AuthenticatedHandler = async (request, response) => {
    if (response.locals.user.role !== "ADMIN") {
        return sendError(response, 403, "FORBIDDEN", "Only admins can resolve fire alerts.");
    }
    const id = parseId(request.params.id);
    if (id === null) return sendError(response, 400, "INVALID_INPUT", "Invalid fire event ID.");
    const data = await resolveFireAlert(id);
    if (!data) return sendError(response, 404, "FIRE_ALERT_NOT_FOUND", "Fire alert was not found.");
    response.json({ data });
};

const simulateFire: AuthenticatedHandler = async (request, response) => {
    if (response.locals.user.role !== "ADMIN") {
        return sendError(response, 403, "FORBIDDEN", "Only admins can simulate fire alerts.");
    }
    const facilityCode = readText(asObject(request.body)?.facilityCode, 50);
    if (!facilityCode) return sendError(response, 400, "INVALID_INPUT", "Provide a fire-safety facility code.");
    const data = await simulateFireAlert(facilityCode);
    if (!data) return sendError(response, 404, "FIRE_FACILITY_NOT_FOUND", "Fire-safety facility was not found.");
    response.status(201).json({ data });
};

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
    router.get("/fire-alerts/active", disableCaching, authenticate, activeFires);
    router.post("/fire-alerts/simulate", disableCaching, authenticate, express.json({ limit: "8kb" }), simulateFire);
    router.post("/fire-alerts/:id/resolve", disableCaching, authenticate, resolveFire);
    router.post("/invoices/:invoiceId/payment-due-reminder", disableCaching, authenticate, sendReminder);
    router.get("/alerts", disableCaching, authenticate, listAlerts);
    router.patch("/alerts/:id/receipt", disableCaching, authenticate, express.json({ limit: "8kb" }), readAlert);
    return router;
}
