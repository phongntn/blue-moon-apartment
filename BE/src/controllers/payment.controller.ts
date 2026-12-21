import type { Response } from "express";
import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { cancel, confirm, getPayment, getPayments, reject, startPayment } from "../services/payment.service.ts";

type PaymentResult = Awaited<ReturnType<
    typeof cancel | typeof confirm | typeof getPayment | typeof getPayments | typeof reject | typeof startPayment
>>;

function sendResult(response: Response, result: PaymentResult) {
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "You cannot perform this payment operation.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Payment details are invalid.", result.fields);
        case "payment-not-found":
            return sendError(response, 404, "PAYMENT_NOT_FOUND", "Payment was not found.");
        case "allocation-problems":
            return sendError(
                response, 409, "ALLOCATION_REJECTED",
                "Some invoices cannot take the requested amounts.",
                result.fields,
            );
        case "reference-used":
            return sendError(
                response, 409, "PAYMENT_REFERENCE_USED",
                "This reference already belongs to a different payment.",
                [{ field: "reference", reason: "ALREADY_USED" }],
            );
        case "already-confirmed":
            return sendError(response, 409, "PAYMENT_ALREADY_CONFIRMED", "The payment was confirmed with a different reference.");
        case "provider-reference-used":
            return sendError(
                response, 409, "PROVIDER_REFERENCE_USED",
                "This transfer code or receipt number already confirmed another payment.",
                [{ field: "providerReference", reason: "ALREADY_USED" }],
            );
        case "not-pending":
            return sendError(response, 409, "PAYMENT_NOT_PENDING", `The payment is already ${result.status}.`);
        case "expired":
            return sendError(response, 409, "PAYMENT_EXPIRED", "The payment expired before it was confirmed.");
        case "exceeds-outstanding":
            return sendError(response, 409, "EXCEEDS_OUTSTANDING", "Confirming would collect more than an invoice's total.");
        case "invoice-not-payable":
            return sendError(response, 409, "INVOICE_NOT_PAYABLE", "An invoice is no longer payable.");
    }
}

export const startPaymentController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await startPayment(response.locals.user, request.body));
};
export const listPaymentsController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getPayments(response.locals.user, request.query));
};
export const getPaymentController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getPayment(response.locals.user, request.params.paymentId));
};
export const confirmPaymentController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await confirm(response.locals.user, request.params.paymentId, request.body));
};
export const rejectPaymentController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await reject(response.locals.user, request.params.paymentId, request.body));
};
export const cancelPaymentController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await cancel(response.locals.user, request.params.paymentId));
};
