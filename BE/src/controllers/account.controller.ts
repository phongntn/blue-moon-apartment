import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import {
    createAccount,
    updateAccountStatus,
    listAccounts,
} from "../services/account.service.ts";

export const createAccountController: AuthenticatedHandler = async (
    request,
    response,
) => {
    const result = await createAccount(response.locals.user, request.body);

    switch (result.kind) {
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(
                response,
                403,
                "FORBIDDEN",
                "Only admins can create accounts.",
            );
        case "invalid-input":
            return sendError(
                response,
                400,
                "INVALID_INPUT",
                "Account details are invalid.",
            );
        case "duplicate":
            return sendError(
                response,
                409,
                "ACCOUNT_ALREADY_EXISTS",
                "Username or email is already in use.",
            );
    }
};

export const updateAccountStatusController: AuthenticatedHandler = async (
    request,
    response,
) => {
    const result = await updateAccountStatus(
        response.locals.user,
        request.params.id,
        request.body,
    );

    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "forbidden":
            return sendError(
                response,
                403,
                "FORBIDDEN",
                "Only admins can change account status.",
            );
        case "invalid-input":
            return sendError(
                response,
                400,
                "INVALID_INPUT",
                "Account ID or requested status is invalid.",
            );
        case "not-found":
            return sendError(
                response,
                404,
                "ACCOUNT_NOT_FOUND",
                "Homeowner account was not found.",
            );
        case "status-conflict":
            return sendError(
                response,
                409,
                "ACCOUNT_STATUS_CONFLICT",
                "The account cannot transition from its current status.",
            );
    }
};

export const listAccountsController: AuthenticatedHandler = async (
    request,
    response,
) => {
    const result = await listAccounts(response.locals.user, request.query);
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data, meta: result.meta });
            return;
        case "forbidden":
            return sendError(
                response,
                403,
                "FORBIDDEN",
                "Only admins can list accounts.",
            );
        case "invalid-input":
            return sendError(
                response,
                400,
                "INVALID_INPUT",
                "Account filters or pagination are invalid.",
            );
    }
};
