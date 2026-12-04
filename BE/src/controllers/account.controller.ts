import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { createAccount, lockAccount } from "../services/account.service.ts";

export const createAccountController: AuthenticatedHandler = async (request, response) => {
    const result = await createAccount(response.locals.user, request.body);

    switch (result.kind) {
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "Only admins can create accounts.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Account details are invalid.");
        case "duplicate":
            return sendError(response, 409, "ACCOUNT_ALREADY_EXISTS", "Username or email is already in use.");
    }
};

export const lockAccountController: AuthenticatedHandler = async (request, response) => {
    const result = await lockAccount(response.locals.user, request.params.id, request.body);

    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "Only admins can lock accounts.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Account ID and lock status are invalid.");
        case "not-found":
            return sendError(response, 404, "ACCOUNT_NOT_FOUND", "Homeowner account was not found.");
        case "status-conflict":
            return sendError(response, 409, "ACCOUNT_STATUS_CONFLICT", "The account cannot be locked from its current status.");
    }
};
