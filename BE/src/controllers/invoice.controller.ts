import type { Response } from "express";
import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { getInvoice, getInvoices, previewInvoice, publishInvoice } from "../services/invoice.service.ts";

type InvoiceResult = Awaited<ReturnType<
    typeof getInvoice | typeof getInvoices | typeof previewInvoice | typeof publishInvoice
>>;

function sendResult(response: Response, result: InvoiceResult) {
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "You cannot perform this invoice operation.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Invoice details are invalid.", result.fields);
        case "apartment-not-found":
            return sendError(response, 404, "APARTMENT_NOT_FOUND", "Apartment was not found.");
        case "invoice-not-found":
            return sendError(response, 404, "INVOICE_NOT_FOUND", "Invoice was not found.");
        case "invoice-exists":
            return sendError(
                response, 409, "INVOICE_ALREADY_ISSUED",
                `An invoice already exists for this apartment and period (id ${result.existingId}).`,
                [{ field: "period", reason: "ALREADY_INVOICED" }],
            );
        case "inputs-missing":
            return sendError(
                response, 409, "INVOICE_INPUT_MISSING",
                "Some fees of the period are missing required inputs or exceed the allowed amount.",
                result.fields,
            );
        case "nothing-to-bill":
            return sendError(response, 409, "NOTHING_TO_BILL", "No active fee applies to this period.");
    }
}

export const previewInvoiceController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await previewInvoice(response.locals.user, request.params.apartmentId, request.query));
};

export const publishInvoiceController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await publishInvoice(response.locals.user, request.params.apartmentId, request.body));
};

export const listInvoicesController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getInvoices(response.locals.user, request.query));
};

export const getInvoiceController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getInvoice(response.locals.user, request.params.invoiceId));
};
