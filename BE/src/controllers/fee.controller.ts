import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { createFeeRate, getFeeSchedule } from "../services/fee.service.ts";

export const listFeeTypesController: AuthenticatedHandler = async (_request, response) => {
    const result = await getFeeSchedule(response.locals.user);
    if (result.kind === "forbidden") {
        return sendError(response, 403, "FORBIDDEN", "You cannot view the fee schedule.");
    }
    response.json({ data: result.data });
};

export const createFeeRateController: AuthenticatedHandler = async (request, response) => {
    const result = await createFeeRate(response.locals.user, request.params.feeTypeId, request.body);

    switch (result.kind) {
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "ok":
            response.json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "Only admins can change fee rates.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Fee rate details are invalid.", result.fields);
        case "fee-type-not-found":
            return sendError(response, 404, "FEE_TYPE_NOT_FOUND", "Fee type was not found.");
        case "rate-already-configured":
            return sendError(response, 409, "RATE_ALREADY_CONFIGURED", "This fee type already has rates.");
        case "rate-start-conflict":
            return sendError(
                response, 409, "RATE_PERIOD_CONFLICT",
                "The new rate must start after the start of the current rate.",
                [{ field: "effectiveFrom", reason: "NOT_AFTER_CURRENT_RATE" }],
            );
        case "period-invoiced":
            return sendError(
                response, 409, "RATE_PERIOD_INVOICED",
                "An issued invoice already uses this fee from that period.",
                [{ field: "effectiveFrom", reason: "PERIOD_ALREADY_INVOICED" }],
            );
    }
};
